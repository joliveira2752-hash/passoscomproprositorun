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
