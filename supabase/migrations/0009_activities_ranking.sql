-- =============================================================================
-- 0009 — Fase 3: atividades, revisão, correção, ranking e painel do corredor
-- =============================================================================
-- Regras (seções 8, 9 e 11):
--  * toda atividade nasce 'pending' (a menos que o revisor aprove na mesma ação);
--  * member_id / created_by / source / status são definidos aqui, nunca pelo navegador;
--  * pendentes e rejeitadas não entram em ranking, estatísticas, desafios nem conquistas;
--  * ranking é CALCULADO (sem tabela editável): nada é "zerado" na virada do mês.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Registro de atividade
-- -----------------------------------------------------------------------------
create or replace function public.create_activity(
  p_client_request_id uuid,
  p_activity_date     date,
  p_distance_km       numeric,
  p_duration_seconds  integer,
  p_activity_type     text,
  p_member_id         uuid    default null,
  p_event_id          uuid    default null,
  p_notes             text    default null,
  p_image_path        text    default null,
  p_confirm_duplicate boolean default false,
  p_approve           boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor    uuid := auth.uid();
  v_member   uuid;
  v_source   text;
  v_limit    integer;
  v_notes    text := nullif(btrim(coalesce(p_notes, '')), '');
  v_status   text := 'pending';
  v_existing public.activities;
  v_similar  jsonb;
  v_id       uuid;
  v_name     text;
begin
  if v_actor is null or not public.is_approved() then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  if p_client_request_id is null then
    raise exception 'Requisição inválida. Recarregue a página e tente novamente.' using errcode = 'P0001';
  end if;

  -- Quem é o integrante e a origem: decididos pelo servidor.
  v_member := coalesce(p_member_id, v_actor);
  if v_member = v_actor then
    v_source := 'self';
  else
    perform public.require_permission('activities.register_for_others');
    v_source := 'organizer';
    select full_name into v_name from public.profiles
     where id = v_member and membership_status = 'approved';
    if v_name is null then
      raise exception 'Escolha um integrante aprovado.' using errcode = 'P0001';
    end if;
  end if;

  -- Reenvio da mesma requisição (duplo clique / retry): devolve o registro existente.
  select * into v_existing from public.activities where client_request_id = p_client_request_id;
  if found then
    if v_existing.created_by <> v_actor then
      raise exception 'Requisição inválida. Recarregue a página e tente novamente.' using errcode = 'P0001';
    end if;
    return jsonb_build_object('ok', true, 'id', v_existing.id, 'status', v_existing.status, 'repeated', true);
  end if;

  -- Validações (mesmos limites do formulário e dos CHECKs da tabela).
  if p_activity_date is null or p_activity_date > public.app_today() then
    raise exception 'A data da atividade não pode ser futura.' using errcode = 'P0001';
  end if;
  select activity_backdate_limit_days into v_limit from public.app_settings where id = 1;
  if p_activity_date < public.app_today() - coalesce(v_limit, 60) then
    raise exception 'Só é possível registrar atividades dos últimos % dias.', coalesce(v_limit, 60) using errcode = 'P0001';
  end if;
  if p_distance_km is null or p_distance_km <= 0 or p_distance_km > 100 then
    raise exception 'A distância deve ser maior que 0 e no máximo 100 km.' using errcode = 'P0001';
  end if;
  if p_distance_km <> round(p_distance_km, 2) then
    raise exception 'A distância pode ter no máximo 2 casas decimais.' using errcode = 'P0001';
  end if;
  if p_duration_seconds is null or p_duration_seconds <= 0 or p_duration_seconds > 86400 then
    raise exception 'A duração deve ser maior que zero e no máximo 24 horas.' using errcode = 'P0001';
  end if;
  if p_activity_type is null or p_activity_type not in ('run', 'walk', 'group_training', 'event') then
    raise exception 'Tipo de atividade inválido.' using errcode = 'P0001';
  end if;
  if p_activity_type = 'event' and p_event_id is null then
    raise exception 'Informe o evento relacionado para atividades do tipo "Participação em evento".' using errcode = 'P0001';
  end if;
  if p_event_id is not null and not exists (select 1 from public.events e where e.id = p_event_id) then
    raise exception 'Evento não encontrado.' using errcode = 'P0001';
  end if;
  if char_length(coalesce(v_notes, '')) > 500 then
    raise exception 'As observações devem ter no máximo 500 caracteres.' using errcode = 'P0001';
  end if;
  -- Foto: precisa estar na pasta do integrante no bucket privado.
  if p_image_path is not null and p_image_path !~ ('^activities/' || v_member::text || '/[A-Za-z0-9._-]+$') then
    raise exception 'Foto inválida.' using errcode = 'P0001';
  end if;

  -- Possível duplicidade: mesmo integrante, mesma data, não rejeitada, distância e duração ±2%.
  if not coalesce(p_confirm_duplicate, false) then
    select coalesce(jsonb_agg(jsonb_build_object(
             'id', a.id, 'activity_date', a.activity_date, 'distance_km', a.distance_km,
             'duration_seconds', a.duration_seconds, 'status', a.status)), '[]'::jsonb)
      into v_similar
      from public.activities a
     where a.member_id = v_member
       and a.activity_date = p_activity_date
       and a.status <> 'rejected'
       and abs(a.distance_km - p_distance_km) <= p_distance_km * 0.02
       and abs(a.duration_seconds - p_duration_seconds) <= p_duration_seconds * 0.02;
    if jsonb_array_length(v_similar) > 0 then
      return jsonb_build_object('ok', false, 'duplicate', true, 'similar', v_similar);
    end if;
  end if;

  -- Aprovação na mesma ação: só para quem também revisa.
  if coalesce(p_approve, false) and public.has_permission('activities.review') then
    v_status := 'approved';
  end if;

  insert into public.activities (
    member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds,
    activity_type, event_id, notes, image_path, status, reviewed_by, reviewed_at
  ) values (
    v_member, v_actor, v_source, p_client_request_id, p_activity_date, p_distance_km, p_duration_seconds,
    p_activity_type, p_event_id, v_notes, p_image_path, v_status,
    case when v_status = 'approved' then v_actor end,
    case when v_status = 'approved' then now() end
  ) returning id into v_id;

  if v_source = 'organizer' then
    perform public.log_admin_action('activity.register_for_member', 'activities', v_id, jsonb_build_object(
      'member', v_name, 'distance_km', p_distance_km, 'duration_seconds', p_duration_seconds,
      'activity_date', p_activity_date, 'status', v_status));
    perform public.notify_user(v_member, 'activity_registered_for_you', 'Atividade registrada em seu nome',
      'Um organizador registrou ' || to_char(p_distance_km, 'FM990D00') || ' km em ' || to_char(p_activity_date, 'DD/MM/YYYY')
      || case when v_status = 'approved' then ' (já aprovada).' else ' (aguardando aprovação).' end,
      '/app/historico');
  elsif v_status = 'approved' then
    perform public.log_admin_action('activity.approve', 'activities', v_id, jsonb_build_object(
      'before', jsonb_build_object('status', 'pending'), 'after', jsonb_build_object('status', 'approved'),
      'note', 'aprovada na mesma ação do registro'));
  end if;

  return jsonb_build_object('ok', true, 'id', v_id, 'status', v_status, 'repeated', false);
exception
  when unique_violation then
    -- Corrida entre duas requisições com o mesmo client_request_id.
    select * into v_existing from public.activities where client_request_id = p_client_request_id and created_by = v_actor;
    if found then
      return jsonb_build_object('ok', true, 'id', v_existing.id, 'status', v_existing.status, 'repeated', true);
    end if;
    raise;
end;
$$;

-- Busca de integrantes para "registrar para outro integrante".
create or replace function public.search_members_for_activity(p_search text default null)
returns table (id uuid, full_name text, avatar_path text)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_permission('activities.register_for_others');
  return query
  select p.id, p.full_name, p.avatar_path
    from public.profiles p
   where p.membership_status = 'approved'
     and (p_search is null or btrim(p_search) = '' or p.full_name ilike '%' || btrim(p_search) || '%')
   order by lower(p.full_name)
   limit 20;
end;
$$;

-- -----------------------------------------------------------------------------
-- Revisão (activities.review)
-- -----------------------------------------------------------------------------
create or replace function public.apply_activity_review(p_id uuid, p_approve boolean, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  a public.activities;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_name text;
begin
  select * into a from public.activities where id = p_id for update;
  if not found then
    raise exception 'Atividade não encontrada.' using errcode = 'P0001';
  end if;
  if a.status <> 'pending' then
    raise exception 'Esta atividade já foi analisada.' using errcode = 'P0001';
  end if;
  if not p_approve and (v_reason is null or char_length(v_reason) < 3 or char_length(v_reason) > 500) then
    raise exception 'Informe o motivo da rejeição (de 3 a 500 caracteres).' using errcode = 'P0001';
  end if;

  update public.activities
     set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = auth.uid(), reviewed_at = now(),
         rejection_reason = case when p_approve then null else v_reason end
   where id = p_id;

  select full_name into v_name from public.profiles where id = a.member_id;
  perform public.log_admin_action(case when p_approve then 'activity.approve' else 'activity.reject' end,
    'activities', p_id, jsonb_build_object(
      'before', jsonb_build_object('status', 'pending'),
      'after', jsonb_build_object('status', case when p_approve then 'approved' else 'rejected' end),
      'reason', v_reason, 'member', v_name,
      'distance_km', a.distance_km, 'activity_date', a.activity_date));

  if p_approve then
    perform public.notify_user(a.member_id, 'activity_approved', 'Atividade aprovada',
      to_char(a.distance_km, 'FM990D00') || ' km de ' || to_char(a.activity_date, 'DD/MM/YYYY') || ' já contam no seu painel e no ranking.',
      '/app/historico');
  else
    perform public.notify_user(a.member_id, 'activity_rejected', 'Atividade rejeitada',
      'Atividade de ' || to_char(a.activity_date, 'DD/MM/YYYY') || ' não foi aprovada. Motivo: ' || v_reason, '/app/historico');
  end if;
end;
$$;

create or replace function public.review_activity(p_activity_id uuid, p_approve boolean, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_permission('activities.review');
  perform public.apply_activity_review(p_activity_id, p_approve, p_reason);
end;
$$;

-- Em lote: tudo ou nada (se uma falhar, nenhuma é alterada).
create or replace function public.bulk_review_activities(p_activity_ids uuid[], p_approve boolean, p_reason text default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_count integer := 0;
begin
  perform public.require_permission('activities.review');
  if p_activity_ids is null or cardinality(p_activity_ids) = 0 then
    raise exception 'Selecione ao menos uma atividade.' using errcode = 'P0001';
  end if;
  if cardinality(p_activity_ids) > 100 then
    raise exception 'Selecione no máximo 100 atividades por vez.' using errcode = 'P0001';
  end if;
  foreach v_id in array (select array_agg(distinct x) from unnest(p_activity_ids) x) loop
    perform public.apply_activity_review(v_id, p_approve, p_reason);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- -----------------------------------------------------------------------------
-- Correção de atividade aprovada (guarda a versão anterior)
-- -----------------------------------------------------------------------------
create or replace function public.correct_activity(
  p_activity_id      uuid,
  p_reason           text,
  p_activity_date    date    default null,
  p_distance_km      numeric default null,
  p_duration_seconds integer default null,
  p_activity_type    text    default null,
  p_notes            text    default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  a public.activities;
  v_reason text := btrim(coalesce(p_reason, ''));
  n_date date;
  n_dist numeric;
  n_dur integer;
  n_type text;
  n_notes text;
  v_prev jsonb;
  v_new jsonb;
begin
  perform public.require_permission('activities.review');
  if char_length(v_reason) < 3 or char_length(v_reason) > 500 then
    raise exception 'Informe o motivo da correção (de 3 a 500 caracteres).' using errcode = 'P0001';
  end if;
  select * into a from public.activities where id = p_activity_id for update;
  if not found then
    raise exception 'Atividade não encontrada.' using errcode = 'P0001';
  end if;
  if a.status <> 'approved' then
    raise exception 'Só atividades aprovadas são corrigidas por aqui. Pendentes são aprovadas ou rejeitadas.' using errcode = 'P0001';
  end if;

  n_date  := coalesce(p_activity_date, a.activity_date);
  n_dist  := coalesce(p_distance_km, a.distance_km);
  n_dur   := coalesce(p_duration_seconds, a.duration_seconds);
  n_type  := coalesce(p_activity_type, a.activity_type);
  n_notes := case when p_notes is null then a.notes else nullif(btrim(p_notes), '') end;

  if n_date > public.app_today() then
    raise exception 'A data da atividade não pode ser futura.' using errcode = 'P0001';
  end if;
  if n_dist <= 0 or n_dist > 100 or n_dist <> round(n_dist, 2) then
    raise exception 'A distância deve ser maior que 0, até 100 km e com no máximo 2 casas decimais.' using errcode = 'P0001';
  end if;
  if n_dur <= 0 or n_dur > 86400 then
    raise exception 'A duração deve ser maior que zero e no máximo 24 horas.' using errcode = 'P0001';
  end if;
  if n_type not in ('run', 'walk', 'group_training', 'event') then
    raise exception 'Tipo de atividade inválido.' using errcode = 'P0001';
  end if;
  if n_type = 'event' and a.event_id is null then
    raise exception 'Atividades do tipo "Participação em evento" precisam de evento relacionado.' using errcode = 'P0001';
  end if;
  if char_length(coalesce(n_notes, '')) > 500 then
    raise exception 'As observações devem ter no máximo 500 caracteres.' using errcode = 'P0001';
  end if;
  if (n_date, n_dist, n_dur, n_type, n_notes) is not distinct from (a.activity_date, a.distance_km, a.duration_seconds, a.activity_type, a.notes) then
    raise exception 'Nenhum valor foi alterado.' using errcode = 'P0001';
  end if;

  v_prev := jsonb_build_object('activity_date', a.activity_date, 'distance_km', a.distance_km,
              'duration_seconds', a.duration_seconds, 'activity_type', a.activity_type, 'notes', a.notes);
  v_new  := jsonb_build_object('activity_date', n_date, 'distance_km', n_dist,
              'duration_seconds', n_dur, 'activity_type', n_type, 'notes', n_notes);

  insert into public.activity_revisions (activity_id, previous_values, new_values, reason, changed_by)
  values (a.id, v_prev, v_new, v_reason, auth.uid());

  update public.activities
     set activity_date = n_date, distance_km = n_dist, duration_seconds = n_dur,
         activity_type = n_type, notes = n_notes
   where id = a.id;

  perform public.log_admin_action('activity.correct', 'activities', a.id, jsonb_build_object(
    'before', v_prev, 'after', v_new, 'reason', v_reason));
  perform public.notify_user(a.member_id, 'activity_corrected', 'Atividade corrigida',
    'Uma atividade sua foi corrigida pela organização. Motivo: ' || v_reason, '/app/historico');
end;
$$;

-- -----------------------------------------------------------------------------
-- Fila administrativa de atividades (busca, filtros e paginação no servidor)
-- Quem só tem register_for_others vê apenas o que ele mesmo registrou.
-- -----------------------------------------------------------------------------
create or replace function public.admin_list_activities(
  p_status text    default 'pending',
  p_search text    default null,
  p_from   date    default null,
  p_to     date    default null,
  p_sort   text    default 'created_at',
  p_desc   boolean default true,
  p_limit  integer default 20,
  p_offset integer default 0
)
returns table (
  id uuid, member_id uuid, member_name text, member_avatar_path text, created_by_name text, source text,
  activity_date date, distance_km numeric, duration_seconds integer, pace_seconds_per_km numeric,
  activity_type text, event_id uuid, notes text, image_path text, status text, rejection_reason text,
  reviewed_by_name text, reviewed_at timestamptz, created_at timestamptz, revisions integer, total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_reviewer boolean := public.has_permission('activities.review');
  v_sort text;
begin
  if not v_reviewer and not public.has_permission('activities.register_for_others') then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  if p_status is not null and p_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Filtro de situação inválido.' using errcode = 'P0001';
  end if;
  v_sort := case p_sort
    when 'activity_date' then 'a.activity_date'
    when 'distance_km'   then 'a.distance_km'
    when 'member_name'   then 'lower(m.full_name)'
    else 'a.created_at'
  end;
  return query execute format($q$
    select a.id, a.member_id, m.full_name, m.avatar_path, c.full_name, a.source,
           a.activity_date, a.distance_km, a.duration_seconds, a.pace_seconds_per_km,
           a.activity_type, a.event_id, a.notes, a.image_path, a.status, a.rejection_reason,
           rv.full_name, a.reviewed_at, a.created_at,
           (select count(*)::integer from public.activity_revisions r where r.activity_id = a.id),
           count(*) over ()
      from public.activities a
      join public.profiles m on m.id = a.member_id
      left join public.profiles c  on c.id = a.created_by
      left join public.profiles rv on rv.id = a.reviewed_by
     where ($1 or a.created_by = auth.uid())
       and ($2 is null or a.status = $2)
       and ($3 is null or btrim($3) = '' or m.full_name ilike '%%' || btrim($3) || '%%')
       and ($4 is null or a.activity_date >= $4)
       and ($5 is null or a.activity_date <= $5)
     order by %s %s, a.id
     limit $6 offset $7
  $q$, v_sort, case when p_desc then 'desc' else 'asc' end)
  using v_reviewer, p_status, p_search, p_from, p_to,
        least(greatest(coalesce(p_limit, 20), 1), 100), greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- Histórico de correções de uma atividade (revisores).
create or replace function public.get_activity_revisions(p_activity_id uuid)
returns table (id uuid, previous_values jsonb, new_values jsonb, reason text, changed_by_name text, changed_at timestamptz)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not (public.has_permission('activities.review')
          or exists (select 1 from public.activities a where a.id = p_activity_id and a.member_id = auth.uid())) then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  return query
  select r.id, r.previous_values, r.new_values, r.reason, p.full_name, r.changed_at
    from public.activity_revisions r
    left join public.profiles p on p.id = r.changed_by
   where r.activity_id = p_activity_id
   order by r.changed_at desc;
end;
$$;

-- -----------------------------------------------------------------------------
-- Ranking (calculado; sem tabela). Limites de mês/ano no fuso America/Cuiaba.
-- -----------------------------------------------------------------------------
create or replace function public.ranking_compute(
  p_category text,
  p_period   text,
  p_year     integer,
  p_month    integer,
  p_viewer   uuid
)
returns table (rank_position bigint, user_id uuid, full_name text, avatar_path text, metric_value numeric, is_me boolean, hidden_self boolean)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_from date;
  v_to   date;
  v_types text[];
  v_today date := public.app_today();
begin
  if p_category not in ('km', 'activities', 'attendance') then
    raise exception 'Categoria de ranking inválida.' using errcode = 'P0001';
  end if;
  if p_period not in ('monthly', 'yearly', 'all') then
    raise exception 'Período de ranking inválido.' using errcode = 'P0001';
  end if;
  if p_year is not null and p_year not between 2000 and 2100 then
    raise exception 'Ano inválido.' using errcode = 'P0001';
  end if;
  if p_month is not null and p_month not between 1 and 12 then
    raise exception 'Mês inválido.' using errcode = 'P0001';
  end if;

  if p_period = 'monthly' then
    v_from := make_date(coalesce(p_year, extract(year from v_today)::int), coalesce(p_month, extract(month from v_today)::int), 1);
    v_to   := (v_from + interval '1 month')::date - 1;
  elsif p_period = 'yearly' then
    v_from := make_date(coalesce(p_year, extract(year from v_today)::int), 1, 1);
    v_to   := make_date(extract(year from v_from)::int, 12, 31);
  else
    v_from := date '2000-01-01';
    v_to   := date '2100-12-31';
  end if;

  select ranking_activity_types into v_types from public.app_settings where id = 1;

  return query
  with totals as (
    select p.id as uid, p.full_name as fname, p.avatar_path as apath,
           p.show_in_ranking as visible,
           case p_category
             when 'km' then coalesce((
               select sum(a.distance_km) from public.activities a
                where a.member_id = p.id and a.status = 'approved'
                  and a.activity_type = any (v_types) and a.activity_date between v_from and v_to), 0)
             when 'activities' then coalesce((
               select count(*) from public.activities a
                where a.member_id = p.id and a.status = 'approved'
                  and a.activity_type = any (v_types) and a.activity_date between v_from and v_to), 0)
             else coalesce((
               select count(*) from public.event_attendance ea
                join public.events e on e.id = ea.event_id
                where ea.member_id = p.id and ea.attendance_status = 'present' and e.status <> 'canceled'
                  and (e.starts_at at time zone public.app_timezone())::date between v_from and v_to), 0)
           end::numeric as val
      from public.profiles p
     where p.membership_status = 'approved'
  ),
  eligible as (
    select t.* from totals t
     where t.val > 0 and (t.visible or t.uid = p_viewer)
  )
  select rank() over (order by e.val desc), e.uid, e.fname, e.apath, e.val,
         (e.uid = p_viewer), (e.uid = p_viewer and not e.visible)
    from eligible e
   order by 1, lower(e.fname);
end;
$$;

create or replace function public.get_ranking(
  p_category text default 'km',
  p_period   text default 'monthly',
  p_year     integer default null,
  p_month    integer default null
)
returns table (rank_position bigint, user_id uuid, full_name text, avatar_path text, metric_value numeric, is_me boolean, hidden_self boolean)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_approved() then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  return query select * from public.ranking_compute(p_category, p_period, p_year, p_month, auth.uid());
end;
$$;

-- -----------------------------------------------------------------------------
-- Painel do corredor (uma chamada só)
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
    'challenges', '[]'::jsonb,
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
revoke execute on function public.create_activity(uuid, date, numeric, integer, text, uuid, uuid, text, text, boolean, boolean) from public, anon, authenticated;
revoke execute on function public.search_members_for_activity(text)                 from public, anon, authenticated;
revoke execute on function public.apply_activity_review(uuid, boolean, text)       from public, anon, authenticated;
revoke execute on function public.review_activity(uuid, boolean, text)             from public, anon, authenticated;
revoke execute on function public.bulk_review_activities(uuid[], boolean, text)    from public, anon, authenticated;
revoke execute on function public.correct_activity(uuid, text, date, numeric, integer, text, text) from public, anon, authenticated;
revoke execute on function public.admin_list_activities(text, text, date, date, text, boolean, integer, integer) from public, anon, authenticated;
revoke execute on function public.get_activity_revisions(uuid)                     from public, anon, authenticated;
revoke execute on function public.ranking_compute(text, text, integer, integer, uuid) from public, anon, authenticated;
revoke execute on function public.get_ranking(text, text, integer, integer)        from public, anon, authenticated;
revoke execute on function public.get_member_dashboard()                           from public, anon, authenticated;

grant execute on function public.create_activity(uuid, date, numeric, integer, text, uuid, uuid, text, text, boolean, boolean) to authenticated;
grant execute on function public.search_members_for_activity(text)                 to authenticated;
grant execute on function public.review_activity(uuid, boolean, text)              to authenticated;
grant execute on function public.bulk_review_activities(uuid[], boolean, text)     to authenticated;
grant execute on function public.correct_activity(uuid, text, date, numeric, integer, text, text) to authenticated;
grant execute on function public.admin_list_activities(text, text, date, date, text, boolean, integer, integer) to authenticated;
grant execute on function public.get_activity_revisions(uuid)                      to authenticated;
grant execute on function public.get_ranking(text, text, integer, integer)         to authenticated;
grant execute on function public.get_member_dashboard()                            to authenticated;
