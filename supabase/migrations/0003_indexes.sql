-- =============================================================================
-- 0003 — Índices
-- =============================================================================

-- Obrigatórios (seção 17)
create index activities_member_date_idx        on public.activities (member_id, activity_date);
create index activities_status_date_idx        on public.activities (status, activity_date);
create index event_attendance_member_status_idx on public.event_attendance (member_id, attendance_status);
create index events_starts_status_idx          on public.events (starts_at, status);
create index notifications_user_read_idx       on public.notifications (user_id, read_at);
create index posts_status_visibility_created_idx on public.posts (status, visibility, created_at desc);
create index gallery_photos_album_published_idx on public.gallery_photos (album_id, published);
create index admin_audit_logs_created_idx      on public.admin_audit_logs (created_at desc);
create index profiles_status_role_idx          on public.profiles (membership_status, role);

-- Uma solicitação pendente por usuário.
create unique index membership_requests_one_pending
  on public.membership_requests (user_id) where status = 'pending';

-- Complementares (chaves estrangeiras e filtros frequentes)
create index membership_requests_status_created_idx on public.membership_requests (status, created_at desc);
create index activities_event_idx               on public.activities (event_id) where event_id is not null;
create index activities_created_by_idx          on public.activities (created_by);
create index activity_revisions_activity_idx    on public.activity_revisions (activity_id, changed_at desc);
create index event_attendance_event_idx         on public.event_attendance (event_id, confirmation_status);
create index challenges_status_dates_idx        on public.challenges (status, start_date, end_date);
create index challenge_participants_member_idx  on public.challenge_participants (member_id);
create index member_achievements_member_idx     on public.member_achievements (member_id, unlocked_at desc);
create index post_comments_post_idx             on public.post_comments (post_id, created_at);
create index content_reports_status_idx         on public.content_reports (status, created_at desc);
create index gallery_albums_date_idx            on public.gallery_albums (album_date desc);
create index admin_audit_logs_actor_idx         on public.admin_audit_logs (actor_id, created_at desc);
create index admin_audit_logs_entity_idx        on public.admin_audit_logs (entity_type, entity_id);
create index profiles_full_name_idx             on public.profiles (lower(full_name));
create index outbound_messages_status_idx       on public.outbound_messages (status, created_at);
