-- =============================================================================
-- 0007 — Storage: buckets e políticas
-- =============================================================================
-- Convenção de caminhos (o banco guarda o caminho, nunca a URL):
--
--  public-media (leitura pública)
--    brand/...         logo e capa          -> settings.manage
--    events/...        imagens de eventos   -> events.manage
--    gallery/...       cópias publicadas    -> gallery.manage
--    challenges/...    imagens de desafios  -> challenges.manage
--    achievements/...  medalhas             -> challenges.manage
--    posts/...         imagens de comunicados públicos -> posts.moderate
--
--  private-media (somente URL assinada)
--    activities/<user_id>/...  foto da atividade (dono; revisores leem;
--                              quem registra para terceiros pode enviar)
--    gallery/...               originais da galeria (gallery.manage escreve;
--                              membros leem só fotos publicadas)
--    posts/<user_id>/...       imagens de publicações de membros
--
--  avatars (privado; URL assinada)
--    <user_id>/...             foto de perfil
-- =============================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('public-media',  'public-media',  true,  8388608, array['image/jpeg', 'image/png', 'image/webp']),
  ('private-media', 'private-media', false, 8388608, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars',       'avatars',       false, 8388608, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Quem pode escrever em public-media, por pasta.
create or replace function public.can_write_public_media(p_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case (storage.foldername(p_name))[1]
    when 'brand'        then public.has_permission('settings.manage')
    when 'events'       then public.has_permission('events.manage')
    when 'gallery'      then public.has_permission('gallery.manage')
    when 'challenges'   then public.has_permission('challenges.manage')
    when 'achievements' then public.has_permission('challenges.manage')
    when 'posts'        then public.has_permission('posts.moderate')
    else false
  end
$$;

-- Primeiro segmento do caminho como UUID (ou null se não for UUID).
create or replace function public.storage_owner_segment(p_name text, p_position integer default 1)
returns uuid
language sql
immutable
as $$
  select case
    when (storage.foldername(p_name))[p_position] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then ((storage.foldername(p_name))[p_position])::uuid
  end
$$;

revoke execute on function public.can_write_public_media(text)          from public, anon, authenticated;
revoke execute on function public.storage_owner_segment(text, integer)  from public, anon, authenticated;
grant  execute on function public.can_write_public_media(text)          to authenticated;
grant  execute on function public.storage_owner_segment(text, integer)  to anon, authenticated;

-- -----------------------------------------------------------------------------
-- public-media
-- -----------------------------------------------------------------------------
create policy "public-media: leitura" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'public-media');

create policy "public-media: envio" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'public-media' and public.can_write_public_media(name));

create policy "public-media: alteração" on storage.objects
  for update to authenticated
  using (bucket_id = 'public-media' and public.can_write_public_media(name))
  with check (bucket_id = 'public-media' and public.can_write_public_media(name));

create policy "public-media: exclusão" on storage.objects
  for delete to authenticated
  using (bucket_id = 'public-media' and public.can_write_public_media(name));

-- -----------------------------------------------------------------------------
-- private-media
-- -----------------------------------------------------------------------------
create policy "private-media: leitura" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'private-media' and (
      -- fotos de atividades
      ((storage.foldername(name))[1] = 'activities' and (
          public.storage_owner_segment(name, 2) = (select auth.uid())
          or (select public.has_permission('activities.review'))
          or (select public.has_permission('activities.register_for_others'))
      ))
      -- galeria: gestores sempre; membros só fotos publicadas
      or ((storage.foldername(name))[1] = 'gallery' and (
          (select public.has_permission('gallery.manage'))
          or ((select public.is_approved()) and exists (
                select 1 from public.gallery_photos gp
                where gp.storage_path = objects.name and gp.published))
      ))
      -- imagens de publicações de membros
      or ((storage.foldername(name))[1] = 'posts' and (
          public.storage_owner_segment(name, 2) = (select auth.uid())
          or (select public.is_approved())
      ))
    )
  );

create policy "private-media: envio" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'private-media' and (
      ((storage.foldername(name))[1] = 'activities' and (
          (public.storage_owner_segment(name, 2) = (select auth.uid()) and (select public.is_approved()))
          or (select public.has_permission('activities.register_for_others'))
      ))
      or ((storage.foldername(name))[1] = 'gallery' and (select public.has_permission('gallery.manage')))
      or ((storage.foldername(name))[1] = 'posts'
          and public.storage_owner_segment(name, 2) = (select auth.uid())
          and (select public.is_approved()))
    )
  );

create policy "private-media: alteração" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'private-media' and (
      ((storage.foldername(name))[1] in ('activities', 'posts')
        and public.storage_owner_segment(name, 2) = (select auth.uid()))
      or ((storage.foldername(name))[1] = 'gallery' and (select public.has_permission('gallery.manage')))
    )
  )
  with check (
    bucket_id = 'private-media' and (
      ((storage.foldername(name))[1] in ('activities', 'posts')
        and public.storage_owner_segment(name, 2) = (select auth.uid()))
      or ((storage.foldername(name))[1] = 'gallery' and (select public.has_permission('gallery.manage')))
    )
  );

create policy "private-media: exclusão" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'private-media' and (
      ((storage.foldername(name))[1] in ('activities', 'posts')
        and public.storage_owner_segment(name, 2) = (select auth.uid()))
      or ((storage.foldername(name))[1] = 'gallery' and (select public.has_permission('gallery.manage')))
      or ((storage.foldername(name))[1] = 'activities' and (select public.has_permission('activities.review')))
      or ((storage.foldername(name))[1] = 'posts' and (select public.has_permission('posts.moderate')))
    )
  );

-- -----------------------------------------------------------------------------
-- avatars
-- -----------------------------------------------------------------------------
create policy "avatars: leitura" on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'avatars' and (
      public.storage_owner_segment(name, 1) = (select auth.uid())
      or (select public.is_approved())
      or public.is_public_profile(public.storage_owner_segment(name, 1))
    )
  );

create policy "avatars: envio" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'avatars' and public.storage_owner_segment(name, 1) = (select auth.uid()));

create policy "avatars: alteração" on storage.objects
  for update to authenticated
  using (bucket_id = 'avatars' and public.storage_owner_segment(name, 1) = (select auth.uid()))
  with check (bucket_id = 'avatars' and public.storage_owner_segment(name, 1) = (select auth.uid()));

create policy "avatars: exclusão" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars' and public.storage_owner_segment(name, 1) = (select auth.uid()));

-- A política de leitura de avatares também é avaliada para visitantes;
-- is_approved() devolve false para eles.
grant execute on function public.is_approved() to anon;
