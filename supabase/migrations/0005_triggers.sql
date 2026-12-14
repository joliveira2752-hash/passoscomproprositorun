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
