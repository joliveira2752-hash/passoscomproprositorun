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
