-- ===== supabase/migrations/0001_base.sql =====
-- =============================================================================
-- 0001 — Base: utilitários comuns
-- PASSOS COM PROPÓSITO RUN
-- =============================================================================
-- Convenções do projeto:
--  * Toda função SECURITY DEFINER usa "set search_path = public" e qualifica
--    os objetos com o schema.
--  * Funções nascem SEM permissão de execução para anon/authenticated; cada
--    migration concede explicitamente o que for necessário.
--  * Datas "do dia" são calculadas no fuso America/Cuiaba.
-- =============================================================================

-- Fuso oficial da comunidade (Sorriso, MT).
create or replace function public.app_timezone()
returns text
language sql
immutable
as $$ select 'America/Cuiaba'::text $$;

-- Data de hoje no fuso da comunidade.
create or replace function public.app_today()
returns date
language sql
stable
as $$ select (now() at time zone public.app_timezone())::date $$;

-- Ordem hierárquica dos papéis: member < organizer < admin < owner.
create or replace function public.role_rank(p_role text)
returns integer
language sql
immutable
as $$
  select case p_role
    when 'member'    then 1
    when 'organizer' then 2
    when 'admin'     then 3
    when 'owner'     then 4
    else 0
  end
$$;

-- Lista fechada de permissões granulares (seção 7).
create or replace function public.permission_list()
returns text[]
language sql
immutable
as $$
  select array[
    'members.approve',
    'members.manage',
    'events.manage',
    'attendance.manage',
    'activities.register_for_others',
    'activities.review',
    'challenges.manage',
    'posts.moderate',
    'gallery.manage',
    'settings.manage'
  ]::text[]
$$;

-- Gatilho genérico: mantém updated_at.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Indica se o comando atual veio diretamente do navegador (PostgREST com a
-- chave anon ou com um usuário logado), e não de uma função do sistema.
-- Dentro de funções SECURITY DEFINER, current_user é o dono da função.
create or replace function public.is_client_request()
returns boolean
language sql
stable
as $$ select current_user in ('anon', 'authenticated') $$;

revoke execute on function public.app_timezone()       from public, anon, authenticated;
revoke execute on function public.app_today()          from public, anon, authenticated;
revoke execute on function public.role_rank(text)      from public, anon, authenticated;
revoke execute on function public.permission_list()    from public, anon, authenticated;
revoke execute on function public.set_updated_at()     from public, anon, authenticated;
revoke execute on function public.is_client_request()  from public, anon, authenticated;

-- Usados dentro de políticas RLS/gatilhos executados como "authenticated".
grant execute on function public.app_timezone()      to authenticated;
grant execute on function public.app_today()         to authenticated;
grant execute on function public.role_rank(text)     to authenticated;
grant execute on function public.permission_list()   to authenticated;
grant execute on function public.is_client_request() to authenticated, anon;

-- ===== supabase/migrations/0002_tables.sql =====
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

-- ===== supabase/migrations/0003_indexes.sql =====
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

-- ===== supabase/migrations/0004_access_helpers.sql =====
-- =============================================================================
-- 0004 — Funções auxiliares de acesso (seção 18)
-- =============================================================================
-- Todas SECURITY DEFINER + STABLE + search_path fixo.
--
-- Nota: a especificação chama uma delas de current_role(). Em PostgreSQL,
-- CURRENT_ROLE é palavra reservada (sinônimo de current_user) e
-- "select current_role()" não compila. Por isso a função chama-se
-- current_app_role().
--
-- Regra: papéis e permissões só valem para quem está com
-- membership_status = 'approved'. Um admin suspenso não tem poderes.
-- =============================================================================

-- Versões que recebem o usuário (uso interno: gatilhos e funções do sistema).
create or replace function public.user_role(p_user_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select p.role
  from public.profiles p
  where p.id = p_user_id
    and p.membership_status = 'approved'
$$;

create or replace function public.user_has_permission(p_user_id uuid, p_permission text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select case
      when not (p_permission = any (public.permission_list())) then false
      when p.role in ('owner', 'admin') then true
      when p.role = 'organizer' then exists (
        select 1 from public.member_permissions mp
        where mp.user_id = p.id and mp.permission = p_permission
      )
      else false
    end
    from public.profiles p
    where p.id = p_user_id
      and p.membership_status = 'approved'
  ), false)
$$;

-- Versões para o usuário da requisição (auth.uid()).
create or replace function public.is_approved()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.membership_status = 'approved'
  )
$$;

-- Papel do usuário atual (independe do status; use has_role para decidir acesso).
create or replace function public.current_app_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select p.role from public.profiles p where p.id = auth.uid()
$$;

-- Verdadeiro se o usuário atual está aprovado e tem papel >= p_min_role.
create or replace function public.has_role(p_min_role text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    public.role_rank(public.user_role(auth.uid())) >= public.role_rank(p_min_role)
      and public.role_rank(p_min_role) > 0,
    false)
$$;

create or replace function public.has_permission(p_permission text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.user_has_permission(auth.uid(), p_permission)
$$;

-- Perfil público? (usado pela política de leitura de avatares para visitantes)
create or replace function public.is_public_profile(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = p_user_id
      and p.membership_status = 'approved'
      and p.show_public_profile
  )
$$;

-- Perfil completo do próprio usuário (inclui e-mail e telefone, que não são
-- legíveis por SELECT direto na tabela).
create or replace function public.get_my_profile()
returns setof public.profiles
language sql
stable
security definer
set search_path = public
as $$
  select * from public.profiles where id = auth.uid()
$$;

-- Permissões efetivas do usuário atual (para a interface exibir/ocultar).
create or replace function public.get_my_permissions()
returns text[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(perm order by perm), '{}'::text[])
  from unnest(public.permission_list()) as perm
  where public.user_has_permission(auth.uid(), perm)
$$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke execute on function public.user_role(uuid)                 from public, anon, authenticated;
revoke execute on function public.user_has_permission(uuid, text) from public, anon, authenticated;
revoke execute on function public.is_approved()                   from public, anon, authenticated;
revoke execute on function public.current_app_role()              from public, anon, authenticated;
revoke execute on function public.has_role(text)                  from public, anon, authenticated;
revoke execute on function public.has_permission(text)            from public, anon, authenticated;
revoke execute on function public.is_public_profile(uuid)         from public, anon, authenticated;
revoke execute on function public.get_my_profile()                from public, anon, authenticated;
revoke execute on function public.get_my_permissions()            from public, anon, authenticated;

grant execute on function public.is_approved()             to authenticated;
grant execute on function public.current_app_role()        to authenticated;
grant execute on function public.has_role(text)            to authenticated;
grant execute on function public.has_permission(text)      to authenticated;
grant execute on function public.get_my_profile()          to authenticated;
grant execute on function public.get_my_permissions()      to authenticated;
-- Necessária nas políticas de Storage avaliadas também para visitantes.
grant execute on function public.is_public_profile(uuid)   to anon, authenticated;

-- ===== supabase/migrations/0005_triggers.sql =====
-- =============================================================================
-- 0005 — Funções internas e gatilhos
-- =============================================================================
-- Funções internas (log, notificação) NÃO são executáveis pelo navegador:
-- só são chamadas por gatilhos e por outras funções SECURITY DEFINER.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Auditoria: escrita interna
-- -----------------------------------------------------------------------------
create or replace function public.log_admin_action(
  p_action      text,
  p_entity_type text,
  p_entity_id   uuid,
  p_details     jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.admin_audit_logs (actor_id, action, entity_type, entity_id, details)
  values (auth.uid(), p_action, p_entity_type, p_entity_id, coalesce(p_details, '{}'::jsonb));
end;
$$;

-- -----------------------------------------------------------------------------
-- Notificações: escrita interna
-- -----------------------------------------------------------------------------
create or replace function public.notify_user(
  p_user_id uuid,
  p_type    text,
  p_title   text,
  p_message text,
  p_link    text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notifications (user_id, notification_type, title, message, link)
  values (p_user_id, p_type, left(p_title, 160), left(p_message, 1000), p_link);
end;
$$;

-- Notifica todos os usuários aprovados que têm a permissão informada.
create or replace function public.notify_permission_holders(
  p_permission text,
  p_type       text,
  p_title      text,
  p_message    text,
  p_link       text default null,
  p_except     uuid default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notifications (user_id, notification_type, title, message, link)
  select p.id, p_type, left(p_title, 160), left(p_message, 1000), p_link
  from public.profiles p
  where p.membership_status = 'approved'
    and p.id is distinct from p_except
    and public.user_has_permission(p.id, p_permission);
end;
$$;

-- -----------------------------------------------------------------------------
-- Cadastro: auth.users -> profiles + membership_requests
-- O gatilho IGNORA role/status enviados pelo navegador: usa os padrões.
-- -----------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_meta          jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_full_name     text;
  v_terms_version text;
  v_accepted      boolean;
begin
  v_full_name := nullif(btrim(left(v_meta ->> 'full_name', 120)), '');
  if v_full_name is null or char_length(v_full_name) < 2 then
    v_full_name := split_part(coalesce(new.email, 'Integrante'), '@', 1);
  end if;
  if char_length(v_full_name) < 2 then
    v_full_name := 'Integrante';
  end if;

  v_accepted := coalesce((v_meta ->> 'terms_accepted')::boolean, false);
  select s.terms_version into v_terms_version from public.app_settings s where s.id = 1;

  insert into public.profiles (
    id, full_name, email, phone, city, bio,
    terms_accepted_at, terms_version
  ) values (
    new.id,
    v_full_name,
    new.email,
    nullif(btrim(left(v_meta ->> 'phone', 20)), ''),
    nullif(btrim(left(v_meta ->> 'city', 80)), ''),
    nullif(btrim(left(v_meta ->> 'bio', 280)), ''),
    case when v_accepted then now() end,
    case when v_accepted then v_terms_version end
  );
  -- role = 'member' e membership_status = 'pending' vêm dos padrões da tabela.

  insert into public.membership_requests (user_id, status, message)
  values (new.id, 'pending', nullif(btrim(left(v_meta ->> 'message', 1000)), ''));

  perform public.notify_permission_holders(
    'members.approve',
    'new_member_request',
    'Nova solicitação de cadastro',
    v_full_name || ' pediu para fazer parte da comunidade.',
    '/admin/solicitacoes'
  );

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Mantém a cópia do e-mail sincronizada quando o usuário troca no Auth.
create or replace function public.handle_user_email_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end;
$$;

create trigger on_auth_user_email_changed
  after update of email on auth.users
  for each row
  when (old.email is distinct from new.email)
  execute function public.handle_user_email_change();

-- -----------------------------------------------------------------------------
-- profiles: reforço da proteção de colunas
-- (as permissões de coluna já impedem; o gatilho é a segunda barreira)
-- -----------------------------------------------------------------------------
create or replace function public.profiles_guard()
returns trigger
language plpgsql
as $$
begin
  if public.is_client_request() then
    if new.id                is distinct from old.id
       or new.role              is distinct from old.role
       or new.membership_status is distinct from old.membership_status
       or new.approved_at       is distinct from old.approved_at
       or new.suspended_reason  is distinct from old.suspended_reason
       or new.email             is distinct from old.email
       or new.terms_accepted_at is distinct from old.terms_accepted_at
       or new.terms_version     is distinct from old.terms_version
       or new.created_at        is distinct from old.created_at then
      raise exception 'Você não tem permissão para alterar este campo do perfil.'
        using errcode = '42501';
    end if;
    new.full_name := btrim(new.full_name);
  end if;
  return new;
end;
$$;

create trigger profiles_guard
  before update on public.profiles
  for each row execute function public.profiles_guard();

-- -----------------------------------------------------------------------------
-- Auditoria imutável: nenhum papel altera ou apaga registros
-- -----------------------------------------------------------------------------
create or replace function public.audit_logs_immutable()
returns trigger
language plpgsql
as $$
begin
  raise exception 'Registros de auditoria não podem ser alterados nem apagados.'
    using errcode = '42501';
end;
$$;

create trigger admin_audit_logs_no_update_delete
  before update or delete on public.admin_audit_logs
  for each row execute function public.audit_logs_immutable();

create trigger admin_audit_logs_no_truncate
  before truncate on public.admin_audit_logs
  for each statement execute function public.audit_logs_immutable();

-- -----------------------------------------------------------------------------
-- Auditoria genérica de CRUD administrativo feito direto pelo navegador
-- (eventos, desafios, conquistas, álbuns, fotos). Ações feitas por funções
-- RPC registram eventos próprios e podem desligar este registro com
-- set_config('app.skip_generic_audit', 'on', true).
-- current_setting('role') continua 'authenticated' dentro de SECURITY DEFINER.
-- -----------------------------------------------------------------------------
create or replace function public.audit_row_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role    text := coalesce(current_setting('role', true), '');
  v_skip    text := coalesce(current_setting('app.skip_generic_audit', true), '');
  v_old     jsonb;
  v_new     jsonb;
  v_id      uuid;
  v_action  text;
begin
  if v_role not in ('authenticated', 'anon') or v_skip = 'on' then
    return null;
  end if;

  if tg_op in ('UPDATE', 'DELETE') then v_old := to_jsonb(old); end if;
  if tg_op in ('INSERT', 'UPDATE') then v_new := to_jsonb(new); end if;

  -- Em UPDATE, guarda só os campos alterados.
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(k, v_old -> k), jsonb_object_agg(k, v_new -> k)
      into v_old, v_new
    from jsonb_object_keys(v_new) as k
    where (v_old -> k) is distinct from (v_new -> k)
      and k <> 'updated_at';
    if v_new is null then
      return null; -- nada mudou de fato
    end if;
  end if;

  v_id := coalesce((v_new ->> 'id'), (v_old ->> 'id'), (to_jsonb(new) ->> 'id'))::uuid;
  v_action := tg_table_name || '.' || lower(tg_op);

  insert into public.admin_audit_logs (actor_id, action, entity_type, entity_id, details)
  values (auth.uid(), v_action, tg_table_name, v_id,
          jsonb_strip_nulls(jsonb_build_object('before', v_old, 'after', v_new)));
  return null;
end;
$$;

create trigger events_audit            after insert or update or delete on public.events
  for each row execute function public.audit_row_change();
create trigger challenges_audit        after insert or update or delete on public.challenges
  for each row execute function public.audit_row_change();
create trigger achievements_audit      after insert or update or delete on public.achievements
  for each row execute function public.audit_row_change();
create trigger gallery_albums_audit    after insert or update or delete on public.gallery_albums
  for each row execute function public.audit_row_change();
create trigger gallery_photos_audit    after insert or update or delete on public.gallery_photos
  for each row execute function public.audit_row_change();

-- -----------------------------------------------------------------------------
-- Autoria definida pelo servidor (nunca pelo navegador)
-- Uso: force_actor_column('<coluna>')
-- -----------------------------------------------------------------------------
create or replace function public.force_actor_column()
returns trigger
language plpgsql
as $$
declare
  v_col text := tg_argv[0];
begin
  if tg_op = 'INSERT' then
    if public.is_client_request() then
      new := jsonb_populate_record(new, jsonb_build_object(v_col, auth.uid()));
    end if;
  else
    -- Em UPDATE a autoria original é preservada.
    new := jsonb_populate_record(new, jsonb_build_object(v_col, to_jsonb(old) -> v_col));
  end if;
  return new;
end;
$$;

create trigger events_actor           before insert or update on public.events
  for each row execute function public.force_actor_column('created_by');
create trigger challenges_actor       before insert or update on public.challenges
  for each row execute function public.force_actor_column('created_by');
create trigger gallery_albums_actor   before insert or update on public.gallery_albums
  for each row execute function public.force_actor_column('created_by');
create trigger gallery_photos_actor   before insert or update on public.gallery_photos
  for each row execute function public.force_actor_column('uploaded_by');

-- -----------------------------------------------------------------------------
-- activities: validações que dependem da data de hoje e de configurações
-- (as funções RPC validam o mesmo; aqui é a barreira para edições diretas)
-- -----------------------------------------------------------------------------
create or replace function public.activities_validate()
returns trigger
language plpgsql
as $$
declare
  v_limit integer;
begin
  if tg_op = 'INSERT' or new.activity_date is distinct from old.activity_date then
    if new.activity_date > public.app_today() then
      raise exception 'A data da atividade não pode ser futura.' using errcode = '23514';
    end if;
    if public.is_client_request() then
      select s.activity_backdate_limit_days into v_limit from public.app_settings s where s.id = 1;
      if new.activity_date < public.app_today() - coalesce(v_limit, 60) then
        raise exception 'A data da atividade ultrapassa o prazo de % dias para registro retroativo.', coalesce(v_limit, 60)
          using errcode = '23514';
      end if;
    end if;
  end if;

  if new.activity_type = 'event' and new.event_id is null
     and (tg_op = 'INSERT' or new.activity_type is distinct from old.activity_type
          or new.event_id is distinct from old.event_id) then
    raise exception 'Informe o evento relacionado para atividades do tipo "Participação em evento".'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger activities_validate
  before insert or update on public.activities
  for each row execute function public.activities_validate();

-- -----------------------------------------------------------------------------
-- posts: autor definido pelo servidor; só moderadores mudam status/tipo/visibilidade
-- -----------------------------------------------------------------------------
create or replace function public.posts_guard()
returns trigger
language plpgsql
as $$
declare
  v_is_moderator boolean;
begin
  if not public.is_client_request() then
    return new;
  end if;
  v_is_moderator := public.has_permission('posts.moderate');

  if tg_op = 'INSERT' then
    new.author_id := auth.uid();
    if not v_is_moderator then
      new.status := 'published';
      new.visibility := 'members';
      new.moderation_reason := null;
    end if;
  else
    if new.author_id is distinct from old.author_id or new.created_at is distinct from old.created_at then
      raise exception 'Você não tem permissão para esta alteração.' using errcode = '42501';
    end if;
    if not v_is_moderator and (
         new.status            is distinct from old.status
      or new.visibility        is distinct from old.visibility
      or new.post_type         is distinct from old.post_type
      or new.moderation_reason is distinct from old.moderation_reason) then
      raise exception 'Você não tem permissão para esta alteração.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create trigger posts_guard
  before insert or update on public.posts
  for each row execute function public.posts_guard();

create or replace function public.post_comments_guard()
returns trigger
language plpgsql
as $$
begin
  if not public.is_client_request() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.author_id := auth.uid();
    new.status := 'published';
  elsif new.author_id is distinct from old.author_id
     or new.post_id   is distinct from old.post_id
     or new.content   is distinct from old.content
     or new.created_at is distinct from old.created_at then
    raise exception 'Comentários não podem ser editados.' using errcode = '42501';
  end if;
  return new;
end;
$$;

create trigger post_comments_guard
  before insert or update on public.post_comments
  for each row execute function public.post_comments_guard();

create or replace function public.content_reports_guard()
returns trigger
language plpgsql
as $$
begin
  if not public.is_client_request() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.reported_by := auth.uid();
    new.status := 'open';
    new.resolved_by := null;
    new.resolved_at := null;
  else
    if new.reported_by is distinct from old.reported_by
       or new.post_id   is distinct from old.post_id
       or new.comment_id is distinct from old.comment_id
       or new.reason    is distinct from old.reason then
      raise exception 'Você não tem permissão para esta alteração.' using errcode = '42501';
    end if;
    if new.status is distinct from old.status then
      new.resolved_by := case when new.status = 'resolved' then auth.uid() end;
      new.resolved_at := case when new.status = 'resolved' then now() end;
    end if;
  end if;
  return new;
end;
$$;

create trigger content_reports_guard
  before insert or update on public.content_reports
  for each row execute function public.content_reports_guard();

create or replace function public.challenge_participants_guard()
returns trigger
language plpgsql
as $$
begin
  if public.is_client_request() then
    new.member_id := auth.uid();
    new.completed_at := null;
    new.joined_at := now();
  end if;
  return new;
end;
$$;

create trigger challenge_participants_guard
  before insert on public.challenge_participants
  for each row execute function public.challenge_participants_guard();

create or replace function public.account_deletion_requests_guard()
returns trigger
language plpgsql
as $$
begin
  if public.is_client_request() then
    new.user_id := auth.uid();
    new.status := 'open';
    new.processed_by := null;
    new.processed_at := null;
  end if;
  return new;
end;
$$;

create trigger account_deletion_requests_guard
  before insert on public.account_deletion_requests
  for each row execute function public.account_deletion_requests_guard();

-- -----------------------------------------------------------------------------
-- updated_at
-- -----------------------------------------------------------------------------
create trigger profiles_updated_at          before update on public.profiles          for each row execute function public.set_updated_at();
create trigger events_updated_at            before update on public.events            for each row execute function public.set_updated_at();
create trigger event_attendance_updated_at  before update on public.event_attendance  for each row execute function public.set_updated_at();
create trigger activities_updated_at        before update on public.activities        for each row execute function public.set_updated_at();
create trigger challenges_updated_at        before update on public.challenges        for each row execute function public.set_updated_at();
create trigger achievements_updated_at      before update on public.achievements      for each row execute function public.set_updated_at();
create trigger posts_updated_at             before update on public.posts             for each row execute function public.set_updated_at();
create trigger post_comments_updated_at     before update on public.post_comments     for each row execute function public.set_updated_at();
create trigger gallery_albums_updated_at    before update on public.gallery_albums    for each row execute function public.set_updated_at();
create trigger gallery_photos_updated_at    before update on public.gallery_photos    for each row execute function public.set_updated_at();
create trigger app_settings_updated_at      before update on public.app_settings      for each row execute function public.set_updated_at();

-- -----------------------------------------------------------------------------
-- Privilégios: funções internas não são executáveis pelo navegador
-- (gatilhos disparam independentemente de EXECUTE)
-- -----------------------------------------------------------------------------
revoke execute on function public.log_admin_action(text, text, uuid, jsonb)                      from public, anon, authenticated;
revoke execute on function public.notify_user(uuid, text, text, text, text)                       from public, anon, authenticated;
revoke execute on function public.notify_permission_holders(text, text, text, text, text, uuid)   from public, anon, authenticated;
revoke execute on function public.handle_new_user()                 from public, anon, authenticated;
revoke execute on function public.handle_user_email_change()        from public, anon, authenticated;
revoke execute on function public.profiles_guard()                  from public, anon, authenticated;
revoke execute on function public.audit_logs_immutable()            from public, anon, authenticated;
revoke execute on function public.audit_row_change()                from public, anon, authenticated;
revoke execute on function public.force_actor_column()              from public, anon, authenticated;
revoke execute on function public.activities_validate()             from public, anon, authenticated;
revoke execute on function public.posts_guard()                     from public, anon, authenticated;
revoke execute on function public.post_comments_guard()             from public, anon, authenticated;
revoke execute on function public.content_reports_guard()           from public, anon, authenticated;
revoke execute on function public.challenge_participants_guard()    from public, anon, authenticated;
revoke execute on function public.account_deletion_requests_guard() from public, anon, authenticated;

-- ===== supabase/migrations/0006_rls.sql =====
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

-- ===== supabase/migrations/0007_storage.sql =====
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

-- ===== supabase/migrations/0008_membership_rpc.sql =====
-- =============================================================================
-- 0008 — Fase 2: cadastro, aprovação, papéis, permissões, auditoria
-- =============================================================================
-- Todas as funções RPC:
--  * SECURITY DEFINER + search_path fixo;
--  * validam o chamador com auth.uid() e has_permission/has_role;
--  * nunca confiam em ids de autoria/status enviados pelo navegador;
--  * registram auditoria e notificam os envolvidos.
-- Erros: 42501 = sem permissão; P0001 = regra de negócio (mensagem em pt-BR).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Utilitários internos
-- -----------------------------------------------------------------------------
create or replace function public.require_permission(p_permission text)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.has_permission(p_permission) then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.require_role(p_min_role text)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.has_role(p_min_role) then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
end;
$$;

-- Bloqueia o perfil-alvo para alteração e o devolve. Rejeita o próprio usuário.
create or replace function public.lock_target_profile(p_user_id uuid, p_allow_self boolean default false)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
begin
  if p_user_id is null then
    raise exception 'Integrante não informado.' using errcode = 'P0001';
  end if;
  if not p_allow_self and p_user_id = auth.uid() then
    raise exception 'Você não pode realizar esta ação na sua própria conta.' using errcode = '42501';
  end if;
  select * into v from public.profiles where id = p_user_id for update;
  if not found then
    raise exception 'Integrante não encontrado.' using errcode = 'P0001';
  end if;
  return v;
end;
$$;

-- O ator precisa estar acima do alvo na hierarquia (o owner pode tudo).
create or replace function public.require_outranks(p_target_role text)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_actor_role text := public.user_role(auth.uid());
begin
  if v_actor_role = 'owner' and p_target_role <> 'owner' then
    return;
  end if;
  if public.role_rank(v_actor_role) <= public.role_rank(p_target_role) then
    raise exception 'Você não pode realizar esta ação em alguém com papel igual ou superior ao seu.'
      using errcode = '42501';
  end if;
end;
$$;

-- -----------------------------------------------------------------------------
-- Sempre deve existir pelo menos um owner aprovado
-- -----------------------------------------------------------------------------
create or replace function public.profiles_keep_owner()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.role = 'owner' and old.membership_status = 'approved'
     and (tg_op = 'DELETE' or new.role <> 'owner' or new.membership_status <> 'approved')
     and not exists (
       select 1 from public.profiles p
       where p.id <> old.id and p.role = 'owner' and p.membership_status = 'approved'
     ) then
    raise exception 'Deve existir pelo menos um responsável (owner). Transfira a responsabilidade antes.'
      using errcode = 'P0001';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create trigger profiles_keep_owner
  before update of role, membership_status or delete on public.profiles
  for each row execute function public.profiles_keep_owner();

-- -----------------------------------------------------------------------------
-- Configurações públicas (visitantes: cadastro, termos, privacidade, rodapé)
-- -----------------------------------------------------------------------------
create or replace function public.get_public_settings()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'community_name', s.community_name,
    'tagline', s.tagline,
    'city', s.city,
    'logo_path', s.logo_path,
    'hero_image_path', s.hero_image_path,
    'about_text', s.about_text,
    'social_links', s.social_links,
    'whatsapp', s.whatsapp,
    'participation_rules', s.participation_rules,
    'privacy_policy', s.privacy_policy,
    'terms_text', s.terms_text,
    'terms_version', s.terms_version,
    'allow_reapply', s.allow_reapply,
    'public_ranking_enabled', s.public_ranking_enabled,
    'public_members_enabled', s.public_members_enabled
  )
  from public.app_settings s
  where s.id = 1
$$;

-- -----------------------------------------------------------------------------
-- Ações do próprio usuário
-- -----------------------------------------------------------------------------

-- Aceite (ou novo aceite) da versão atual dos termos.
create or replace function public.accept_terms()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_version text;
begin
  if auth.uid() is null then
    raise exception 'Você precisa entrar para continuar.' using errcode = '42501';
  end if;
  select terms_version into v_version from public.app_settings where id = 1;
  update public.profiles
     set terms_accepted_at = now(), terms_version = v_version
   where id = auth.uid();
end;
$$;

-- Nova solicitação após rejeição (se permitido nas configurações).
create or replace function public.reapply_membership(p_message text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile public.profiles;
  v_allowed boolean;
begin
  if auth.uid() is null then
    raise exception 'Você precisa entrar para continuar.' using errcode = '42501';
  end if;
  select * into v_profile from public.profiles where id = auth.uid() for update;
  if v_profile.membership_status <> 'rejected' then
    raise exception 'Só é possível pedir novamente após uma solicitação recusada.' using errcode = 'P0001';
  end if;
  select allow_reapply into v_allowed from public.app_settings where id = 1;
  if not coalesce(v_allowed, false) then
    raise exception 'No momento a organização não aceita novas solicitações após recusa.' using errcode = 'P0001';
  end if;
  if char_length(coalesce(p_message, '')) > 1000 then
    raise exception 'A mensagem deve ter no máximo 1000 caracteres.' using errcode = 'P0001';
  end if;

  insert into public.membership_requests (user_id, status, message)
  values (auth.uid(), 'pending', nullif(btrim(p_message), ''));

  update public.profiles set membership_status = 'pending' where id = auth.uid();

  perform public.notify_permission_holders(
    'members.approve', 'new_member_request', 'Nova solicitação de cadastro',
    v_profile.full_name || ' pediu novamente para fazer parte da comunidade.', '/admin/solicitacoes');
end;
$$;

-- -----------------------------------------------------------------------------
-- Aprovação / rejeição (members.approve)
-- -----------------------------------------------------------------------------
create or replace function public.approve_member(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
begin
  perform public.require_permission('members.approve');
  v := public.lock_target_profile(p_user_id);
  if v.membership_status <> 'pending' then
    raise exception 'Esta solicitação não está mais pendente.' using errcode = 'P0001';
  end if;

  update public.profiles
     set membership_status = 'approved', approved_at = now(), suspended_reason = null
   where id = p_user_id;

  update public.membership_requests
     set status = 'approved', reviewed_by = auth.uid(), reviewed_at = now()
   where user_id = p_user_id and status = 'pending';

  perform public.log_admin_action('member.approve', 'profiles', p_user_id, jsonb_build_object(
    'before', jsonb_build_object('membership_status', v.membership_status),
    'after',  jsonb_build_object('membership_status', 'approved'),
    'member', v.full_name));

  perform public.notify_user(p_user_id, 'membership_approved', 'Cadastro aprovado!',
    'Boas-vindas à comunidade! Sua área exclusiva já está liberada.', '/app');
end;
$$;

create or replace function public.reject_member(p_user_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  perform public.require_permission('members.approve');
  if char_length(v_reason) < 3 or char_length(v_reason) > 500 then
    raise exception 'Informe o motivo da recusa (de 3 a 500 caracteres).' using errcode = 'P0001';
  end if;
  v := public.lock_target_profile(p_user_id);
  if v.membership_status <> 'pending' then
    raise exception 'Esta solicitação não está mais pendente.' using errcode = 'P0001';
  end if;

  update public.profiles set membership_status = 'rejected' where id = p_user_id;

  update public.membership_requests
     set status = 'rejected', reviewed_by = auth.uid(), reviewed_at = now(), rejection_reason = v_reason
   where user_id = p_user_id and status = 'pending';

  perform public.log_admin_action('member.reject', 'profiles', p_user_id, jsonb_build_object(
    'before', jsonb_build_object('membership_status', v.membership_status),
    'after',  jsonb_build_object('membership_status', 'rejected'),
    'reason', v_reason,
    'member', v.full_name));

  perform public.notify_user(p_user_id, 'membership_rejected', 'Solicitação não aprovada',
    'Motivo informado pela organização: ' || v_reason, '/status');
end;
$$;

-- -----------------------------------------------------------------------------
-- Suspensão / reativação (members.manage + hierarquia)
-- -----------------------------------------------------------------------------
create or replace function public.suspend_member(p_user_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  perform public.require_permission('members.manage');
  if char_length(v_reason) < 3 or char_length(v_reason) > 500 then
    raise exception 'Informe o motivo da suspensão (de 3 a 500 caracteres).' using errcode = 'P0001';
  end if;
  v := public.lock_target_profile(p_user_id);
  if v.membership_status <> 'approved' then
    raise exception 'Só é possível suspender integrantes aprovados.' using errcode = 'P0001';
  end if;
  if v.role = 'owner' then
    raise exception 'O responsável (owner) não pode ser suspenso.' using errcode = '42501';
  end if;
  perform public.require_outranks(v.role);

  update public.profiles
     set membership_status = 'suspended', suspended_reason = v_reason
   where id = p_user_id;

  perform public.log_admin_action('member.suspend', 'profiles', p_user_id, jsonb_build_object(
    'before', jsonb_build_object('membership_status', 'approved'),
    'after',  jsonb_build_object('membership_status', 'suspended'),
    'reason', v_reason,
    'member', v.full_name));

  perform public.notify_user(p_user_id, 'membership_suspended', 'Acesso suspenso',
    'Motivo: ' || v_reason, '/status');
end;
$$;

create or replace function public.reactivate_member(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
begin
  perform public.require_permission('members.manage');
  v := public.lock_target_profile(p_user_id);
  if v.membership_status <> 'suspended' then
    raise exception 'Este integrante não está suspenso.' using errcode = 'P0001';
  end if;
  perform public.require_outranks(v.role);

  update public.profiles
     set membership_status = 'approved', suspended_reason = null,
         approved_at = coalesce(approved_at, now())
   where id = p_user_id;

  perform public.log_admin_action('member.reactivate', 'profiles', p_user_id, jsonb_build_object(
    'before', jsonb_build_object('membership_status', 'suspended', 'suspended_reason', v.suspended_reason),
    'after',  jsonb_build_object('membership_status', 'approved'),
    'member', v.full_name));

  perform public.notify_user(p_user_id, 'membership_reactivated', 'Acesso reativado',
    'Seu acesso à área exclusiva foi reativado.', '/app');
end;
$$;

-- -----------------------------------------------------------------------------
-- Papéis
--  * admin+ promove member <-> organizer;
--  * só o owner cria ou remove admins;
--  * owner só muda por transfer_ownership.
-- -----------------------------------------------------------------------------
create or replace function public.set_member_role(p_user_id uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
  v_removed text[];
begin
  perform public.require_role('admin');
  if p_role not in ('member', 'organizer', 'admin') then
    raise exception 'Papel inválido. Para tornar alguém responsável (owner), use a transferência de responsabilidade.'
      using errcode = 'P0001';
  end if;
  v := public.lock_target_profile(p_user_id);
  if v.membership_status <> 'approved' then
    raise exception 'Só integrantes aprovados podem receber papéis.' using errcode = 'P0001';
  end if;
  if v.role = 'owner' then
    raise exception 'O papel do responsável (owner) só muda por transferência de responsabilidade.' using errcode = '42501';
  end if;
  if v.role = p_role then
    raise exception 'O integrante já possui este papel.' using errcode = 'P0001';
  end if;
  if (v.role = 'admin' or p_role = 'admin') and not public.has_role('owner') then
    raise exception 'Somente o responsável (owner) cria ou remove administradores.' using errcode = '42501';
  end if;

  -- Permissões individuais só fazem sentido para organizer.
  if p_role <> 'organizer' then
    with d as (delete from public.member_permissions where user_id = p_user_id returning permission)
    select coalesce(array_agg(permission order by permission), '{}') into v_removed from d;
  end if;

  update public.profiles set role = p_role where id = p_user_id;

  perform public.log_admin_action('member.set_role', 'profiles', p_user_id, jsonb_build_object(
    'before', jsonb_build_object('role', v.role),
    'after',  jsonb_build_object('role', p_role),
    'removed_permissions', to_jsonb(coalesce(v_removed, '{}'::text[])),
    'member', v.full_name));

  perform public.notify_user(p_user_id, 'role_changed', 'Seu papel foi alterado',
    'Novo papel: ' || case p_role when 'member' then 'Integrante' when 'organizer' then 'Organizador' else 'Administrador' end || '.',
    case when p_role = 'member' then '/app' else '/admin' end);
end;
$$;

-- -----------------------------------------------------------------------------
-- Permissões granulares de organizers (admin+)
-- -----------------------------------------------------------------------------
create or replace function public.grant_permission(p_user_id uuid, p_permission text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
  v_rows integer;
begin
  perform public.require_role('admin');
  if not (p_permission = any (public.permission_list())) then
    raise exception 'Permissão inválida.' using errcode = 'P0001';
  end if;
  v := public.lock_target_profile(p_user_id);
  if v.role <> 'organizer' or v.membership_status <> 'approved' then
    raise exception 'Permissões individuais são concedidas apenas a organizadores aprovados.' using errcode = 'P0001';
  end if;

  insert into public.member_permissions (user_id, permission, granted_by, granted_at)
  values (p_user_id, p_permission, auth.uid(), now())
  on conflict (user_id, permission) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    raise exception 'O organizador já possui esta permissão.' using errcode = 'P0001';
  end if;

  perform public.log_admin_action('permission.grant', 'profiles', p_user_id, jsonb_build_object(
    'after', jsonb_build_object('permission', p_permission), 'member', v.full_name));
  perform public.notify_user(p_user_id, 'permission_changed', 'Nova permissão concedida',
    'Você recebeu a permissão: ' || p_permission || '.', '/admin');
end;
$$;

create or replace function public.revoke_permission(p_user_id uuid, p_permission text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
  v_rows integer;
begin
  perform public.require_role('admin');
  v := public.lock_target_profile(p_user_id);

  delete from public.member_permissions where user_id = p_user_id and permission = p_permission;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    raise exception 'O organizador não possui esta permissão.' using errcode = 'P0001';
  end if;

  perform public.log_admin_action('permission.revoke', 'profiles', p_user_id, jsonb_build_object(
    'before', jsonb_build_object('permission', p_permission), 'member', v.full_name));
  perform public.notify_user(p_user_id, 'permission_changed', 'Permissão removida',
    'A permissão ' || p_permission || ' foi removida.', '/app');
end;
$$;

-- -----------------------------------------------------------------------------
-- Transferência de responsabilidade (owner -> admin aprovado)
-- -----------------------------------------------------------------------------
create or replace function public.transfer_ownership(p_new_owner uuid, p_confirmation text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.profiles;
  v_actor uuid := auth.uid();
begin
  perform public.require_role('owner');
  v := public.lock_target_profile(p_new_owner);
  if v.role <> 'admin' or v.membership_status <> 'approved' then
    raise exception 'A responsabilidade só pode ser transferida para um administrador aprovado.' using errcode = 'P0001';
  end if;
  if lower(btrim(coalesce(p_confirmation, ''))) <> lower(btrim(v.full_name)) then
    raise exception 'O nome digitado não confere com o do novo responsável.' using errcode = 'P0001';
  end if;

  perform 1 from public.profiles where id = v_actor for update;
  -- Promove primeiro (a regra "sempre um owner" continua válida a cada passo).
  update public.profiles set role = 'owner' where id = p_new_owner;
  update public.profiles set role = 'admin' where id = v_actor;

  perform public.log_admin_action('ownership.transfer', 'profiles', p_new_owner, jsonb_build_object(
    'before', jsonb_build_object('owner', v_actor),
    'after',  jsonb_build_object('owner', p_new_owner),
    'member', v.full_name));

  perform public.notify_user(p_new_owner, 'role_changed', 'Você agora é o responsável (owner)',
    'A responsabilidade pela comunidade foi transferida para você.', '/admin');
  perform public.notify_user(v_actor, 'role_changed', 'Responsabilidade transferida',
    'Você transferiu a responsabilidade para ' || v.full_name || ' e agora é administrador.', '/admin');
end;
$$;

-- -----------------------------------------------------------------------------
-- Listagens administrativas (paginação/ordenação/busca no servidor)
-- -----------------------------------------------------------------------------
create or replace function public.admin_list_membership_requests(
  p_status text default 'pending',
  p_search text default null,
  p_limit  integer default 20,
  p_offset integer default 0
)
returns table (
  request_id uuid, user_id uuid, full_name text, email text, phone text, city text, bio text,
  avatar_path text, message text, status text, rejection_reason text, reviewed_by_name text,
  reviewed_at timestamptz, created_at timestamptz, membership_status text, total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_permission('members.approve');
  if p_status is not null and p_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Filtro de situação inválido.' using errcode = 'P0001';
  end if;
  return query
  select r.id, p.id, p.full_name, p.email, p.phone, p.city, p.bio, p.avatar_path, r.message,
         r.status, r.rejection_reason, rv.full_name, r.reviewed_at, r.created_at, p.membership_status,
         count(*) over ()
  from public.membership_requests r
  join public.profiles p on p.id = r.user_id
  left join public.profiles rv on rv.id = r.reviewed_by
  where (p_status is null or r.status = p_status)
    and (p_search is null or btrim(p_search) = ''
         or p.full_name ilike '%' || btrim(p_search) || '%'
         or p.email ilike '%' || btrim(p_search) || '%'
         or p.city ilike '%' || btrim(p_search) || '%')
  order by case when p_status = 'pending' then r.created_at end asc,
           r.created_at desc
  limit least(greatest(coalesce(p_limit, 20), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

create or replace function public.admin_list_members(
  p_search text default null,
  p_status text default null,
  p_role   text default null,
  p_sort   text default 'full_name',
  p_desc   boolean default false,
  p_limit  integer default 20,
  p_offset integer default 0
)
returns table (
  id uuid, full_name text, email text, phone text, city text, avatar_path text, role text,
  membership_status text, approved_at timestamptz, suspended_reason text, created_at timestamptz,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_sort text;
begin
  if not (public.has_permission('members.manage') or public.has_permission('members.approve')) then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  -- Lista fechada de colunas de ordenação (nada vindo do navegador entra cru no SQL).
  v_sort := case p_sort
    when 'created_at'  then 'p.created_at'
    when 'approved_at' then 'p.approved_at'
    when 'city'        then 'lower(p.city)'
    when 'role'        then 'public.role_rank(p.role)'
    else 'lower(p.full_name)'
  end;
  return query execute format($q$
    select p.id, p.full_name, p.email, p.phone, p.city, p.avatar_path, p.role, p.membership_status,
           p.approved_at, p.suspended_reason, p.created_at, count(*) over ()
    from public.profiles p
    where ($1 is null or btrim($1) = '' or p.full_name ilike '%%' || btrim($1) || '%%'
           or p.email ilike '%%' || btrim($1) || '%%' or p.city ilike '%%' || btrim($1) || '%%')
      and ($2 is null or p.membership_status = $2)
      and ($3 is null or p.role = $3)
    order by %s %s nulls last, p.id
    limit $4 offset $5
  $q$, v_sort, case when p_desc then 'desc' else 'asc' end)
  using p_search, p_status, p_role,
        least(greatest(coalesce(p_limit, 20), 1), 100), greatest(coalesce(p_offset, 0), 0);
end;
$$;

create or replace function public.admin_get_member(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  if not (public.has_permission('members.manage') or public.has_permission('members.approve')) then
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  select jsonb_build_object(
    'profile', to_jsonb(p),
    'permissions', coalesce((select jsonb_agg(mp.permission order by mp.permission)
                             from public.member_permissions mp where mp.user_id = p.id), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
                             'id', r.id, 'status', r.status, 'message', r.message,
                             'rejection_reason', r.rejection_reason, 'reviewed_at', r.reviewed_at,
                             'reviewed_by_name', rv.full_name, 'created_at', r.created_at)
                           order by r.created_at desc)
                          from public.membership_requests r
                          left join public.profiles rv on rv.id = r.reviewed_by
                          where r.user_id = p.id), '[]'::jsonb)
  ) into v
  from public.profiles p where p.id = p_user_id;
  if v is null then
    raise exception 'Integrante não encontrado.' using errcode = 'P0001';
  end if;
  return v;
end;
$$;

create or replace function public.admin_list_staff()
returns table (
  id uuid, full_name text, email text, avatar_path text, role text, membership_status text, permissions text[]
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_role('admin');
  return query
  select p.id, p.full_name, p.email, p.avatar_path, p.role, p.membership_status,
         coalesce(array(select mp.permission from public.member_permissions mp
                        where mp.user_id = p.id order by mp.permission), '{}'::text[])
  from public.profiles p
  where p.role in ('organizer', 'admin', 'owner')
  order by public.role_rank(p.role) desc, lower(p.full_name);
end;
$$;

-- -----------------------------------------------------------------------------
-- Auditoria: owner vê tudo; admin vê só as próprias ações. Somente leitura.
-- -----------------------------------------------------------------------------
create or replace function public.list_audit_logs(
  p_actor       uuid default null,
  p_action      text default null,
  p_entity_type text default null,
  p_from        date default null,
  p_to          date default null,
  p_limit       integer default 30,
  p_offset      integer default 0
)
returns table (
  id uuid, actor_id uuid, actor_name text, action text, entity_type text, entity_id uuid,
  entity_name text, details jsonb, created_at timestamptz, total_count bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_actor uuid := p_actor;
begin
  if public.has_role('owner') then
    null;
  elsif public.has_role('admin') then
    v_actor := auth.uid(); -- admins veem apenas as próprias ações
  else
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;

  return query
  select l.id, l.actor_id, a.full_name, l.action, l.entity_type, l.entity_id,
         case when l.entity_type = 'profiles' then t.full_name end,
         l.details, l.created_at, count(*) over ()
  from public.admin_audit_logs l
  left join public.profiles a on a.id = l.actor_id
  left join public.profiles t on l.entity_type = 'profiles' and t.id = l.entity_id
  where (v_actor is null or l.actor_id = v_actor)
    and (p_action is null or l.action = p_action)
    and (p_entity_type is null or l.entity_type = p_entity_type)
    and (p_from is null or l.created_at >= (p_from::timestamp at time zone public.app_timezone()))
    and (p_to is null or l.created_at < ((p_to + 1)::timestamp at time zone public.app_timezone()))
  order by l.created_at desc, l.id
  limit least(greatest(coalesce(p_limit, 30), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- Opções de filtro (ações e entidades que o usuário pode ver).
create or replace function public.audit_filter_options()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_only_me boolean;
begin
  if public.has_role('owner') then
    v_only_me := false;
  elsif public.has_role('admin') then
    v_only_me := true;
  else
    raise exception 'Você não tem permissão para esta ação.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'actions', coalesce((select jsonb_agg(distinct l.action) from public.admin_audit_logs l
                         where not v_only_me or l.actor_id = auth.uid()), '[]'::jsonb),
    'entity_types', coalesce((select jsonb_agg(distinct l.entity_type) from public.admin_audit_logs l
                              where not v_only_me or l.actor_id = auth.uid()), '[]'::jsonb),
    'actors', case when v_only_me then '[]'::jsonb else coalesce((
                select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.full_name) order by x.full_name)
                from (select distinct p.id, p.full_name from public.admin_audit_logs l
                      join public.profiles p on p.id = l.actor_id) x), '[]'::jsonb) end
  );
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilégios
-- -----------------------------------------------------------------------------
revoke execute on function public.require_permission(text)                 from public, anon, authenticated;
revoke execute on function public.require_role(text)                       from public, anon, authenticated;
revoke execute on function public.lock_target_profile(uuid, boolean)       from public, anon, authenticated;
revoke execute on function public.require_outranks(text)                   from public, anon, authenticated;
revoke execute on function public.profiles_keep_owner()                    from public, anon, authenticated;
revoke execute on function public.get_public_settings()                    from public, anon, authenticated;
revoke execute on function public.accept_terms()                           from public, anon, authenticated;
revoke execute on function public.reapply_membership(text)                 from public, anon, authenticated;
revoke execute on function public.approve_member(uuid)                     from public, anon, authenticated;
revoke execute on function public.reject_member(uuid, text)                from public, anon, authenticated;
revoke execute on function public.suspend_member(uuid, text)               from public, anon, authenticated;
revoke execute on function public.reactivate_member(uuid)                  from public, anon, authenticated;
revoke execute on function public.set_member_role(uuid, text)              from public, anon, authenticated;
revoke execute on function public.grant_permission(uuid, text)             from public, anon, authenticated;
revoke execute on function public.revoke_permission(uuid, text)            from public, anon, authenticated;
revoke execute on function public.transfer_ownership(uuid, text)           from public, anon, authenticated;
revoke execute on function public.admin_list_membership_requests(text, text, integer, integer) from public, anon, authenticated;
revoke execute on function public.admin_list_members(text, text, text, text, boolean, integer, integer) from public, anon, authenticated;
revoke execute on function public.admin_get_member(uuid)                   from public, anon, authenticated;
revoke execute on function public.admin_list_staff()                       from public, anon, authenticated;
revoke execute on function public.list_audit_logs(uuid, text, text, date, date, integer, integer) from public, anon, authenticated;
revoke execute on function public.audit_filter_options()                   from public, anon, authenticated;

grant execute on function public.get_public_settings()                     to anon, authenticated;
grant execute on function public.accept_terms()                            to authenticated;
grant execute on function public.reapply_membership(text)                  to authenticated;
grant execute on function public.approve_member(uuid)                      to authenticated;
grant execute on function public.reject_member(uuid, text)                 to authenticated;
grant execute on function public.suspend_member(uuid, text)                to authenticated;
grant execute on function public.reactivate_member(uuid)                   to authenticated;
grant execute on function public.set_member_role(uuid, text)               to authenticated;
grant execute on function public.grant_permission(uuid, text)              to authenticated;
grant execute on function public.revoke_permission(uuid, text)             to authenticated;
grant execute on function public.transfer_ownership(uuid, text)            to authenticated;
grant execute on function public.admin_list_membership_requests(text, text, integer, integer) to authenticated;
grant execute on function public.admin_list_members(text, text, text, text, boolean, integer, integer) to authenticated;
grant execute on function public.admin_get_member(uuid)                    to authenticated;
grant execute on function public.admin_list_staff()                        to authenticated;
grant execute on function public.list_audit_logs(uuid, text, text, date, date, integer, integer) to authenticated;
grant execute on function public.audit_filter_options()                    to authenticated;

-- ===== supabase/migrations/0009_activities_ranking.sql =====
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

-- ===== supabase/migrations/0010_events_attendance.sql =====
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

-- ===== supabase/migrations/0011_challenges_achievements.sql =====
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

-- ===== supabase/seed.sql =====
-- =============================================================================
-- seed.sql — SOMENTE dados de configuração (seção 3)
-- Nada de integrantes, atividades, eventos ou números fictícios.
-- Pode ser executado mais de uma vez sem duplicar nada.
-- =============================================================================

-- Configurações gerais (a linha id = 1 já é criada pela migration 0002).
insert into public.app_settings (id) values (1) on conflict (id) do nothing;

update public.app_settings
set about_text = coalesce(about_text,
      'Somos uma comunidade de pessoas que compartilham o gosto pela corrida, a amizade, '
   || 'a saúde, a união e a superação. Aqui ninguém corre sozinho: cada passo tem um propósito.')
where id = 1;

-- Conquistas padrão (editáveis no painel administrativo).
insert into public.achievements (title, description, achievement_type, threshold, sort_order)
values
  ('Primeiros 5 km',        'Somou 5 km em atividades aprovadas.',         'total_km',            5,   10),
  ('Primeiros 10 km',       'Somou 10 km em atividades aprovadas.',        'total_km',            10,  20),
  ('Primeiros 50 km',       'Somou 50 km em atividades aprovadas.',        'total_km',            50,  30),
  ('Primeiros 100 km',      'Somou 100 km em atividades aprovadas.',       'total_km',            100, 40),
  ('5 atividades',          'Realizou 5 atividades aprovadas.',            'activity_count',      5,   50),
  ('10 encontros',          'Esteve presente em 10 encontros.',            'attendance_count',    10,  60),
  ('Desafio concluído',     'Concluiu um desafio coletivo.',               'challenge_completed', 1,   70)
on conflict (achievement_type, threshold) do nothing;

