-- =============================================================================
-- 0011 — Fase 5: desafios, progresso calculado e conquistas
-- =============================================================================
-- Progresso nunca é armazenado: sai de atividades aprovadas e presenças efetivas.
-- Conquistas são avaliadas por gatilhos (atividade aprovada/corrigida, presença, desafio concluído).
-- Conquista já desbloqueada NÃO é removida se uma correção reduzir o total; só revogação manual (com motivo e log).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Valores por integrante dentro do período do desafio (interno)
-- -----------------------------------------------------------------------------
create or replace function public.challenge_values(p_id uuid)
returns table (member_id uuid, val numeric)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  c public.challenges%rowtype;
  v_types text[];
begin
  select * into c from public.challenges where id = p_id;
  if not found then return; end if;
  select ranking_activity_types into v_types from public.app_settings where id = 1;
  return query
  select p.id,
         (case c.goal_type
            when 'attendance_count' then (
              select count(*) from public.event_attendance ea join public.events e on e.id = ea.event_id
               where ea.member_id = p.id and ea.attendance_status = 'present' and e.status <> 'canceled'
                 and (e.starts_at at time zone public.app_timezone())::date between c.start_date and c.end_date)
            when 'activity_count' then (
              select count(*) from public.activities a
               where a.member_id = p.id and a.status = 'approved' and a.activity_type = any (v_types)
                 and a.activity_date between c.start_date and c.end_date)
            else (
              select coalesce(sum(a.distance_km), 0) from public.activities a
               where a.member_id = p.id and a.status = 'approved' and a.activity_type = any (v_types)
                 and a.activity_date between c.start_date and c.end_date)
          end)::numeric
    from public.profiles p
   where p.membership_status = 'approved'
     and (not c.requires_enrollment
          or exists (select 1 from public.challenge_participants cp where cp.challenge_id = p_id and cp.member_id = p.id));
end;
$$;

-- Progresso "do ponto de vista" de um integrante: total (coletivo) ou o próprio valor (individual)
create or replace function public.challenge_progress_for(p_id uuid, p_member uuid)
returns numeric
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_type text;
begin
  select goal_type into v_type from public.challenges where id = p_id;
  if v_type = 'collective_km' then
    return coalesce((select sum(val) from public.challenge_values(p_id)), 0);
  end if;
  return coalesce((select val from public.challenge_values(p_id) where member_id = p_member), 0);
end;
$$;

-- -----------------------------------------------------------------------------
-- Gatilhos do desafio
-- -----------------------------------------------------------------------------
create or replace function public.challenges_guard()
returns trigger
language plpgsql
as $$
begin
  if old.status in ('finished', 'canceled') then
    raise exception 'Desafio encerrado ou cancelado não pode ser alterado.' using errcode = 'P0001';
  end if;
  if new.status = 'finished' and old.status <> 'finished' and public.is_client_request() then
    raise exception 'Use "Encerrar desafio" para concluir um desafio.' using errcode = 'P0001';
  end if;
  if new.status = 'finished' and old.status = 'draft' then
    raise exception 'Só um desafio ativo pode ser encerrado.' using errcode = 'P0001';
  end if;
  if old.status = 'active' and new.status = 'draft' then
    raise exception 'Desafio ativo não volta a rascunho.' using errcode = 'P0001';
  end if;
  if old.status <> 'draft' and (new.goal_type <> old.goal_type or new.start_date <> old.start_date
                                or new.requires_enrollment <> old.requires_enrollment) then
    raise exception 'Desafio já publicado: tipo de meta, data inicial e inscrição não podem mudar.' using errcode = 'P0001';
  end if;
  if new.status = 'active' and old.status = 'draft' and new.end_date < public.app_today() then
    raise exception 'A data final já passou.' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger challenges_guard before update on public.challenges
  for each row execute function public.challenges_guard();

create or replace function public.challenges_notify()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'active' and (tg_op = 'INSERT' or old.status = 'draft') then
    insert into public.notifications (user_id, notification_type, title, message, link)
    select p.id, 'challenge_started', 'Novo desafio', left(new.title, 120) || ' começou. Participe!', '/app/desafios'
      from public.profiles p where p.membership_status = 'approved';
  end if;
  return null;
end;
$$;

create trigger challenges_notify after insert or update on public.challenges
  for each row execute function public.challenges_notify();

-- Saída só enquanto o desafio está ativo (não apaga histórico de desafio encerrado)
create or replace function public.challenge_participants_leave_guard()
returns trigger
language plpgsql
as $$
begin
  if public.is_client_request()
     and not exists (select 1 from public.challenges c where c.id = old.challenge_id and c.status = 'active') then
    raise exception 'Só é possível sair de um desafio ativo.' using errcode = 'P0001';
  end if;
  return old;
end;
$$;

create trigger challenge_participants_leave_guard before delete on public.challenge_participants
  for each row execute function public.challenge_participants_leave_guard();

-- -----------------------------------------------------------------------------
-- Conquistas
-- -----------------------------------------------------------------------------
create or replace function public.evaluate_achievements(p_member uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_types text[];
  v_km numeric;
  v_acts numeric;
  v_att numeric;
  v_ch numeric;
  r record;
  n integer := 0;
begin
  if not exists (select 1 from public.profiles where id = p_member and membership_status = 'approved') then
    return 0;
  end if;
  select ranking_activity_types into v_types from public.app_settings where id = 1;
  select coalesce(sum(distance_km), 0), count(*) into v_km, v_acts
    from public.activities where member_id = p_member and status = 'approved' and activity_type = any (v_types);
  select count(*) into v_att from public.event_attendance ea join public.events e on e.id = ea.event_id
   where ea.member_id = p_member and ea.attendance_status = 'present' and e.status <> 'canceled';
  select count(*) into v_ch from public.challenge_participants where member_id = p_member and completed_at is not null;

  for r in
    select a.id, a.title from public.achievements a
     where a.is_active
       and not exists (select 1 from public.member_achievements ma where ma.member_id = p_member and ma.achievement_id = a.id)
       and case a.achievement_type
             when 'total_km' then v_km
             when 'activity_count' then v_acts
             when 'attendance_count' then v_att
             else v_ch
           end >= a.threshold
  loop
    insert into public.member_achievements (member_id, achievement_id) values (p_member, r.id)
    on conflict (member_id, achievement_id) do nothing;
    if found then
      perform public.notify_user(p_member, 'achievement_unlocked', 'Nova conquista!', 'Você desbloqueou: ' || r.title, '/app/conquistas');
      n := n + 1;
    end if;
  end loop;
  return n;
end;
$$;

create or replace function public.trg_eval_achievements_activity()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'approved' then
    perform public.evaluate_achievements(new.member_id);
  end if;
  return null;
end;
$$;

create trigger activities_achievements after insert or update of status, distance_km, activity_type on public.activities
  for each row execute function public.trg_eval_achievements_activity();

create or replace function public.trg_eval_achievements_attendance()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.attendance_status = 'present' then
    perform public.evaluate_achievements(new.member_id);
  end if;
  return null;
end;
$$;

create trigger attendance_achievements after insert or update of attendance_status on public.event_attendance
  for each row execute function public.trg_eval_achievements_attendance();

-- -----------------------------------------------------------------------------
-- Encerramento do desafio
-- -----------------------------------------------------------------------------
create or replace function public.close_challenge(p_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.challenges%rowtype;
  v_total numeric;
  r record;
  n integer := 0;
begin
  select * into c from public.challenges where id = p_id for update;
  if not found then
    raise exception 'Desafio não encontrado.' using errcode = 'P0001';
  end if;
  if c.status <> 'active' then
    raise exception 'Só um desafio ativo pode ser encerrado.' using errcode = 'P0001';
  end if;
  select coalesce(sum(val), 0) into v_total from public.challenge_values(p_id);

  for r in
    select cv.member_id from public.challenge_values(p_id) cv
     where case when c.goal_type = 'collective_km' then v_total >= c.goal_value and cv.val > 0
                else cv.val >= c.goal_value end
  loop
    insert into public.challenge_participants (challenge_id, member_id, completed_at)
    values (p_id, r.member_id, now())
    on conflict (challenge_id, member_id) do update set completed_at = coalesce(public.challenge_participants.completed_at, now());
    n := n + 1;
  end loop;

  update public.challenges set status = 'finished' where id = p_id;

  for r in select member_id from public.challenge_participants where challenge_id = p_id and completed_at is not null loop
    perform public.notify_user(r.member_id, 'challenge_completed', 'Desafio concluído!',
      'Você concluiu o desafio ' || left(c.title, 120) || '.', '/app/desafios');
    perform public.evaluate_achievements(r.member_id);
  end loop;
  return n;
end;
$$;

create or replace function public.finish_challenge(p_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  perform public.require_permission('challenges.manage');
  n := public.close_challenge(p_id);
  perform public.log_admin_action('challenge_finished', 'challenge', p_id, jsonb_build_object('completed', n));
  return n;
end;
$$;

-- Para pg_cron: encerra desafios cujo prazo acabou
create or replace function public.finish_due_challenges()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  n integer := 0;
begin
  for r in select id from public.challenges where status = 'active' and end_date < public.app_today() loop
    perform public.close_challenge(r.id);
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- -----------------------------------------------------------------------------
-- Leitura
-- -----------------------------------------------------------------------------
create or replace function public.list_challenges(p_status text default null)
returns table (
  id uuid, title text, description text, goal_type text, goal_value numeric, start_date date, end_date date,
  requires_enrollment boolean, status text, participants_count integer, progress numeric, percent numeric,
  days_left integer, joined boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_manage boolean := public.has_permission('challenges.manage');
begin
  if not (public.is_approved() or v_manage) then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query
  select c.id, c.title, c.description, c.goal_type, c.goal_value, c.start_date, c.end_date,
         c.requires_enrollment, c.status,
         case when c.requires_enrollment
              then (select count(*)::integer from public.challenge_participants cp where cp.challenge_id = c.id)
              else (select count(*)::integer from public.profiles p where p.membership_status = 'approved') end,
         pr.v,
         least(round(pr.v / c.goal_value * 100, 1), 100),
         greatest(c.end_date - public.app_today(), 0),
         exists (select 1 from public.challenge_participants cp where cp.challenge_id = c.id and cp.member_id = v_me)
    from public.challenges c
    cross join lateral (select public.challenge_progress_for(c.id, v_me) as v) pr
   where (v_manage or c.status <> 'draft')
     and (p_status is null or c.status = p_status)
   order by case c.status when 'active' then 0 when 'draft' then 1 else 2 end, c.end_date desc;
end;
$$;

create or replace function public.get_challenge_progress(p_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  c public.challenges%rowtype;
  v_types text[];
  v_collective boolean;
  v_total numeric;
  v_mine numeric;
  v_daily jsonb;
  v_parts jsonb;
begin
  if not (public.is_approved() or public.has_permission('challenges.manage')) then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  select * into c from public.challenges where id = p_id;
  if not found or (c.status = 'draft' and not public.has_permission('challenges.manage')) then
    raise exception 'Desafio não encontrado.' using errcode = 'P0001';
  end if;
  select ranking_activity_types into v_types from public.app_settings where id = 1;
  v_collective := c.goal_type = 'collective_km';
  select coalesce(sum(val), 0) into v_total from public.challenge_values(p_id);
  select coalesce(max(val), 0) into v_mine from public.challenge_values(p_id) where member_id = v_me;

  -- evolução acumulada por dia: coletivo = todos; individual = o próprio integrante
  with elig as (
    select cv.member_id from public.challenge_values(p_id) cv where v_collective or cv.member_id = v_me
  ),
  ev as (
    select a.activity_date as d, (case when c.goal_type = 'activity_count' then 1 else a.distance_km end)::numeric as v
      from public.activities a
     where c.goal_type <> 'attendance_count' and a.status = 'approved' and a.activity_type = any (v_types)
       and a.activity_date between c.start_date and c.end_date and a.member_id in (select member_id from elig)
    union all
    select (e.starts_at at time zone public.app_timezone())::date, 1::numeric
      from public.event_attendance ea join public.events e on e.id = ea.event_id
     where c.goal_type = 'attendance_count' and ea.attendance_status = 'present' and e.status <> 'canceled'
       and (e.starts_at at time zone public.app_timezone())::date between c.start_date and c.end_date
       and ea.member_id in (select member_id from elig)
  ),
  days as (
    select g::date as d from generate_series(c.start_date::timestamp, least(c.end_date, public.app_today())::timestamp, interval '1 day') g
  ),
  per_day as (
    select days.d, coalesce(sum(ev.v), 0) as v from days left join ev on ev.d = days.d group by days.d
  )
  select coalesce(jsonb_agg(jsonb_build_object('day', x.d, 'value', x.cum) order by x.d), '[]'::jsonb)
    into v_daily
    from (select d, sum(v) over (order by d) as cum from per_day) x;

  select coalesce(jsonb_agg(jsonb_build_object(
           'user_id', x.member_id, 'full_name', x.full_name, 'avatar_path', x.avatar_path, 'value', x.val,
           'percent', least(round(case when v_collective then 0 else x.val / c.goal_value * 100 end, 1), 100),
           'is_me', x.member_id = v_me, 'completed', x.completed) order by x.val desc, lower(x.full_name)), '[]'::jsonb)
    into v_parts
    from (
      select cv.member_id, p.full_name, p.avatar_path, cv.val,
             exists (select 1 from public.challenge_participants cp where cp.challenge_id = p_id and cp.member_id = cv.member_id and cp.completed_at is not null) as completed
        from public.challenge_values(p_id) cv join public.profiles p on p.id = cv.member_id
       where (p.show_in_ranking or cv.member_id = v_me) and (cv.val > 0 or c.requires_enrollment)
       order by cv.val desc, lower(p.full_name) limit 50
    ) x;

  return jsonb_build_object(
    'id', c.id, 'title', c.title, 'description', c.description, 'goal_type', c.goal_type, 'goal_value', c.goal_value,
    'start_date', c.start_date, 'end_date', c.end_date, 'requires_enrollment', c.requires_enrollment, 'status', c.status,
    'progress', case when v_collective then v_total else v_mine end,
    'percent', least(round(case when v_collective then v_total else v_mine end / c.goal_value * 100, 1), 100),
    'days_left', greatest(c.end_date - public.app_today(), 0),
    'joined', exists (select 1 from public.challenge_participants cp where cp.challenge_id = p_id and cp.member_id = v_me),
    'participants_count', (select count(*) from public.challenge_values(p_id)),
    'daily', v_daily, 'participants', v_parts);
end;
$$;

create or replace function public.get_my_achievements()
returns table (
  id uuid, title text, description text, achievement_type text, threshold numeric, current_value numeric, unlocked_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_types text[];
  v_km numeric; v_acts numeric; v_att numeric; v_ch numeric;
begin
  if not public.is_approved() then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  select s.ranking_activity_types into v_types from public.app_settings s where s.id = 1;
  select coalesce(sum(distance_km), 0), count(*) into v_km, v_acts
    from public.activities where member_id = v_me and status = 'approved' and activity_type = any (v_types);
  select count(*) into v_att from public.event_attendance ea join public.events e on e.id = ea.event_id
   where ea.member_id = v_me and ea.attendance_status = 'present' and e.status <> 'canceled';
  select count(*) into v_ch from public.challenge_participants where member_id = v_me and completed_at is not null;
  return query
  select a.id, a.title, a.description, a.achievement_type, a.threshold,
         case a.achievement_type when 'total_km' then v_km when 'activity_count' then v_acts
                                 when 'attendance_count' then v_att else v_ch end,
         ma.unlocked_at
    from public.achievements a
    left join public.member_achievements ma on ma.achievement_id = a.id and ma.member_id = v_me and ma.revoked_at is null
   where a.is_active or ma.id is not null
   order by a.sort_order, a.threshold;
end;
$$;

-- Quem tem a conquista (admin) e revogação manual
create or replace function public.list_achievement_holders(p_achievement_id uuid)
returns table (member_id uuid, full_name text, avatar_path text, unlocked_at timestamptz, revoked_at timestamptz, revoked_reason text)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_permission('challenges.manage');
  return query
  select p.id, p.full_name, p.avatar_path, ma.unlocked_at, ma.revoked_at, ma.revoked_reason
    from public.member_achievements ma join public.profiles p on p.id = ma.member_id
   where ma.achievement_id = p_achievement_id
   order by ma.unlocked_at desc limit 200;
end;
$$;

create or replace function public.revoke_achievement(p_member_id uuid, p_achievement_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_permission('challenges.manage');
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'Informe o motivo da revogação.' using errcode = 'P0001';
  end if;
  update public.member_achievements
     set revoked_at = now(), revoked_reason = left(btrim(p_reason), 500)
   where member_id = p_member_id and achievement_id = p_achievement_id and revoked_at is null;
  if not found then
    raise exception 'Conquista não encontrada ou já revogada.' using errcode = 'P0001';
  end if;
  perform public.log_admin_action('achievement_revoked', 'achievement', p_achievement_id,
    jsonb_build_object('member_id', p_member_id, 'reason', left(btrim(p_reason), 500)));
end;
$$;

-- -----------------------------------------------------------------------------
-- Painel: agora com os desafios ativos
-- -----------------------------------------------------------------------------
create or replace function public.get_member_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me     uuid := auth.uid();
  v_today  date := public.app_today();
  v_month  date := date_trunc('month', public.app_today())::date;
  v_year   date := date_trunc('year', public.app_today())::date;
  v_result jsonb;
  v_rank   record;
  v_rank_json jsonb;
begin
  if v_me is null or not public.is_approved() then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;

  select * into v_rank from public.ranking_compute('km', 'monthly', null, null, v_me) r where r.user_id = v_me;
  v_rank_json := case
    when v_rank.user_id is null then jsonb_build_object('position', null, 'hidden', false)
    else jsonb_build_object('position', v_rank.rank_position, 'hidden', v_rank.hidden_self)
  end;
  -- Fora do ranking por escolha, sem km no mês: mostra o aviso mesmo assim.
  if v_rank.user_id is null and exists (select 1 from public.profiles where id = v_me and not show_in_ranking) then
    v_rank_json := jsonb_build_object('position', null, 'hidden', true);
  end if;

  select jsonb_build_object(
    'km_month', coalesce((select sum(distance_km) from public.activities
                           where member_id = v_me and status = 'approved' and activity_date >= v_month), 0),
    'km_year', coalesce((select sum(distance_km) from public.activities
                          where member_id = v_me and status = 'approved' and activity_date >= v_year), 0),
    'activities_total', (select count(*) from public.activities where member_id = v_me and status = 'approved'),
    'attendances_total', (select count(*) from public.event_attendance ea join public.events e on e.id = ea.event_id
                           where ea.member_id = v_me and ea.attendance_status = 'present' and e.status <> 'canceled'),
    'ranking', v_rank_json,
    'next_event', (
      select jsonb_build_object(
               'id', e.id, 'title', e.title, 'starts_at', e.starts_at, 'location', e.location,
               'my_confirmation', coalesce((select ea.confirmation_status from public.event_attendance ea
                                             where ea.event_id = e.id and ea.member_id = v_me), 'none'))
        from public.events e
       where e.status = 'scheduled' and e.starts_at >= now()
       order by e.starts_at limit 1),
    'challenges', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', c.id, 'title', c.title, 'progress', public.challenge_progress_for(c.id, v_me), 'goal', c.goal_value,
               'unit', case when c.goal_type in ('collective_km', 'individual_km') then 'km'
                            when c.goal_type = 'activity_count' then 'atividades' else 'presenças' end) order by c.end_date)
        from public.challenges c
       where c.status = 'active' and c.end_date >= v_today
         and (not c.requires_enrollment
              or exists (select 1 from public.challenge_participants cp where cp.challenge_id = c.id and cp.member_id = v_me))), '[]'::jsonb),
    'achievements_recent', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'unlocked_at', x.unlocked_at) order by x.unlocked_at desc)
        from (select ma.id, a.title, ma.unlocked_at from public.member_achievements ma
               join public.achievements a on a.id = ma.achievement_id
              where ma.member_id = v_me and ma.revoked_at is null
              order by ma.unlocked_at desc limit 3) x), '[]'::jsonb),
    'achievements_total', (select count(*) from public.member_achievements where member_id = v_me and revoked_at is null),
    'monthly_km', (
      select jsonb_agg(jsonb_build_object('month', to_char(m.d, 'YYYY-MM'), 'km', coalesce(s.km, 0)) order by m.d)
        from generate_series(v_month - interval '11 months', v_month, interval '1 month') as m(d)
        left join (select date_trunc('month', activity_date)::date as mth, sum(distance_km) as km
                     from public.activities
                    where member_id = v_me and status = 'approved' and activity_date >= v_month - interval '11 months'
                    group by 1) s on s.mth = m.d::date),
    'pending_activities', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'activity_date', a.activity_date, 'distance_km', a.distance_km,
                                          'duration_seconds', a.duration_seconds) order by a.created_at desc)
        from public.activities a where a.member_id = v_me and a.status = 'pending'), '[]'::jsonb),
    'rejected_recent', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'activity_date', x.activity_date, 'distance_km', x.distance_km,
                                          'rejection_reason', x.rejection_reason) order by x.reviewed_at desc)
        from (select a.id, a.activity_date, a.distance_km, a.rejection_reason, a.reviewed_at
                from public.activities a
               where a.member_id = v_me and a.status = 'rejected' and a.reviewed_at >= now() - interval '30 days'
               order by a.reviewed_at desc limit 5) x), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;


-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke execute on function public.challenge_values(uuid)                    from public, anon, authenticated;
revoke execute on function public.challenge_progress_for(uuid, uuid)        from public, anon, authenticated;
revoke execute on function public.challenges_guard()                        from public, anon, authenticated;
revoke execute on function public.challenges_notify()                       from public, anon, authenticated;
revoke execute on function public.challenge_participants_leave_guard()      from public, anon, authenticated;
revoke execute on function public.evaluate_achievements(uuid)               from public, anon, authenticated;
revoke execute on function public.trg_eval_achievements_activity()          from public, anon, authenticated;
revoke execute on function public.trg_eval_achievements_attendance()        from public, anon, authenticated;
revoke execute on function public.close_challenge(uuid)                      from public, anon, authenticated;
revoke execute on function public.finish_challenge(uuid)                    from public, anon, authenticated;
revoke execute on function public.finish_due_challenges()                   from public, anon, authenticated;
revoke execute on function public.list_challenges(text)                     from public, anon, authenticated;
revoke execute on function public.get_challenge_progress(uuid)              from public, anon, authenticated;
revoke execute on function public.get_my_achievements()                     from public, anon, authenticated;
revoke execute on function public.list_achievement_holders(uuid)            from public, anon, authenticated;
revoke execute on function public.revoke_achievement(uuid, uuid, text)      from public, anon, authenticated;

grant execute on function public.finish_challenge(uuid)                     to authenticated;
grant execute on function public.list_challenges(text)                      to authenticated;
grant execute on function public.get_challenge_progress(uuid)               to authenticated;
grant execute on function public.get_my_achievements()                      to authenticated;
grant execute on function public.list_achievement_holders(uuid)             to authenticated;
grant execute on function public.revoke_achievement(uuid, uuid, text)       to authenticated;
grant execute on function public.get_member_dashboard()                     to authenticated;
