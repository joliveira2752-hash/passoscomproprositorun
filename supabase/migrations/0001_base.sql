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
