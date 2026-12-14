-- ===== supabase/migrations/0012_wall_gallery.sql =====
-- =============================================================================
-- 0012 — Fase 6: mural (publicações, comentários, denúncias, moderação) e galeria
-- =============================================================================
-- Arquivos: o banco guarda caminhos (nunca URLs).
--   posts públicos:   public-media/posts/<arquivo>
--   posts de membros: private-media/posts/<author_id>/<arquivo>   (URL assinada)
--   galeria:          original em private-media/gallery/<album>/<arquivo> (storage_path)
--                     cópia pública em public-media/gallery/<arquivo>   (public_path, só se publicada e pública)
-- A cópia/remoção do arquivo é feita pelo navegador de quem tem gallery.manage (o banco não move arquivos);
-- o banco garante que public_path só existe quando a foto está publicada, pública e com consentimento.
-- =============================================================================

alter table public.posts add column if not exists photo_consent_confirmed boolean not null default false;
alter table public.posts drop constraint if exists posts_public_image_needs_consent;
alter table public.posts add constraint posts_public_image_needs_consent
  check (not (visibility = 'public' and image_path is not null) or photo_consent_confirmed);

create unique index if not exists content_reports_open_post_uidx    on public.content_reports (reported_by, post_id)    where status = 'open' and post_id is not null;
create unique index if not exists content_reports_open_comment_uidx on public.content_reports (reported_by, comment_id) where status = 'open' and comment_id is not null;

-- -----------------------------------------------------------------------------
-- Guardas de publicações
-- -----------------------------------------------------------------------------
create or replace function public.posts_media_guard()
returns trigger
language plpgsql
as $$
begin
  if new.image_path is not null and (tg_op = 'INSERT' or new.image_path is distinct from old.image_path or new.visibility is distinct from old.visibility) then
    if tg_op = 'UPDATE' and new.visibility is distinct from old.visibility and new.image_path is not distinct from old.image_path then
      raise exception 'Publicação com imagem não muda de visibilidade. Crie uma nova.' using errcode = 'P0001';
    end if;
    if new.visibility = 'public' then
      if new.image_path !~ '^posts/[A-Za-z0-9._-]+$' then
        raise exception 'Caminho de imagem inválido.' using errcode = 'P0001';
      end if;
    elsif new.author_id is null or new.image_path !~ ('^posts/' || new.author_id::text || '/[A-Za-z0-9._-]+$') then
      raise exception 'Caminho de imagem inválido.' using errcode = 'P0001';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists posts_media_guard on public.posts;
create trigger posts_media_guard before insert or update on public.posts
  for each row execute function public.posts_media_guard();

create or replace function public.posts_moderation_guard()
returns trigger
language plpgsql
as $$
begin
  if new.status in ('hidden', 'removed') and new.status is distinct from old.status
     and char_length(btrim(coalesce(new.moderation_reason, ''))) < 3 then
    raise exception 'Informe o motivo da moderação.' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
drop trigger if exists posts_moderation_guard on public.posts;
create trigger posts_moderation_guard before update on public.posts
  for each row execute function public.posts_moderation_guard();

-- Denúncia nova avisa quem modera
create or replace function public.content_reports_notify()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.notify_permission_holders('posts.moderate', 'general', 'Nova denúncia no mural',
    'Um conteúdo foi denunciado e aguarda análise.', '/admin/publicacoes', new.reported_by);
  return null;
end;
$$;
drop trigger if exists content_reports_notify on public.content_reports;
create trigger content_reports_notify after insert on public.content_reports
  for each row execute function public.content_reports_notify();

-- Conquista desbloqueada vira publicação só para quem tem perfil público
create or replace function public.member_achievements_post()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
  v_title text;
begin
  select p.full_name into v_name from public.profiles p
   where p.id = new.member_id and p.show_public_profile and p.membership_status = 'approved';
  if v_name is null then return null; end if;
  select a.title into v_title from public.achievements a where a.id = new.achievement_id;
  insert into public.posts (author_id, title, content, post_type, visibility, status)
  values (new.member_id, 'Nova conquista', v_name || ' desbloqueou a conquista "' || v_title || '".', 'achievement', 'public', 'published');
  return null;
end;
$$;
drop trigger if exists member_achievements_post on public.member_achievements;
create trigger member_achievements_post after insert on public.member_achievements
  for each row execute function public.member_achievements_post();

-- -----------------------------------------------------------------------------
-- Guarda da galeria
-- -----------------------------------------------------------------------------
create or replace function public.gallery_photos_guard()
returns trigger
language plpgsql
as $$
begin
  if new.storage_path !~ '^gallery/[A-Za-z0-9._/-]+$' or new.storage_path like '%..%' then
    raise exception 'Caminho do arquivo inválido.' using errcode = 'P0001';
  end if;
  if new.published and new.visibility = 'public' then
    if new.public_path is null or new.public_path !~ '^gallery/[A-Za-z0-9._-]+$' then
      raise exception 'Foto pública precisa da cópia pública.' using errcode = 'P0001';
    end if;
    if not new.consent_confirmed then
      raise exception 'Confirme que as pessoas da foto autorizaram a publicação.' using errcode = 'P0001';
    end if;
  else
    new.public_path := null;  -- fora de public-media assim que deixa de ser pública
  end if;
  return new;
end;
$$;
drop trigger if exists gallery_photos_guard on public.gallery_photos;
create trigger gallery_photos_guard before insert or update on public.gallery_photos
  for each row execute function public.gallery_photos_guard();

-- -----------------------------------------------------------------------------
-- Configuração do mural (settings.manage)
-- -----------------------------------------------------------------------------
create or replace function public.get_feature_flags()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select case when public.is_approved() or public.has_permission('settings.manage')
              then jsonb_build_object('member_posts_enabled', s.member_posts_enabled, 'comments_enabled', s.comments_enabled)
              else null end
    from public.app_settings s where s.id = 1
$$;

create or replace function public.set_community_features(p_member_posts boolean, p_comments boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_permission('settings.manage');
  update public.app_settings set member_posts_enabled = p_member_posts, comments_enabled = p_comments where id = 1;
  perform public.log_admin_action('settings_updated', 'settings', null,
    jsonb_build_object('member_posts_enabled', p_member_posts, 'comments_enabled', p_comments));
end;
$$;

-- -----------------------------------------------------------------------------
-- Leitura do mural
-- -----------------------------------------------------------------------------
create or replace function public.list_posts(p_type text default null, p_scope text default 'feed', p_limit integer default 20, p_offset integer default 0)
returns table (
  id uuid, author_id uuid, author_name text, author_avatar text, title text, content text, image_path text,
  post_type text, visibility text, status text, moderation_reason text, created_at timestamptz,
  comments_count integer, open_reports integer, total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_moderator boolean := public.has_permission('posts.moderate');
begin
  if p_scope = 'moderation' then
    if not v_moderator then raise exception 'Sem permissão.' using errcode = '42501'; end if;
  elsif not public.is_approved() then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query
  select po.id, po.author_id, pr.full_name, pr.avatar_path, po.title, po.content, po.image_path,
         po.post_type, po.visibility, po.status, po.moderation_reason, po.created_at,
         (select count(*)::integer from public.post_comments c where c.post_id = po.id and c.status = 'published'),
         (select count(*)::integer from public.content_reports r where r.post_id = po.id and r.status = 'open'),
         count(*) over ()
    from public.posts po
    left join public.profiles pr on pr.id = po.author_id
   where (p_scope = 'moderation' or po.status = 'published')
     and (p_type is null or po.post_type = p_type)
   order by po.created_at desc
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0);
end;
$$;

create or replace function public.list_comments(p_post_id uuid)
returns table (id uuid, author_id uuid, author_name text, author_avatar text, content text, status text, created_at timestamptz, mine boolean)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_moderator boolean := public.has_permission('posts.moderate');
begin
  if not (public.is_approved() or v_moderator) then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  return query
  select c.id, c.author_id, pr.full_name, pr.avatar_path, c.content, c.status, c.created_at, (c.author_id = auth.uid())
    from public.post_comments c left join public.profiles pr on pr.id = c.author_id
   where c.post_id = p_post_id and (c.status = 'published' or v_moderator or c.author_id = auth.uid())
   order by c.created_at
   limit 200;
end;
$$;

-- -----------------------------------------------------------------------------
-- Moderação e denúncias
-- -----------------------------------------------------------------------------
create or replace function public.moderate_post(p_id uuid, p_status text, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  po public.posts%rowtype;
begin
  perform public.require_permission('posts.moderate');
  if p_status not in ('published', 'hidden', 'removed') then
    raise exception 'Situação inválida.' using errcode = 'P0001';
  end if;
  if p_status <> 'published' and char_length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'Informe o motivo da moderação.' using errcode = 'P0001';
  end if;
  select * into po from public.posts where id = p_id for update;
  if not found then raise exception 'Publicação não encontrada.' using errcode = 'P0001'; end if;
  update public.posts set status = p_status,
         moderation_reason = case when p_status = 'published' then null else left(btrim(p_reason), 500) end
   where id = p_id;
  perform public.log_admin_action('post_moderated', 'post', p_id,
    jsonb_build_object('status', p_status, 'reason', left(btrim(coalesce(p_reason, '')), 500)));
  if po.author_id is not null and po.author_id <> auth.uid() and p_status <> 'published' then
    perform public.notify_user(po.author_id, 'post_moderated',
      case p_status when 'hidden' then 'Publicação ocultada' else 'Publicação removida' end,
      'Motivo: ' || left(btrim(p_reason), 300), '/app/mural');
  end if;
  -- denúncias abertas sobre o item ficam resolvidas pela decisão
  update public.content_reports set status = 'resolved' where post_id = p_id and status = 'open';
end;
$$;

create or replace function public.moderate_comment(p_id uuid, p_status text, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.post_comments%rowtype;
begin
  perform public.require_permission('posts.moderate');
  if p_status not in ('published', 'hidden', 'removed') then
    raise exception 'Situação inválida.' using errcode = 'P0001';
  end if;
  if p_status <> 'published' and char_length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'Informe o motivo da moderação.' using errcode = 'P0001';
  end if;
  select * into c from public.post_comments where id = p_id for update;
  if not found then raise exception 'Comentário não encontrado.' using errcode = 'P0001'; end if;
  update public.post_comments set status = p_status where id = p_id;
  perform public.log_admin_action('comment_moderated', 'comment', p_id,
    jsonb_build_object('status', p_status, 'reason', left(btrim(coalesce(p_reason, '')), 500)));
  if c.author_id is not null and c.author_id <> auth.uid() and p_status <> 'published' then
    perform public.notify_user(c.author_id, 'post_moderated', 'Comentário ocultado',
      'Motivo: ' || left(btrim(p_reason), 300), '/app/mural');
  end if;
  update public.content_reports set status = 'resolved' where comment_id = p_id and status = 'open';
end;
$$;

create or replace function public.report_content(p_post_id uuid default null, p_comment_id uuid default null, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_approved() then
    raise exception 'Sem permissão.' using errcode = '42501';
  end if;
  if num_nonnulls(p_post_id, p_comment_id) <> 1 then
    raise exception 'Escolha uma publicação ou um comentário.' using errcode = 'P0001';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'Conte rapidamente o motivo da denúncia.' using errcode = 'P0001';
  end if;
  begin
    insert into public.content_reports (post_id, comment_id, reported_by, reason)
    values (p_post_id, p_comment_id, auth.uid(), left(btrim(p_reason), 500));
  exception when unique_violation then
    raise exception 'Você já denunciou este conteúdo.' using errcode = 'P0001';
  end;
end;
$$;

create or replace function public.list_reports(p_status text default 'open')
returns table (
  id uuid, post_id uuid, comment_id uuid, target_type text, excerpt text, target_status text,
  reporter_name text, reason text, status text, created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_permission('posts.moderate');
  return query
  select r.id, r.post_id, r.comment_id,
         case when r.post_id is not null then 'post' else 'comment' end,
         left(coalesce(po.content, c.content), 200),
         coalesce(po.status, c.status),
         pr.full_name, r.reason, r.status, r.created_at
    from public.content_reports r
    left join public.posts po on po.id = r.post_id
    left join public.post_comments c on c.id = r.comment_id
    left join public.profiles pr on pr.id = r.reported_by
   where p_status is null or r.status = p_status
   order by r.created_at desc limit 100;
end;
$$;

create or replace function public.resolve_report(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_permission('posts.moderate');
  update public.content_reports set status = 'resolved' where id = p_id and status = 'open';
  if not found then raise exception 'Denúncia não encontrada ou já resolvida.' using errcode = 'P0001'; end if;
  perform public.log_admin_action('report_resolved', 'report', p_id, '{}'::jsonb);
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke execute on function public.posts_media_guard()                       from public, anon, authenticated;
revoke execute on function public.posts_moderation_guard()                  from public, anon, authenticated;
revoke execute on function public.content_reports_notify()                  from public, anon, authenticated;
revoke execute on function public.member_achievements_post()                from public, anon, authenticated;
revoke execute on function public.gallery_photos_guard()                    from public, anon, authenticated;
revoke execute on function public.get_feature_flags()                       from public, anon, authenticated;
revoke execute on function public.set_community_features(boolean, boolean)  from public, anon, authenticated;
revoke execute on function public.list_posts(text, text, integer, integer)  from public, anon, authenticated;
revoke execute on function public.list_comments(uuid)                       from public, anon, authenticated;
revoke execute on function public.moderate_post(uuid, text, text)          from public, anon, authenticated;
revoke execute on function public.moderate_comment(uuid, text, text)       from public, anon, authenticated;
revoke execute on function public.report_content(uuid, uuid, text)         from public, anon, authenticated;
revoke execute on function public.list_reports(text)                       from public, anon, authenticated;
revoke execute on function public.resolve_report(uuid)                     from public, anon, authenticated;

grant execute on function public.get_feature_flags()                       to authenticated;
grant execute on function public.set_community_features(boolean, boolean)  to authenticated;
grant execute on function public.list_posts(text, text, integer, integer)  to authenticated;
grant execute on function public.list_comments(uuid)                       to authenticated;
grant execute on function public.moderate_post(uuid, text, text)          to authenticated;
grant execute on function public.moderate_comment(uuid, text, text)       to authenticated;
grant execute on function public.report_content(uuid, uuid, text)         to authenticated;
grant execute on function public.list_reports(text)                       to authenticated;
grant execute on function public.resolve_report(uuid)                     to authenticated;

-- ===== supabase/migrations/0013_public_admin_dashboard.sql =====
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

-- ===== supabase/migrations/0014_lgpd.sql =====
-- Fase 8: LGPD — exportar os próprios dados e pedir exclusão da conta.
create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'exported_at', now(),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = v_me),
    'activities', coalesce((select jsonb_agg(to_jsonb(a) order by a.activity_date) from public.activities a where a.member_id = v_me), '[]'::jsonb),
    'attendance', coalesce((select jsonb_agg(to_jsonb(e)) from public.event_attendance e where e.member_id = v_me), '[]'::jsonb),
    'achievements', coalesce((select jsonb_agg(to_jsonb(m)) from public.member_achievements m where m.member_id = v_me), '[]'::jsonb),
    'deletion_requests', coalesce((select jsonb_agg(to_jsonb(d)) from public.account_deletion_requests d where d.user_id = v_me), '[]'::jsonb)
  );
end;
$$;

create or replace function public.request_account_deletion(p_reason text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  if exists (select 1 from public.account_deletion_requests where user_id = v_me and status in ('open', 'processing')) then
    raise exception 'Você já tem um pedido de exclusão em andamento.' using errcode = 'P0001';
  end if;
  insert into public.account_deletion_requests (user_id, reason) values (v_me, nullif(btrim(p_reason), ''));
  perform public.notify_permission_holders('members.manage', 'general', 'Pedido de exclusão de conta',
    'Um integrante pediu a exclusão da conta e dos dados.', '/admin/membros');
end;
$$;

revoke execute on function public.export_my_data()                   from public, anon, authenticated;
revoke execute on function public.request_account_deletion(text)     from public, anon, authenticated;
grant execute on function public.export_my_data()                    to authenticated;
grant execute on function public.request_account_deletion(text)     to authenticated;

-- ===== supabase/migrations/0015_deletion_requests.sql =====
-- Tratamento dos pedidos de exclusão de conta (LGPD) por quem tem members.manage.
create or replace function public.list_deletion_requests(p_status text default 'open')
returns table (id uuid, user_id uuid, full_name text, member_role text, reason text, status text, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_permission('members.manage');
  return query
    select d.id, d.user_id, p.full_name, p.role, d.reason, d.status, d.created_at
    from public.account_deletion_requests d join public.profiles p on p.id = d.user_id
    where (p_status = 'open' and d.status in ('open', 'processing')) or (p_status <> 'open' and d.status = p_status)
    order by d.created_at;
end;
$$;

-- 'complete' apaga a conta e os dados pessoais (cascata); 'reject' só encerra o pedido com aviso.
create or replace function public.process_deletion_request(p_id uuid, p_action text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_req record;
  v_role text;
begin
  perform public.require_permission('members.manage');
  select * into v_req from public.account_deletion_requests where id = p_id and status in ('open', 'processing') for update;
  if not found then
    raise exception 'Pedido não encontrado ou já tratado.' using errcode = 'P0001';
  end if;
  if p_action = 'reject' then
    if char_length(btrim(coalesce(p_note, ''))) < 3 then
      raise exception 'Informe o motivo da recusa.' using errcode = 'P0001';
    end if;
    update public.account_deletion_requests set status = 'rejected', processed_by = auth.uid(), processed_at = now() where id = p_id;
    perform public.notify_user(v_req.user_id, 'general', 'Pedido de exclusão não atendido', left(p_note, 900), null);
    perform public.log_admin_action('deletion_rejected', 'profile', v_req.user_id, '{}'::jsonb);
  elsif p_action = 'complete' then
    select role into v_role from public.profiles where id = v_req.user_id;
    if v_role = 'owner' then
      raise exception 'O dono não pode ser excluído. Transfira a titularidade antes.' using errcode = 'P0001';
    end if;
    if v_role = 'admin' and not public.has_role('owner') then
      raise exception 'Só o dono pode excluir um administrador.' using errcode = 'P0001';
    end if;
    if v_req.user_id = auth.uid() then
      raise exception 'Você não pode tratar o seu próprio pedido.' using errcode = 'P0001';
    end if;
    perform public.log_admin_action('account_deleted', 'profile', v_req.user_id, '{}'::jsonb);
    delete from auth.users where id = v_req.user_id;
  else
    raise exception 'Ação inválida.' using errcode = 'P0001';
  end if;
end;
$$;

revoke execute on function public.list_deletion_requests(text)            from public, anon, authenticated;
revoke execute on function public.process_deletion_request(uuid, text, text) from public, anon, authenticated;
grant execute on function public.list_deletion_requests(text)            to authenticated;
grant execute on function public.process_deletion_request(uuid, text, text) to authenticated;

