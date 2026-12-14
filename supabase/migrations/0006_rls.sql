-- =============================================================================
-- 0006 — Row Level Security e privilégios
-- =============================================================================
-- Princípios:
--  * RLS ativada em TODAS as tabelas.
--  * Visitante anônimo (anon) não lê nenhuma tabela: usa apenas funções
--    públicas (get_public_stats, get_public_members, ...).
--  * Operações sensíveis (aprovar, revisar, marcar presença, conceder
--    permissões, ...) acontecem só por funções RPC: não há políticas de
--    escrita direta para elas.
--  * As chamadas a funções nas políticas usam "(select ...)" para serem
--    avaliadas uma vez por consulta (desempenho).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Privilégios de tabela
-- O Supabase concede ALL em tabelas novas para anon/authenticated. Ajustamos:
-- -----------------------------------------------------------------------------
revoke all on all tables    in schema public from anon;
revoke all on all sequences in schema public from anon;
alter default privileges in schema public revoke all on tables    from anon;
alter default privileges in schema public revoke all on sequences from anon;

-- TRUNCATE ignora RLS: nunca para o navegador.
revoke truncate, references, trigger on all tables in schema public from authenticated;
alter default privileges in schema public revoke truncate, references, trigger on tables from authenticated;

-- profiles: leitura sem e-mail/telefone/motivo de suspensão; edição só das colunas do próprio usuário.
revoke all on public.profiles from authenticated;
grant select (
  id, full_name, city, avatar_path, bio, role, membership_status,
  show_public_profile, show_in_ranking, photo_consent,
  terms_accepted_at, terms_version, approved_at, created_at, updated_at
) on public.profiles to authenticated;
grant update (
  full_name, phone, city, avatar_path, bio,
  show_public_profile, show_in_ranking, photo_consent
) on public.profiles to authenticated;

-- Tabelas escritas só por funções do sistema.
revoke insert, update, delete on public.member_permissions   from authenticated;
revoke insert, update, delete on public.membership_requests  from authenticated;
revoke insert, update, delete on public.event_attendance     from authenticated;
revoke insert, update, delete on public.activity_revisions   from authenticated;
revoke insert, update, delete on public.member_achievements  from authenticated;
revoke insert, update, delete on public.admin_audit_logs     from authenticated;
revoke insert, update, delete on public.app_settings         from authenticated;
revoke all                    on public.outbound_messages    from authenticated;

-- activities: criação só por create_activity(); edição direta só de colunas de conteúdo.
revoke insert, update on public.activities from authenticated;
grant update (activity_date, distance_km, duration_seconds, activity_type, event_id, notes, image_path)
  on public.activities to authenticated;

-- notifications: o usuário só marca como lida.
revoke insert, update, delete on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;

-- challenge_participants: inscrição/saída própria.
revoke update on public.challenge_participants from authenticated;

-- account_deletion_requests: só criar o próprio pedido.
revoke update, delete on public.account_deletion_requests from authenticated;

-- Auditoria: ninguém altera ou apaga (nem service_role; reforçado por gatilho).
revoke update, delete, truncate on public.admin_audit_logs from service_role;

-- -----------------------------------------------------------------------------
-- Ativar RLS
-- -----------------------------------------------------------------------------
alter table public.profiles                  enable row level security;
alter table public.member_permissions        enable row level security;
alter table public.membership_requests       enable row level security;
alter table public.events                    enable row level security;
alter table public.event_attendance          enable row level security;
alter table public.activities                enable row level security;
alter table public.activity_revisions        enable row level security;
alter table public.challenges                enable row level security;
alter table public.challenge_participants    enable row level security;
alter table public.achievements              enable row level security;
alter table public.member_achievements       enable row level security;
alter table public.posts                     enable row level security;
alter table public.post_comments             enable row level security;
alter table public.content_reports           enable row level security;
alter table public.gallery_albums            enable row level security;
alter table public.gallery_photos            enable row level security;
alter table public.notifications             enable row level security;
alter table public.admin_audit_logs          enable row level security;
alter table public.app_settings              enable row level security;
alter table public.account_deletion_requests enable row level security;
alter table public.outbound_messages         enable row level security;

-- -----------------------------------------------------------------------------
-- profiles
-- -----------------------------------------------------------------------------
create policy profiles_select on public.profiles
  for select to authenticated
  using (
    id = (select auth.uid())
    or ((select public.is_approved()) and membership_status = 'approved')
    or (select public.has_permission('members.approve'))
    or (select public.has_permission('members.manage'))
  );

create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- member_permissions (escrita via grant_permission/revoke_permission)
-- -----------------------------------------------------------------------------
create policy member_permissions_select on public.member_permissions
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_role('admin')));

-- -----------------------------------------------------------------------------
-- membership_requests (escrita via cadastro, approve_member, reject_member)
-- -----------------------------------------------------------------------------
create policy membership_requests_select on public.membership_requests
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_permission('members.approve')));

-- -----------------------------------------------------------------------------
-- events (CRUD direto por quem tem events.manage; cancelar = status, não apagar)
-- -----------------------------------------------------------------------------
create policy events_select on public.events
  for select to authenticated
  using ((select public.is_approved()) or (select public.has_permission('events.manage')));

create policy events_insert on public.events
  for insert to authenticated
  with check ((select public.has_permission('events.manage')));

create policy events_update on public.events
  for update to authenticated
  using ((select public.has_permission('events.manage')))
  with check ((select public.has_permission('events.manage')));

-- -----------------------------------------------------------------------------
-- event_attendance (escrita via confirm_attendance/cancel_attendance/mark_attendance)
-- -----------------------------------------------------------------------------
create policy event_attendance_select on public.event_attendance
  for select to authenticated
  using (
    member_id = (select auth.uid())
    or (select public.is_approved())
    or (select public.has_permission('attendance.manage'))
  );

-- -----------------------------------------------------------------------------
-- activities
-- -----------------------------------------------------------------------------
create policy activities_select on public.activities
  for select to authenticated
  using (
    member_id = (select auth.uid())
    or created_by = (select auth.uid())
    or ((select public.is_approved()) and status = 'approved')
    or (select public.has_permission('activities.review'))
  );

-- O integrante edita/exclui a própria atividade só enquanto está pendente.
create policy activities_update_own_pending on public.activities
  for update to authenticated
  using (member_id = (select auth.uid()) and status = 'pending' and (select public.is_approved()))
  with check (member_id = (select auth.uid()) and status = 'pending');

create policy activities_delete_own_pending on public.activities
  for delete to authenticated
  using (member_id = (select auth.uid()) and status = 'pending' and (select public.is_approved()));

-- -----------------------------------------------------------------------------
-- activity_revisions
-- -----------------------------------------------------------------------------
create policy activity_revisions_select on public.activity_revisions
  for select to authenticated
  using (
    (select public.has_permission('activities.review'))
    or exists (
      select 1 from public.activities a
      where a.id = activity_revisions.activity_id and a.member_id = (select auth.uid())
    )
  );

-- -----------------------------------------------------------------------------
-- challenges / challenge_participants
-- -----------------------------------------------------------------------------
create policy challenges_select on public.challenges
  for select to authenticated
  using (
    ((select public.is_approved()) and status <> 'draft')
    or (select public.has_permission('challenges.manage'))
  );

create policy challenges_insert on public.challenges
  for insert to authenticated
  with check ((select public.has_permission('challenges.manage')));

create policy challenges_update on public.challenges
  for update to authenticated
  using ((select public.has_permission('challenges.manage')))
  with check ((select public.has_permission('challenges.manage')));

create policy challenges_delete_draft on public.challenges
  for delete to authenticated
  using ((select public.has_permission('challenges.manage')) and status = 'draft');

create policy challenge_participants_select on public.challenge_participants
  for select to authenticated
  using ((select public.is_approved()) or (select public.has_permission('challenges.manage')));

create policy challenge_participants_insert_self on public.challenge_participants
  for insert to authenticated
  with check (
    member_id = (select auth.uid())
    and (select public.is_approved())
    and exists (
      select 1 from public.challenges c
      where c.id = challenge_participants.challenge_id
        and c.status = 'active'
        and c.requires_enrollment
        and c.end_date >= public.app_today()
    )
  );

create policy challenge_participants_delete_self on public.challenge_participants
  for delete to authenticated
  using (member_id = (select auth.uid()) and completed_at is null);

-- -----------------------------------------------------------------------------
-- achievements / member_achievements
-- -----------------------------------------------------------------------------
create policy achievements_select on public.achievements
  for select to authenticated
  using ((select public.is_approved()) or (select public.has_permission('challenges.manage')));

create policy achievements_insert on public.achievements
  for insert to authenticated
  with check ((select public.has_permission('challenges.manage')));

create policy achievements_update on public.achievements
  for update to authenticated
  using ((select public.has_permission('challenges.manage')))
  with check ((select public.has_permission('challenges.manage')));

create policy member_achievements_select on public.member_achievements
  for select to authenticated
  using (
    member_id = (select auth.uid())
    or ((select public.is_approved()) and revoked_at is null)
    or (select public.has_permission('challenges.manage'))
  );

-- -----------------------------------------------------------------------------
-- posts
-- -----------------------------------------------------------------------------
create policy posts_select on public.posts
  for select to authenticated
  using (
    ((select public.is_approved()) and status = 'published')
    or author_id = (select auth.uid())
    or (select public.has_permission('posts.moderate'))
  );

create policy posts_insert on public.posts
  for insert to authenticated
  with check (
    (select public.has_permission('posts.moderate'))
    or (
      (select public.is_approved())
      and post_type in ('story', 'photo')
      and visibility = 'members'
      and status = 'published'
      and exists (select 1 from public.app_settings s where s.id = 1 and s.member_posts_enabled)
    )
  );

create policy posts_update on public.posts
  for update to authenticated
  using (
    (select public.has_permission('posts.moderate'))
    or (author_id = (select auth.uid()) and status = 'published' and (select public.is_approved()))
  )
  with check (
    (select public.has_permission('posts.moderate'))
    or author_id = (select auth.uid())
  );

create policy posts_delete_own on public.posts
  for delete to authenticated
  using (
    (author_id = (select auth.uid()) and status = 'published')
    or (select public.has_permission('posts.moderate'))
  );

-- -----------------------------------------------------------------------------
-- post_comments
-- -----------------------------------------------------------------------------
create policy post_comments_select on public.post_comments
  for select to authenticated
  using (
    ((select public.is_approved()) and status = 'published')
    or author_id = (select auth.uid())
    or (select public.has_permission('posts.moderate'))
  );

create policy post_comments_insert on public.post_comments
  for insert to authenticated
  with check (
    (select public.is_approved())
    and exists (select 1 from public.app_settings s where s.id = 1 and s.comments_enabled)
    and exists (
      select 1 from public.posts p
      where p.id = post_comments.post_id and p.status = 'published'
    )
  );

create policy post_comments_update_moderator on public.post_comments
  for update to authenticated
  using ((select public.has_permission('posts.moderate')))
  with check ((select public.has_permission('posts.moderate')));

create policy post_comments_delete_own on public.post_comments
  for delete to authenticated
  using (author_id = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- content_reports
-- -----------------------------------------------------------------------------
create policy content_reports_select on public.content_reports
  for select to authenticated
  using (reported_by = (select auth.uid()) or (select public.has_permission('posts.moderate')));

create policy content_reports_insert on public.content_reports
  for insert to authenticated
  with check ((select public.is_approved()));

create policy content_reports_update_moderator on public.content_reports
  for update to authenticated
  using ((select public.has_permission('posts.moderate')))
  with check ((select public.has_permission('posts.moderate')));

-- -----------------------------------------------------------------------------
-- gallery_albums / gallery_photos
-- -----------------------------------------------------------------------------
create policy gallery_albums_select on public.gallery_albums
  for select to authenticated
  using ((select public.is_approved()) or (select public.has_permission('gallery.manage')));

create policy gallery_albums_insert on public.gallery_albums
  for insert to authenticated
  with check ((select public.has_permission('gallery.manage')));

create policy gallery_albums_update on public.gallery_albums
  for update to authenticated
  using ((select public.has_permission('gallery.manage')))
  with check ((select public.has_permission('gallery.manage')));

create policy gallery_albums_delete on public.gallery_albums
  for delete to authenticated
  using ((select public.has_permission('gallery.manage')));

create policy gallery_photos_select on public.gallery_photos
  for select to authenticated
  using (
    ((select public.is_approved()) and published)
    or (select public.has_permission('gallery.manage'))
  );

create policy gallery_photos_insert on public.gallery_photos
  for insert to authenticated
  with check ((select public.has_permission('gallery.manage')));

create policy gallery_photos_update on public.gallery_photos
  for update to authenticated
  using ((select public.has_permission('gallery.manage')))
  with check ((select public.has_permission('gallery.manage')));

create policy gallery_photos_delete on public.gallery_photos
  for delete to authenticated
  using ((select public.has_permission('gallery.manage')));

-- -----------------------------------------------------------------------------
-- notifications
-- -----------------------------------------------------------------------------
create policy notifications_select_own on public.notifications
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy notifications_update_own on public.notifications
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- admin_audit_logs: owner vê tudo; admin vê só as próprias ações.
-- Inserção apenas pelas funções do sistema (sem política de INSERT).
-- -----------------------------------------------------------------------------
create policy admin_audit_logs_select on public.admin_audit_logs
  for select to authenticated
  using (
    (select public.has_role('owner'))
    or ((select public.has_role('admin')) and actor_id = (select auth.uid()))
  );

-- -----------------------------------------------------------------------------
-- app_settings: leitura para qualquer usuário logado (inclusive pendentes,
-- que precisam saber, por ex., se podem pedir novamente). Escrita via
-- update_settings(). Visitantes usam a função pública de configurações.
-- -----------------------------------------------------------------------------
create policy app_settings_select on public.app_settings
  for select to authenticated
  using (true);

-- -----------------------------------------------------------------------------
-- account_deletion_requests (LGPD)
-- -----------------------------------------------------------------------------
create policy account_deletion_requests_select on public.account_deletion_requests
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_permission('members.manage')));

create policy account_deletion_requests_insert_own on public.account_deletion_requests
  for insert to authenticated
  with check (user_id = (select auth.uid()));

-- outbound_messages: nenhuma política — inacessível pelo navegador.
