-- Fase 7: dashboard administrativo, dados públicos (sem login) e configurações.

-- Painel administrativo (organizer+). Uma chamada só.
create or replace function public.get_admin_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_today date := public.app_today();
  v_month date := date_trunc('month', public.app_today())::date;
  v_from  date := (date_trunc('month', public.app_today()) - interval '5 months')::date;
  r jsonb;
begin
  if not public.has_role('organizer') then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  select jsonb_build_object(
    'approved_members', (select count(*) from public.profiles where membership_status = 'approved'),
    'pending_requests', (select count(*) from public.profiles where membership_status = 'pending'),
    'pending_activities', (select count(*) from public.activities where status = 'pending'),
    'km_month', coalesce((select sum(distance_km) from public.activities where status = 'approved' and activity_date >= v_month), 0),
    'scheduled_events', (select count(*) from public.events where status = 'scheduled' and starts_at >= now()),
    'attendances_month', (select count(*) from public.event_attendance ea join public.events e on e.id = ea.event_id
                           where ea.attendance_status = 'present' and e.starts_at >= v_month),
    'active_challenges', (select count(*) from public.challenges where status = 'active'),
    'km_by_month', coalesce((select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'),
        'km', coalesce((select sum(a.distance_km) from public.activities a where a.status = 'approved' and date_trunc('month', a.activity_date) = m), 0),
        'activities', (select count(*) from public.activities a where a.status = 'approved' and date_trunc('month', a.activity_date) = m)) order by m)
        from generate_series(v_from, v_month, interval '1 month') m), '[]'::jsonb),
    'growth_by_month', coalesce((select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'),
        'members', (select count(*) from public.profiles p where p.approved_at is not null and date_trunc('month', p.approved_at) <= m)) order by m)
        from generate_series(v_from, v_month, interval '1 month') m), '[]'::jsonb),
    'participation', coalesce((select jsonb_agg(x order by (x->>'starts_at')) from (
        select jsonb_build_object('title', e.title, 'starts_at', e.starts_at,
          'confirmed', (select count(*) from public.event_attendance ea where ea.event_id = e.id and ea.confirmation_status = 'confirmed'),
          'present', (select count(*) from public.event_attendance ea where ea.event_id = e.id and ea.attendance_status = 'present')) x
        from public.events e where e.status = 'completed' order by e.starts_at desc limit 6) t), '[]'::jsonb)
  ) into r;
  return r;
end;
$$;

-- Números públicos (agregados; nenhum dado pessoal).
create or replace function public.get_public_overview()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'members', (select count(*) from public.profiles where membership_status = 'approved'),
    'km_total', coalesce((select sum(distance_km) from public.activities where status = 'approved'), 0),
    'events_held', (select count(*) from public.events where status = 'completed' and visibility = 'public'),
    'next_event', (select jsonb_build_object('id', e.id, 'title', e.title, 'starts_at', e.starts_at, 'location', e.location,
                     'planned_distance_km', e.planned_distance_km, 'event_type', e.event_type)
                   from public.events e where e.visibility = 'public' and e.status = 'scheduled'
                     and coalesce(e.ends_at, e.starts_at + interval '3 hours') >= now()
                   order by e.starts_at limit 1)
  );
$$;

create or replace function public.get_public_events(p_scope text default 'upcoming', p_limit integer default 20)
returns table (id uuid, title text, description text, starts_at timestamptz, ends_at timestamptz, location text, address text,
               planned_distance_km numeric, event_type text, status text)
language sql
stable
security definer
set search_path = public
as $$
  select e.id, e.title, e.description, e.starts_at, e.ends_at, e.location, e.address, e.planned_distance_km, e.event_type, e.status
  from public.events e
  where e.visibility = 'public'
    and ((p_scope = 'past' and (e.status = 'completed' or coalesce(e.ends_at, e.starts_at + interval '3 hours') < now()) and e.status <> 'canceled')
      or (p_scope <> 'past' and e.status = 'scheduled' and coalesce(e.ends_at, e.starts_at + interval '3 hours') >= now()))
  order by case when p_scope = 'past' then e.starts_at end desc, e.starts_at asc
  limit least(greatest(p_limit, 1), 50);
$$;

-- Galeria pública: só fotos publicadas, públicas, com consentimento e cópia pública.
create or replace function public.get_public_gallery(p_limit integer default 60)
returns table (id uuid, title text, public_path text, album_title text, album_id uuid)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.title, p.public_path, a.title, a.id
  from public.gallery_photos p join public.gallery_albums a on a.id = p.album_id
  where p.published and p.visibility = 'public' and p.consent_confirmed and p.public_path is not null
  order by p.created_at desc
  limit least(greatest(p_limit, 1), 120);
$$;

-- Conquistas públicas: catálogo + quantos integrantes já têm (sem nomes).
create or replace function public.get_public_achievements()
returns table (id uuid, title text, description text, achievement_type text, threshold numeric, holders bigint)
language sql
stable
security definer
set search_path = public
as $$
  select a.id, a.title, a.description, a.achievement_type, a.threshold,
         (select count(*) from public.member_achievements m where m.achievement_id = a.id and m.revoked_at is null)
  from public.achievements a where a.is_active order by a.sort_order, a.threshold;
$$;

-- Integrantes públicos: só com a chave ligada e quem optou por perfil público. Sem telefone/e-mail.
create or replace function public.get_public_members(p_limit integer default 60)
returns table (full_name text, avatar_path text, joined_year integer)
language sql
stable
security definer
set search_path = public
as $$
  select p.full_name, p.avatar_path, extract(year from p.approved_at)::integer
  from public.profiles p, public.app_settings s
  where s.id = 1 and s.public_members_enabled
    and p.membership_status = 'approved' and p.show_public_profile
  order by p.full_name
  limit least(greatest(p_limit, 1), 200);
$$;

-- Ranking público de km: só com a chave ligada e só quem optou por perfil público e ranking.
create or replace function public.get_public_ranking(p_period text default 'monthly')
returns table (rank_position bigint, full_name text, metric_value numeric)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.app_settings s where s.id = 1 and s.public_ranking_enabled) then
    return;
  end if;
  return query
    select row_number() over (order by r.metric_value desc, r.full_name), r.full_name, r.metric_value
    from public.ranking_compute('km', case when p_period in ('monthly', 'yearly', 'all') then p_period else 'monthly' end, null, null, null) r
    join public.profiles p on p.id = r.user_id
    where p.show_public_profile and p.show_in_ranking
    order by 1
    limit 20;
end;
$$;

-- Configurações (settings.manage). Só campos permitidos; auditado.
create or replace function public.update_settings(p_values jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  k text;
  allowed text[] := array['community_name','tagline','city','about_text','whatsapp','participation_rules','privacy_policy','terms_text',
    'terms_version','allow_reapply','public_ranking_enabled','public_members_enabled','activity_backdate_limit_days','social_links'];
begin
  perform public.require_permission('settings.manage');
  for k in select jsonb_object_keys(p_values) loop
    if not (k = any (allowed)) then
      raise exception 'Campo de configuração inválido: %', k using errcode = 'P0001';
    end if;
  end loop;
  update public.app_settings s set
    community_name = coalesce(p_values->>'community_name', s.community_name),
    tagline = coalesce(p_values->>'tagline', s.tagline),
    city = coalesce(p_values->>'city', s.city),
    about_text = case when p_values ? 'about_text' then nullif(p_values->>'about_text', '') else s.about_text end,
    whatsapp = case when p_values ? 'whatsapp' then nullif(p_values->>'whatsapp', '') else s.whatsapp end,
    participation_rules = case when p_values ? 'participation_rules' then nullif(p_values->>'participation_rules', '') else s.participation_rules end,
    privacy_policy = case when p_values ? 'privacy_policy' then nullif(p_values->>'privacy_policy', '') else s.privacy_policy end,
    terms_text = case when p_values ? 'terms_text' then nullif(p_values->>'terms_text', '') else s.terms_text end,
    terms_version = coalesce(p_values->>'terms_version', s.terms_version),
    allow_reapply = coalesce((p_values->>'allow_reapply')::boolean, s.allow_reapply),
    public_ranking_enabled = coalesce((p_values->>'public_ranking_enabled')::boolean, s.public_ranking_enabled),
    public_members_enabled = coalesce((p_values->>'public_members_enabled')::boolean, s.public_members_enabled),
    activity_backdate_limit_days = coalesce((p_values->>'activity_backdate_limit_days')::integer, s.activity_backdate_limit_days),
    social_links = coalesce(p_values->'social_links', s.social_links),
    updated_by = auth.uid()
  where s.id = 1;
  perform public.log_admin_action('settings_updated', 'settings', null, jsonb_build_object('fields', (select jsonb_agg(x) from jsonb_object_keys(p_values) x)));
end;
$$;

revoke execute on function public.get_admin_dashboard()                       from public, anon, authenticated;
revoke execute on function public.get_public_overview()                       from public, anon, authenticated;
revoke execute on function public.get_public_events(text, integer)           from public, anon, authenticated;
revoke execute on function public.get_public_gallery(integer)                from public, anon, authenticated;
revoke execute on function public.get_public_achievements()                  from public, anon, authenticated;
revoke execute on function public.get_public_members(integer)                from public, anon, authenticated;
revoke execute on function public.get_public_ranking(text)                   from public, anon, authenticated;
revoke execute on function public.update_settings(jsonb)                     from public, anon, authenticated;
grant execute on function public.get_admin_dashboard()  to authenticated;
grant execute on function public.update_settings(jsonb) to authenticated;
grant execute on function public.get_public_overview()       to anon, authenticated;
grant execute on function public.get_public_events(text, integer) to anon, authenticated;
grant execute on function public.get_public_gallery(integer) to anon, authenticated;
grant execute on function public.get_public_achievements()   to anon, authenticated;
grant execute on function public.get_public_members(integer) to anon, authenticated;
grant execute on function public.get_public_ranking(text)    to anon, authenticated;
