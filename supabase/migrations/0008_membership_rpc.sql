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
