-- =============================================================================
-- 0002 — Tabelas, restrições e chaves
-- =============================================================================
-- Regras gerais:
--  * PK UUID com gen_random_uuid() (exceto tabelas de junção e app_settings).
--  * created_at em todas as tabelas; updated_at (por gatilho) onde há edição.
--  * Valores de lista fechada usam CHECK.
--  * Colunas "históricas" de autoria (created_by, actor_id, ...) sem FK quando
--    precisam sobreviver à exclusão da conta do autor (LGPD).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- profiles
-- -----------------------------------------------------------------------------
create table public.profiles (
  id                  uuid primary key references auth.users (id) on delete cascade,
  full_name           text not null check (char_length(btrim(full_name)) between 2 and 120),
  email               text check (email is null or char_length(email) <= 254),
  phone               text check (phone is null or char_length(phone) <= 20),
  city                text check (city is null or char_length(city) <= 80),
  avatar_path         text check (avatar_path is null or char_length(avatar_path) <= 300),
  bio                 text check (bio is null or char_length(bio) <= 280),
  role                text not null default 'member'
                        check (role in ('member', 'organizer', 'admin', 'owner')),
  membership_status   text not null default 'pending'
                        check (membership_status in ('pending', 'approved', 'rejected', 'suspended')),
  show_public_profile boolean not null default false,
  show_in_ranking     boolean not null default true,
  photo_consent       boolean not null default false,
  terms_accepted_at   timestamptz,
  terms_version       text check (terms_version is null or char_length(terms_version) <= 20),
  approved_at         timestamptz,
  suspended_reason    text check (suspended_reason is null or char_length(suspended_reason) <= 500),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
comment on column public.profiles.email is 'Cópia do e-mail do Auth para busca administrativa. Nunca exposta publicamente.';

-- -----------------------------------------------------------------------------
-- member_permissions
-- -----------------------------------------------------------------------------
create table public.member_permissions (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  permission text not null check (permission = any (public.permission_list())),
  granted_by uuid references public.profiles (id) on delete set null,
  granted_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  primary key (user_id, permission)
);

-- -----------------------------------------------------------------------------
-- membership_requests (histórico; a fonte da verdade é profiles.membership_status)
-- -----------------------------------------------------------------------------
create table public.membership_requests (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references public.profiles (id) on delete cascade,
  status           text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  message          text check (message is null or char_length(message) <= 1000),
  reviewed_by      uuid references public.profiles (id) on delete set null,
  reviewed_at      timestamptz,
  rejection_reason text check (rejection_reason is null or char_length(rejection_reason) <= 500),
  created_at       timestamptz not null default now(),
  constraint membership_requests_rejection_reason_required
    check (status <> 'rejected' or char_length(btrim(coalesce(rejection_reason, ''))) >= 3)
);

-- -----------------------------------------------------------------------------
-- events
-- -----------------------------------------------------------------------------
create table public.events (
  id                  uuid primary key default gen_random_uuid(),
  title               text not null check (char_length(btrim(title)) between 3 and 120),
  description         text check (description is null or char_length(description) <= 4000),
  instructions        text check (instructions is null or char_length(instructions) <= 2000),
  starts_at           timestamptz not null,
  ends_at             timestamptz,
  location            text not null check (char_length(btrim(location)) between 2 and 160),
  address             text check (address is null or char_length(address) <= 300),
  latitude            numeric(9, 6) check (latitude is null or latitude between -90 and 90),
  longitude           numeric(9, 6) check (longitude is null or longitude between -180 and 180),
  planned_distance_km numeric(5, 2) check (planned_distance_km is null or (planned_distance_km > 0 and planned_distance_km <= 300)),
  event_type          text not null default 'group_training'
                        check (event_type in ('group_training', 'long_run', 'street_race', 'social', 'other')),
  image_path          text check (image_path is null or char_length(image_path) <= 300),
  capacity            integer check (capacity is null or capacity > 0),
  visibility          text not null default 'members' check (visibility in ('public', 'members')),
  organizer_id        uuid references public.profiles (id) on delete set null,
  status              text not null default 'scheduled' check (status in ('scheduled', 'completed', 'canceled')),
  cancel_reason       text check (cancel_reason is null or char_length(cancel_reason) <= 500),
  created_by          uuid,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint events_ends_after_start check (ends_at is null or ends_at > starts_at),
  constraint events_coordinates_pair check ((latitude is null) = (longitude is null)),
  constraint events_cancel_reason_required
    check (status <> 'canceled' or char_length(btrim(coalesce(cancel_reason, ''))) >= 3)
);

-- -----------------------------------------------------------------------------
-- event_attendance (confirmação = intenção; presença = fato)
-- -----------------------------------------------------------------------------
create table public.event_attendance (
  id                  uuid primary key default gen_random_uuid(),
  event_id            uuid not null references public.events (id) on delete cascade,
  member_id           uuid not null references public.profiles (id) on delete cascade,
  confirmation_status text not null default 'confirmed' check (confirmation_status in ('confirmed', 'canceled', 'none')),
  attendance_status   text not null default 'unmarked' check (attendance_status in ('unmarked', 'present', 'absent')),
  checked_by          uuid references public.profiles (id) on delete set null,
  checked_at          timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (event_id, member_id)
);

-- -----------------------------------------------------------------------------
-- activities
-- -----------------------------------------------------------------------------
create table public.activities (
  id                  uuid primary key default gen_random_uuid(),
  member_id           uuid not null references public.profiles (id) on delete cascade,
  created_by          uuid not null,  -- autor do registro (histórico; sem FK de propósito)
  source              text not null check (source in ('self', 'organizer')),
  client_request_id   uuid not null unique,
  activity_date       date not null check (activity_date >= date '2000-01-01'),
  distance_km         numeric(6, 2) not null check (distance_km > 0 and distance_km <= 100),
  duration_seconds    integer not null check (duration_seconds > 0 and duration_seconds <= 86400),
  pace_seconds_per_km numeric generated always as (duration_seconds / distance_km) stored,
  activity_type       text not null check (activity_type in ('run', 'walk', 'group_training', 'event')),
  event_id            uuid references public.events (id) on delete set null,
  notes               text check (notes is null or char_length(notes) <= 500),
  image_path          text check (image_path is null or char_length(image_path) <= 300),
  status              text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewed_by         uuid references public.profiles (id) on delete set null,
  reviewed_at         timestamptz,
  rejection_reason    text check (rejection_reason is null or char_length(rejection_reason) <= 500),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint activities_rejection_reason_required
    check (status <> 'rejected' or char_length(btrim(coalesce(rejection_reason, ''))) >= 3)
);
comment on column public.activities.source is 'Definida pelo sistema (self/organizer), nunca pelo navegador.';

-- -----------------------------------------------------------------------------
-- activity_revisions (correções de atividades aprovadas)
-- -----------------------------------------------------------------------------
create table public.activity_revisions (
  id              uuid primary key default gen_random_uuid(),
  activity_id     uuid not null references public.activities (id) on delete cascade,
  previous_values jsonb not null,
  new_values      jsonb not null,
  reason          text not null check (char_length(btrim(reason)) between 3 and 500),
  changed_by      uuid,
  changed_at      timestamptz not null default now(),
  created_at      timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- challenges
-- -----------------------------------------------------------------------------
create table public.challenges (
  id                  uuid primary key default gen_random_uuid(),
  title               text not null check (char_length(btrim(title)) between 3 and 120),
  description         text check (description is null or char_length(description) <= 4000),
  image_path          text check (image_path is null or char_length(image_path) <= 300),
  goal_type           text not null check (goal_type in ('collective_km', 'individual_km', 'activity_count', 'attendance_count')),
  goal_value          numeric(10, 2) not null check (goal_value > 0),
  start_date          date not null,
  end_date            date not null,
  requires_enrollment boolean not null default false,
  status              text not null default 'draft' check (status in ('draft', 'active', 'finished', 'canceled')),
  created_by          uuid,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint challenges_dates check (end_date >= start_date)
);

create table public.challenge_participants (
  challenge_id uuid not null references public.challenges (id) on delete cascade,
  member_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  joined_at    timestamptz not null default now(),
  completed_at timestamptz,
  created_at   timestamptz not null default now(),
  primary key (challenge_id, member_id)
);

-- -----------------------------------------------------------------------------
-- achievements / member_achievements
-- -----------------------------------------------------------------------------
create table public.achievements (
  id               uuid primary key default gen_random_uuid(),
  title            text not null check (char_length(btrim(title)) between 2 and 80),
  description      text check (description is null or char_length(description) <= 300),
  achievement_type text not null check (achievement_type in ('total_km', 'activity_count', 'attendance_count', 'challenge_completed')),
  threshold        numeric(10, 2) not null check (threshold > 0),
  image_path       text check (image_path is null or char_length(image_path) <= 300),
  is_active        boolean not null default true,
  sort_order       integer not null default 0,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (achievement_type, threshold)
);

create table public.member_achievements (
  id             uuid primary key default gen_random_uuid(),
  member_id      uuid not null references public.profiles (id) on delete cascade,
  achievement_id uuid not null references public.achievements (id) on delete restrict,
  unlocked_at    timestamptz not null default now(),
  revoked_at     timestamptz,
  revoked_reason text check (revoked_reason is null or char_length(revoked_reason) <= 500),
  created_at     timestamptz not null default now(),
  unique (member_id, achievement_id),
  constraint member_achievements_revoke_reason
    check (revoked_at is null or char_length(btrim(coalesce(revoked_reason, ''))) >= 3)
);

-- -----------------------------------------------------------------------------
-- Mural
-- -----------------------------------------------------------------------------
create table public.posts (
  id                uuid primary key default gen_random_uuid(),
  author_id         uuid references public.profiles (id) on delete set null,
  title             text check (title is null or char_length(title) <= 160),
  content           text not null check (char_length(btrim(content)) between 1 and 5000),
  image_path        text check (image_path is null or char_length(image_path) <= 300),
  post_type         text not null check (post_type in ('announcement', 'story', 'photo', 'event_result', 'achievement', 'organizer_message')),
  visibility        text not null default 'members' check (visibility in ('public', 'members')),
  status            text not null default 'published' check (status in ('published', 'hidden', 'removed')),
  moderation_reason text check (moderation_reason is null or char_length(moderation_reason) <= 500),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);

create table public.post_comments (
  id         uuid primary key default gen_random_uuid(),
  post_id    uuid not null references public.posts (id) on delete cascade,
  author_id  uuid references public.profiles (id) on delete set null,
  content    text not null check (char_length(btrim(content)) between 1 and 500),
  status     text not null default 'published' check (status in ('published', 'hidden', 'removed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.content_reports (
  id          uuid primary key default gen_random_uuid(),
  post_id     uuid references public.posts (id) on delete cascade,
  comment_id  uuid references public.post_comments (id) on delete cascade,
  reported_by uuid references public.profiles (id) on delete set null,
  reason      text not null check (char_length(btrim(reason)) between 3 and 500),
  status      text not null default 'open' check (status in ('open', 'resolved')),
  resolved_by uuid references public.profiles (id) on delete set null,
  resolved_at timestamptz,
  created_at  timestamptz not null default now(),
  constraint content_reports_one_target check (num_nonnulls(post_id, comment_id) = 1)
);

-- -----------------------------------------------------------------------------
-- Galeria
-- -----------------------------------------------------------------------------
create table public.gallery_albums (
  id           uuid primary key default gen_random_uuid(),
  title        text not null check (char_length(btrim(title)) between 2 and 120),
  description  text check (description is null or char_length(description) <= 2000),
  album_type   text not null default 'general' check (album_type in ('meeting', 'event', 'challenge', 'general')),
  event_id     uuid references public.events (id) on delete set null,
  challenge_id uuid references public.challenges (id) on delete set null,
  album_date   date,
  cover_path   text check (cover_path is null or char_length(cover_path) <= 300),
  visibility   text not null default 'members' check (visibility in ('public', 'members')),
  created_by   uuid,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create table public.gallery_photos (
  id                uuid primary key default gen_random_uuid(),
  album_id          uuid not null references public.gallery_albums (id) on delete cascade,
  title             text check (title is null or char_length(title) <= 120),
  description       text check (description is null or char_length(description) <= 1000),
  storage_path      text not null check (char_length(storage_path) <= 300),
  public_path       text check (public_path is null or char_length(public_path) <= 300),
  taken_at          date,
  visibility        text not null default 'members' check (visibility in ('public', 'members')),
  published         boolean not null default false,
  consent_confirmed boolean not null default false,
  uploaded_by       uuid,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint gallery_photos_public_needs_consent
    check (not (published and visibility = 'public') or consent_confirmed)
);
comment on column public.gallery_photos.storage_path is 'Caminho no bucket private-media (original).';
comment on column public.gallery_photos.public_path  is 'Caminho da cópia no bucket public-media enquanto a foto estiver publicada e pública.';

-- -----------------------------------------------------------------------------
-- notifications
-- -----------------------------------------------------------------------------
create table public.notifications (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references public.profiles (id) on delete cascade,
  title             text not null check (char_length(title) between 1 and 160),
  message           text not null check (char_length(message) between 1 and 1000),
  notification_type text not null default 'general' check (notification_type in (
    'new_member_request', 'membership_approved', 'membership_rejected',
    'membership_suspended', 'membership_reactivated', 'role_changed', 'permission_changed',
    'event_reminder', 'event_canceled', 'event_updated', 'attendance_marked',
    'activity_approved', 'activity_rejected', 'activity_corrected', 'activity_registered_for_you',
    'achievement_unlocked', 'challenge_started', 'challenge_completed', 'challenge_goal_reached',
    'post_moderated', 'general'
  )),
  link              text check (link is null or (link like '/%' and link not like '//%' and char_length(link) <= 300)),
  read_at           timestamptz,
  created_at        timestamptz not null default now()
);
comment on column public.notifications.link is 'Somente caminhos internos da aplicação (começando com /).';

-- -----------------------------------------------------------------------------
-- admin_audit_logs (imutável: sem UPDATE/DELETE para nenhum papel)
-- -----------------------------------------------------------------------------
create table public.admin_audit_logs (
  id          uuid primary key default gen_random_uuid(),
  actor_id    uuid,          -- sem FK: o registro sobrevive à exclusão da conta
  action      text not null check (char_length(action) between 2 and 80),
  entity_type text not null check (char_length(entity_type) between 2 and 60),
  entity_id   uuid,
  details     jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- app_settings (linha única, id = 1)
-- -----------------------------------------------------------------------------
create table public.app_settings (
  id                            integer primary key default 1 check (id = 1),
  community_name                text not null default 'Passos com Propósito Run' check (char_length(community_name) between 2 and 80),
  tagline                       text not null default 'Não importa o ritmo. Importa caminhar juntos.' check (char_length(tagline) <= 160),
  city                          text not null default 'Sorriso, MT' check (char_length(city) <= 80),
  logo_path                     text check (logo_path is null or char_length(logo_path) <= 300),
  hero_image_path               text check (hero_image_path is null or char_length(hero_image_path) <= 300),
  about_text                    text check (about_text is null or char_length(about_text) <= 4000),
  social_links                  jsonb not null default '{}'::jsonb check (jsonb_typeof(social_links) = 'object'),
  whatsapp                      text check (whatsapp is null or char_length(whatsapp) <= 30),
  participation_rules           text check (participation_rules is null or char_length(participation_rules) <= 10000),
  privacy_policy                text check (privacy_policy is null or char_length(privacy_policy) <= 50000),
  terms_text                    text check (terms_text is null or char_length(terms_text) <= 50000),
  terms_version                 text not null default '1.0' check (char_length(terms_version) between 1 and 20),
  allow_reapply                 boolean not null default true,
  member_posts_enabled          boolean not null default false,
  comments_enabled              boolean not null default false,
  public_ranking_enabled        boolean not null default false,
  public_members_enabled        boolean not null default false,
  ranking_activity_types        text[] not null default array['run', 'walk', 'group_training', 'event']::text[]
                                  check (ranking_activity_types <@ array['run', 'walk', 'group_training', 'event']::text[]),
  activity_backdate_limit_days  integer not null default 60 check (activity_backdate_limit_days between 1 and 3650),
  updated_by                    uuid,
  created_at                    timestamptz not null default now(),
  updated_at                    timestamptz not null default now()
);

-- A linha única é configuração essencial (não é dado de conteúdo): existe
-- sempre, mesmo em produção onde o seed.sql não é executado automaticamente.
insert into public.app_settings (id) values (1) on conflict (id) do nothing;

-- -----------------------------------------------------------------------------
-- LGPD: pedidos de exclusão de conta (processados por quem tem members.manage)
-- -----------------------------------------------------------------------------
create table public.account_deletion_requests (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles (id) on delete cascade,
  reason       text check (reason is null or char_length(reason) <= 1000),
  status       text not null default 'open' check (status in ('open', 'processing', 'completed', 'rejected')),
  processed_by uuid,
  processed_at timestamptz,
  created_at   timestamptz not null default now()
);
create unique index account_deletion_requests_one_open
  on public.account_deletion_requests (user_id) where status in ('open', 'processing');

-- -----------------------------------------------------------------------------
-- Integração futura (WhatsApp): fila de saída. Nada é enviado por enquanto.
-- -----------------------------------------------------------------------------
create table public.outbound_messages (
  id                uuid primary key default gen_random_uuid(),
  channel           text not null default 'whatsapp' check (channel in ('whatsapp')),
  recipient_user_id uuid references public.profiles (id) on delete cascade,
  template          text not null check (char_length(template) between 1 and 80),
  payload           jsonb not null default '{}'::jsonb,
  status            text not null default 'queued' check (status in ('queued', 'sent', 'failed', 'canceled')),
  error             text,
  created_at        timestamptz not null default now(),
  processed_at      timestamptz
);
comment on table public.outbound_messages is 'Estrutura para integração futura com WhatsApp. Nenhum envio está implementado.';
