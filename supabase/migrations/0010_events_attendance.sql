-- =============================================================================
-- 0010 — Fase 4: agenda, confirmação com limite de vagas, presença efetiva, lembretes
-- =============================================================================
-- Confirmação = intenção (confirm_attendance / cancel_attendance).
-- Presença = fato (mark_attendance), só a partir do início do evento, por quem tem attendance.manage.
-- Só presença 'present' conta para ranking (ver ranking_compute).
-- CRUD do evento é direto (RLS: events.manage); cancelar = status 'canceled' + motivo.
-- =============================================================================

alter table public.events add column if not exists reminder_sent_at timestamptz;

-- -----------------------------------------------------------------------------
-- Gatilhos do evento
-- -----------------------------------------------------------------------------
create or replace function public.events_guard()
returns trigger
language plpgsql
as $$
begin
  if old.status = 'canceled' then
    raise exception 'Evento cancelado não pode ser alterado.' using errcode = 'P0001';
  end if;
  if new.status = 'canceled' and char_length(btrim(coalesce(new.cancel_reason, ''))) < 3 then
    raise exception 'Informe o motivo do cancelamento.' using errcode = 'P0001';
  end if;
  if new.status = 'scheduled' and old.status = 'completed' then
    raise exception 'Evento encerrado não volta a ser agendado.' using errcode = 'P0001';
  end if;
  if new.starts_at is distinct from old.starts_at then
    new.reminder_sent_at := null;  -- novo horário, novo lembrete
  end if;
  return new;
end;
$$;

create trigger events_guard before update on public.events
  for each row execute function public.events_guard();

create or replace function public.events_notify()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
begin
  if new.status = 'canceled' and old.status <> 'canceled' then
    for r in select member_id from public.event_attendance
              where event_id = new.id and confirmation_status = 'confirmed' loop
      perform public.notify_user(r.member_id, 'event_canceled', 'Evento cancelado',
        new.title || ' foi cancelado. Motivo: ' || new.cancel_reason, '/app/agenda');
    end loop;
  elsif new.status = 'scheduled' and
        (new.starts_at, new.location, coalesce(new.address, '')) is distinct from
        (old.starts_at, old.location, coalesce(old.address, '')) then
    for r in select member_id from public.event_attendance
              where event_id = new.id and confirmation_status = 'confirmed' loop
      perform public.notify_user(r.member_id, 'event_updated', 'Evento alterado',
        new.title || ' teve data, horário ou local alterados. Confira os detalhes.', '/app/agenda');
    end loop;
  end if;
  return null;
end;
$$;

create trigger events_notify after update on public.events
  for each row execute function public.events_notify();

-- -----------------------------------------------------------------------------
-- Listagem (aprovados ou quem gerencia)
-- -----------------------------------------------------------------------------
create or replace function public.list_events(
  p_scope  text default 'upcoming',
  p_limit  integer default 30,
  p_offset integer default 0
)
returns table (
  id uuid, title text, description text, instructions text, starts_at timestamptz, ends_at timestamptz,
  location text, address text, latitude numeric, longitude numeric, planned_distance_km numeric,
  event_type text, capacity integer, visibility text, organizer_name text, status text, cancel_reason text,
  confirmed_count integer, my_confirmation text, my_attendance text, total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
begin
  if not (public.is_approved() or public.has_permission('events.manage')) then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  if p_scope not in ('upcoming', 'past', 'all') then
    raise exception 'Filtro inválido.' using errcode = 'P0001';
  end if;
  if p_scope = 'all' and not (public.has_permission('events.manage') or public.has_permission('attendance.manage')) then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query
  select e.id, e.title, e.description, e.instructions, e.starts_at, e.ends_at,
         e.location, e.address, e.latitude, e.longitude, e.planned_distance_km,
         e.event_type, e.capacity, e.visibility, o.full_name, e.status, e.cancel_reason,
         (select count(*)::integer from public.event_attendance a where a.event_id = e.id and a.confirmation_status = 'confirmed'),
         coalesce((select a.confirmation_status from public.event_attendance a where a.event_id = e.id and a.member_id = v_me), 'none'),
         coalesce((select a.attendance_status from public.event_attendance a where a.event_id = e.id and a.member_id = v_me), 'unmarked'),
         count(*) over ()
    from public.events e
    left join public.profiles o on o.id = e.organizer_id
   where case p_scope
           when 'upcoming' then e.status = 'scheduled' and coalesce(e.ends_at, e.starts_at + interval '3 hours') >= now()
           when 'past'     then not (e.status = 'scheduled' and coalesce(e.ends_at, e.starts_at + interval '3 hours') >= now())
           else true
         end
   order by case when p_scope = 'upcoming' then e.starts_at end asc, e.starts_at desc
   limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
end;
$$;

-- Confirmados (nome e foto) — visível para integrantes aprovados
create or replace function public.get_event_attendees(p_event_id uuid)
returns table (id uuid, full_name text, avatar_path text)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_approved() then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query
  select p.id, p.full_name, p.avatar_path
    from public.event_attendance a
    join public.profiles p on p.id = a.member_id
   where a.event_id = p_event_id and a.confirmation_status = 'confirmed' and p.membership_status = 'approved'
   order by lower(p.full_name)
   limit 300;
end;
$$;

-- -----------------------------------------------------------------------------
-- Confirmação (com bloqueio de concorrência para o limite de vagas)
-- -----------------------------------------------------------------------------
create or replace function public.confirm_attendance(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  e public.events%rowtype;
  v_count integer;
  v_current text;
begin
  if not public.is_approved() then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  select * into e from public.events where id = p_event_id for update;  -- serializa confirmações do evento
  if not found then
    raise exception 'Evento não encontrado.' using errcode = 'P0001';
  end if;
  if e.status <> 'scheduled' then
    raise exception 'Este evento não está aberto para confirmação.' using errcode = 'P0001';
  end if;
  if e.starts_at <= now() then
    raise exception 'O evento já começou.' using errcode = 'P0001';
  end if;

  select confirmation_status into v_current from public.event_attendance where event_id = p_event_id and member_id = v_me;
  if v_current = 'confirmed' then
    return jsonb_build_object('confirmed', true, 'repeated', true);
  end if;

  if e.capacity is not null then
    select count(*) into v_count from public.event_attendance where event_id = p_event_id and confirmation_status = 'confirmed';
    if v_count >= e.capacity then
      raise exception 'Vagas esgotadas.' using errcode = 'P0001';
    end if;
  end if;

  insert into public.event_attendance (event_id, member_id, confirmation_status)
  values (p_event_id, v_me, 'confirmed')
  on conflict (event_id, member_id) do update set confirmation_status = 'confirmed';
  return jsonb_build_object('confirmed', true, 'repeated', false);
end;
$$;

create or replace function public.cancel_attendance(p_event_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  e public.events%rowtype;
begin
  if not public.is_approved() then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  select * into e from public.events where id = p_event_id for update;
  if not found then
    raise exception 'Evento não encontrado.' using errcode = 'P0001';
  end if;
  if e.starts_at <= now() then
    raise exception 'O evento já começou: a confirmação não pode mais ser cancelada.' using errcode = 'P0001';
  end if;
  update public.event_attendance set confirmation_status = 'canceled'
   where event_id = p_event_id and member_id = v_me and confirmation_status = 'confirmed';
end;
$$;

-- -----------------------------------------------------------------------------
-- Presença efetiva (attendance.manage)
-- -----------------------------------------------------------------------------
create or replace function public.apply_attendance(p_event_id uuid, p_member_id uuid, p_status text, p_notify boolean)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  e public.events%rowtype;
  v_prev text;
  v_title text;
begin
  select * into e from public.events where id = p_event_id;
  if not found then
    raise exception 'Evento não encontrado.' using errcode = 'P0001';
  end if;
  if e.status = 'canceled' then
    raise exception 'Evento cancelado.' using errcode = 'P0001';
  end if;
  if e.starts_at > now() then
    raise exception 'A presença só pode ser registrada a partir do início do evento.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.profiles where id = p_member_id and membership_status = 'approved') then
    raise exception 'O integrante precisa estar aprovado.' using errcode = 'P0001';
  end if;

  select attendance_status into v_prev from public.event_attendance where event_id = p_event_id and member_id = p_member_id;
  if v_prev is not distinct from p_status then
    return false;
  end if;

  insert into public.event_attendance (event_id, member_id, confirmation_status, attendance_status, checked_by, checked_at)
  values (p_event_id, p_member_id, 'none', p_status, auth.uid(), case when p_status = 'unmarked' then null else now() end)
  on conflict (event_id, member_id) do update
    set attendance_status = excluded.attendance_status,
        checked_by = case when excluded.attendance_status = 'unmarked' then null else auth.uid() end,
        checked_at = case when excluded.attendance_status = 'unmarked' then null else now() end;

  if p_status = 'present' and p_notify then
    v_title := e.title;
    perform public.notify_user(p_member_id, 'attendance_marked', 'Presença registrada',
      'Sua presença em ' || v_title || ' foi registrada.', '/app/agenda');
  end if;
  return true;
end;
$$;

create or replace function public.mark_attendance(p_event_id uuid, p_member_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_permission('attendance.manage');
  if p_status not in ('present', 'absent', 'unmarked') then
    raise exception 'Situação de presença inválida.' using errcode = 'P0001';
  end if;
  if public.apply_attendance(p_event_id, p_member_id, p_status, true) then
    perform public.log_admin_action('attendance_marked', 'event', p_event_id,
      jsonb_build_object('member_id', p_member_id, 'status', p_status));
  end if;
end;
$$;

create or replace function public.mark_confirmed_present(p_event_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  n integer := 0;
begin
  perform public.require_permission('attendance.manage');
  for r in select a.member_id from public.event_attendance a
            join public.profiles p on p.id = a.member_id and p.membership_status = 'approved'
           where a.event_id = p_event_id and a.confirmation_status = 'confirmed' and a.attendance_status = 'unmarked' loop
    if public.apply_attendance(p_event_id, r.member_id, 'present', true) then n := n + 1; end if;
  end loop;
  if n > 0 then
    perform public.log_admin_action('attendance_marked_bulk', 'event', p_event_id, jsonb_build_object('count', n));
  end if;
  return n;
end;
$$;

-- Lista de chamada: confirmados + já marcados; com busca, também aprovados que não confirmaram
create or replace function public.get_event_roster(p_event_id uuid, p_search text default null)
returns table (
  member_id uuid, full_name text, avatar_path text,
  confirmation_status text, attendance_status text, in_roster boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_q text := nullif(btrim(coalesce(p_search, '')), '');
begin
  perform public.require_permission('attendance.manage');
  return query
  select p.id, p.full_name, p.avatar_path,
         coalesce(a.confirmation_status, 'none'), coalesce(a.attendance_status, 'unmarked'),
         (a.confirmation_status = 'confirmed' or a.attendance_status <> 'unmarked')
    from public.profiles p
    left join public.event_attendance a on a.member_id = p.id and a.event_id = p_event_id
   where p.membership_status = 'approved'
     and (
       (a.confirmation_status = 'confirmed' or a.attendance_status <> 'unmarked')
       or (v_q is not null and char_length(v_q) >= 2)
     )
     and (v_q is null or p.full_name ilike '%' || v_q || '%')
   order by (a.confirmation_status = 'confirmed' or a.attendance_status <> 'unmarked') desc nulls last, lower(p.full_name)
   limit 300;
end;
$$;

-- -----------------------------------------------------------------------------
-- Lembretes (24 h antes). Chamada por pg_cron / função agendada — NÃO pelo navegador.
-- -----------------------------------------------------------------------------
create or replace function public.send_event_reminders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  e record;
  r record;
  n integer := 0;
begin
  for e in select id, title, starts_at from public.events
            where status = 'scheduled' and reminder_sent_at is null
              and starts_at > now() and starts_at <= now() + interval '24 hours'
            for update skip locked loop
    for r in select member_id from public.event_attendance
              where event_id = e.id and confirmation_status = 'confirmed' loop
      perform public.notify_user(r.member_id, 'event_reminder', 'Lembrete de encontro',
        e.title || ' acontece em breve. Até lá!', '/app/agenda');
      n := n + 1;
    end loop;
    update public.events set reminder_sent_at = now() where id = e.id;
  end loop;
  return n;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke execute on function public.events_guard()   from public, anon, authenticated;
revoke execute on function public.events_notify()  from public, anon, authenticated;
revoke execute on function public.list_events(text, integer, integer)           from public, anon, authenticated;
revoke execute on function public.get_event_attendees(uuid)                      from public, anon, authenticated;
revoke execute on function public.confirm_attendance(uuid)                       from public, anon, authenticated;
revoke execute on function public.cancel_attendance(uuid)                        from public, anon, authenticated;
revoke execute on function public.apply_attendance(uuid, uuid, text, boolean)    from public, anon, authenticated;
revoke execute on function public.mark_attendance(uuid, uuid, text)              from public, anon, authenticated;
revoke execute on function public.mark_confirmed_present(uuid)                   from public, anon, authenticated;
revoke execute on function public.get_event_roster(uuid, text)                   from public, anon, authenticated;
revoke execute on function public.send_event_reminders()                         from public, anon, authenticated;

grant execute on function public.list_events(text, integer, integer)            to authenticated;
grant execute on function public.get_event_attendees(uuid)                       to authenticated;
grant execute on function public.confirm_attendance(uuid)                        to authenticated;
grant execute on function public.cancel_attendance(uuid)                         to authenticated;
grant execute on function public.mark_attendance(uuid, uuid, text)               to authenticated;
grant execute on function public.mark_confirmed_present(uuid)                    to authenticated;
grant execute on function public.get_event_roster(uuid, text)                    to authenticated;
