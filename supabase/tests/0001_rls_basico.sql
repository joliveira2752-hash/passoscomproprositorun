-- =============================================================================
-- Testes de segurança — Fase 1 (RLS, privilégios de coluna, gatilhos, Storage)
--
-- Roda tudo dentro de uma transação e desfaz no final (ROLLBACK): pode ser
-- executado também num banco local do Supabase CLI sem deixar dados.
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f supabase/tests/0001_rls_basico.sql
-- Qualquer falha interrompe com "FALHOU: ...".
-- =============================================================================
begin;

-- -----------------------------------------------------------------------------
-- Infraestrutura de teste (descartada no rollback)
-- -----------------------------------------------------------------------------
create schema tests;
grant usage on schema tests to anon, authenticated;

create table tests.users (label text primary key, id uuid not null);
grant select on tests.users to anon, authenticated;

create function tests.uid(p_label text) returns uuid language sql stable as $$
  select id from tests.users where label = p_label
$$;

create function tests.login(p_label text) returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims',
    json_build_object('sub', tests.uid(p_label), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;

create function tests.login_anon() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
end $$;

create function tests.logout() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
end $$;

create function tests.ok(p_cond boolean, p_msg text) returns void language plpgsql as $$
begin
  if p_cond is distinct from true then
    raise exception 'FALHOU: %', p_msg;
  end if;
  raise notice 'ok - %', p_msg;
end $$;

-- Executa o SQL e exige erro (opcionalmente com SQLSTATE específico).
create function tests.throws(p_sql text, p_msg text, p_errcode text default null) returns void language plpgsql as $$
declare v_state text;
begin
  begin
    execute p_sql;
  exception when others then
    v_state := sqlstate;
    if p_errcode is not null and v_state <> p_errcode then
      raise exception 'FALHOU: % (esperado erro %, veio % — %)', p_msg, p_errcode, v_state, sqlerrm;
    end if;
    raise notice 'ok - % [%]', p_msg, v_state;
    return;
  end;
  raise exception 'FALHOU: % (o comando deveria ter sido bloqueado)', p_msg;
end $$;

-- Executa o SQL e exige um número exato de linhas afetadas.
create function tests.affects(p_sql text, p_expected integer, p_msg text) returns void language plpgsql as $$
declare v_rows integer;
begin
  execute p_sql;
  get diagnostics v_rows = row_count;
  if v_rows <> p_expected then
    raise exception 'FALHOU: % (esperado % linha(s), afetou %)', p_msg, p_expected, v_rows;
  end if;
  raise notice 'ok - %', p_msg;
end $$;

create function tests.count(p_sql text) returns bigint language plpgsql as $$
declare v bigint;
begin
  execute 'select count(*) from (' || p_sql || ') q' into v;
  return v;
end $$;

grant execute on all functions in schema tests to anon, authenticated;

-- -----------------------------------------------------------------------------
-- Contas de teste
-- -----------------------------------------------------------------------------
-- O owner e o admin são criados e aprovados primeiro (como no "primeiro owner"
-- definido manualmente no SQL Editor).
insert into auth.users (id, email, raw_user_meta_data) values
  (gen_random_uuid(), 'owner@teste.local', '{"full_name":"Olivia Owner","city":"Sorriso"}');
insert into tests.users select 'owner', id from auth.users where email = 'owner@teste.local';
update public.profiles set role = 'owner', membership_status = 'approved', approved_at = now()
  where id = tests.uid('owner');

insert into auth.users (id, email, raw_user_meta_data) values
  (gen_random_uuid(), 'admin@teste.local', '{"full_name":"Ana Admin","city":"Sorriso"}');
insert into tests.users select 'admin', id from auth.users where email = 'admin@teste.local';
update public.profiles set role = 'admin', membership_status = 'approved', approved_at = now()
  where id = tests.uid('admin');

-- Cadastro malicioso: tenta se declarar owner/aprovado pelos metadados.
insert into auth.users (id, email, raw_user_meta_data) values
  (gen_random_uuid(), 'pending@teste.local',
   '{"full_name":"Paulo Pendente","city":"Sorriso","phone":"(66) 99999-0001","role":"owner","membership_status":"approved","terms_accepted":true,"message":"Quero correr com vocês"}');
insert into tests.users select 'pending', id from auth.users where email = 'pending@teste.local';

insert into auth.users (id, email, raw_user_meta_data) values
  (gen_random_uuid(), 'member@teste.local', '{"full_name":"Marina Membro","city":"Sorriso","phone":"(66) 99999-0002","terms_accepted":true}'),
  (gen_random_uuid(), 'member2@teste.local', '{"full_name":"Mário Membro","city":"Sinop","phone":"(66) 99999-0003","terms_accepted":true}'),
  (gen_random_uuid(), 'organizer@teste.local', '{"full_name":"Otávio Organizador","city":"Sorriso","terms_accepted":true}'),
  (gen_random_uuid(), 'suspended@teste.local', '{"full_name":"Sofia Suspensa","city":"Sorriso","terms_accepted":true}');
insert into tests.users select 'member', id from auth.users where email = 'member@teste.local';
insert into tests.users select 'member2', id from auth.users where email = 'member2@teste.local';
insert into tests.users select 'organizer', id from auth.users where email = 'organizer@teste.local';
insert into tests.users select 'suspended', id from auth.users where email = 'suspended@teste.local';

-- ---- 1. Gatilho de cadastro ignora role/status do navegador ------------------
select tests.ok(
  (select role = 'member' and membership_status = 'pending' from public.profiles where id = tests.uid('pending')),
  'cadastro: role/status enviados pelo navegador são ignorados (member/pending)');
select tests.ok(
  (select count(*) = 1 from public.membership_requests where user_id = tests.uid('pending') and status = 'pending'
     and message = 'Quero correr com vocês'),
  'cadastro: cria uma solicitação pendente com a mensagem');
select tests.ok(
  (select terms_accepted_at is not null and terms_version = '1.0' from public.profiles where id = tests.uid('pending')),
  'cadastro: registra aceite e versão dos termos (versão vem do servidor)');
select tests.ok(
  (select count(*) >= 5 from public.notifications where user_id = tests.uid('owner') and notification_type = 'new_member_request'),
  'cadastro: quem tem members.approve é notificado (owner)');
select tests.ok(
  (select count(*) >= 5 from public.notifications where user_id = tests.uid('admin') and notification_type = 'new_member_request'),
  'cadastro: quem tem members.approve é notificado (admin)');
select tests.throws(
  $$insert into public.membership_requests (user_id) values (tests.uid('pending'))$$,
  'cadastro: no máximo uma solicitação pendente por usuário', '23505');

-- Situação dos demais (feito pelo "sistema", como as funções RPC farão)
update public.profiles set membership_status = 'approved', approved_at = now()
  where id in (tests.uid('member'), tests.uid('member2'), tests.uid('organizer'), tests.uid('suspended'));
update public.profiles set role = 'organizer' where id = tests.uid('organizer');
insert into public.member_permissions (user_id, permission, granted_by) values
  (tests.uid('organizer'), 'events.manage', tests.uid('owner')),
  (tests.uid('organizer'), 'attendance.manage', tests.uid('owner'));
update public.profiles set membership_status = 'suspended', suspended_reason = 'Teste' where id = tests.uid('suspended');
update public.profiles set role = 'admin' where id = tests.uid('suspended');  -- admin suspenso

select tests.throws(
  $$insert into public.member_permissions (user_id, permission) values (tests.uid('organizer'), 'members.super')$$,
  'permissões: lista fechada (CHECK)', '23514');

-- Dados de apoio criados pelo sistema
insert into public.events (id, title, starts_at, location, visibility, created_by)
  values ('00000000-0000-4000-8000-000000000e01', 'Treino de sábado', now() + interval '2 days', 'Praça da Juventude', 'members', tests.uid('owner'));

insert into public.activities (id, member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type, status)
values
  ('00000000-0000-4000-8000-0000000000a1', tests.uid('member'),  tests.uid('member'),  'self', gen_random_uuid(), public.app_today() - 1, 5.00, 1800, 'run', 'pending'),
  ('00000000-0000-4000-8000-0000000000a2', tests.uid('member2'), tests.uid('member2'), 'self', gen_random_uuid(), public.app_today() - 1, 8.00, 2880, 'run', 'pending'),
  ('00000000-0000-4000-8000-0000000000a3', tests.uid('member2'), tests.uid('member2'), 'self', gen_random_uuid(), public.app_today() - 2, 10.00, 3600, 'run', 'approved');

insert into public.notifications (user_id, title, message) values (tests.uid('member'), 'Bem-vinda', 'Teste');

select public.log_admin_action('teste.owner', 'profiles', tests.uid('owner'), '{}');

-- ---- 2. Coluna gerada de ritmo ------------------------------------------------
select tests.ok(
  (select round(pace_seconds_per_km) = 360 from public.activities where id = '00000000-0000-4000-8000-0000000000a1'),
  'atividades: ritmo calculado (1800 s / 5 km = 360 s/km = 6:00 /km)');
select tests.throws(
  $$insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type)
    values (tests.uid('member'), tests.uid('member'), 'self', gen_random_uuid(), public.app_today(), 120, 100, 'run')$$,
  'atividades: distância acima de 100 km é recusada (CHECK)', '23514');
select tests.throws(
  $$insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type)
    values (tests.uid('member'), tests.uid('member'), 'self', gen_random_uuid(), public.app_today() + 1, 5, 1500, 'run')$$,
  'atividades: data futura é recusada', '23514');
select tests.throws(
  $$insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type)
    values (tests.uid('member'), tests.uid('member'), 'self', gen_random_uuid(), public.app_today(), 5, 1500, 'event')$$,
  'atividades: tipo "evento" exige evento relacionado', '23514');

-- =============================================================================
-- PENDING
-- =============================================================================
select tests.login('pending');
select tests.ok(public.is_approved() = false, 'pending: is_approved() = false');
select tests.ok(tests.count('select 1 from public.profiles') = 1, 'pending: só enxerga o próprio perfil');
select tests.ok(tests.count('select 1 from public.events') = 0, 'pending: não lê eventos');
select tests.ok(tests.count('select 1 from public.activities') = 0, 'pending: não lê atividades');
select tests.ok(tests.count('select 1 from public.event_attendance') = 0, 'pending: não lê presenças');
select tests.ok(tests.count('select 1 from public.posts') = 0, 'pending: não lê o mural');
select tests.ok(tests.count('select 1 from public.challenges') = 0, 'pending: não lê desafios');
select tests.ok(tests.count('select 1 from public.achievements') = 0, 'pending: não lê conquistas');
select tests.ok(tests.count('select 1 from public.gallery_photos') = 0, 'pending: não lê a galeria');
select tests.ok(tests.count('select 1 from public.membership_requests') = 1, 'pending: vê só a própria solicitação');
select tests.ok((select membership_status from public.get_my_profile()) = 'pending', 'pending: get_my_profile() devolve o próprio perfil');
select tests.throws($$update public.profiles set membership_status = 'approved' where id = auth.uid()$$,
  'pending: não se autoaprova', '42501');
select tests.throws($$insert into public.content_reports (post_id, reason) values (gen_random_uuid(), 'teste')$$,
  'pending: não denuncia conteúdo (área exclusiva)');

-- =============================================================================
-- MEMBER
-- =============================================================================
select tests.login('member');
select tests.ok(public.is_approved(), 'member: is_approved() = true');
select tests.ok(public.current_app_role() = 'member', 'member: current_app_role() = member');
select tests.ok(public.has_role('organizer') = false, 'member: has_role(organizer) = false');
select tests.ok(public.get_my_permissions() = '{}', 'member: nenhuma permissão administrativa');

select tests.throws($$update public.profiles set role = 'admin' where id = auth.uid()$$,
  'member: não altera o próprio role', '42501');
select tests.throws($$update public.profiles set membership_status = 'suspended' where id = auth.uid()$$,
  'member: não altera o próprio status', '42501');
select tests.throws($$update public.profiles set email = 'x@y.z' where id = auth.uid()$$,
  'member: não altera o e-mail de cópia', '42501');
select tests.affects($$update public.profiles set city = 'Lucas do Rio Verde', show_in_ranking = false where id = auth.uid()$$, 1,
  'member: edita os próprios campos permitidos');
select tests.affects($$update public.profiles set city = 'Invadido' where id = tests.uid('member2')$$, 0,
  'member: não edita o perfil de outra pessoa');

select tests.throws($$select phone from public.profiles where id = tests.uid('member2')$$,
  'member: não lê telefone de outros', '42501');
select tests.throws($$select email from public.profiles$$,
  'member: não lê e-mail de outros', '42501');
select tests.ok((select phone from public.get_my_profile()) = '(66) 99999-0002',
  'member: lê o próprio telefone via get_my_profile()');
select tests.ok(tests.count('select 1 from public.profiles where id = tests.uid(''pending'')') = 0,
  'member: não vê perfis pendentes');
select tests.ok(tests.count('select 1 from public.profiles where id = tests.uid(''member2'')') = 1,
  'member: vê perfis aprovados (sem dados privados)');

select tests.throws(
  $$insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type)
    values (auth.uid(), auth.uid(), 'self', gen_random_uuid(), public.app_today(), 5, 1500, 'run')$$,
  'member: não insere atividade direto na tabela (só via create_activity)', '42501');
select tests.throws(
  $$insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type)
    values (tests.uid('member2'), auth.uid(), 'organizer', gen_random_uuid(), public.app_today(), 5, 1500, 'run')$$,
  'member: não registra atividade para terceiros', '42501');
select tests.throws($$update public.activities set status = 'approved' where id = '00000000-0000-4000-8000-0000000000a1'$$,
  'member: não aprova a própria atividade', '42501');
select tests.throws($$update public.activities set source = 'organizer' where id = '00000000-0000-4000-8000-0000000000a1'$$,
  'member: não altera a origem da atividade', '42501');
select tests.affects($$update public.activities set distance_km = 5.2 where id = '00000000-0000-4000-8000-0000000000a1'$$, 1,
  'member: edita a própria atividade pendente');
select tests.throws($$update public.activities set activity_date = public.app_today() + 3 where id = '00000000-0000-4000-8000-0000000000a1'$$,
  'member: não muda a data para o futuro', '23514');
select tests.throws($$update public.activities set activity_date = public.app_today() - 400 where id = '00000000-0000-4000-8000-0000000000a1'$$,
  'member: respeita o prazo de registro retroativo', '23514');
select tests.ok(tests.count('select 1 from public.activities where id = ''00000000-0000-4000-8000-0000000000a2''') = 0,
  'member: não vê atividade pendente de outra pessoa');
select tests.ok(tests.count('select 1 from public.activities where id = ''00000000-0000-4000-8000-0000000000a3''') = 1,
  'member: vê atividade aprovada de outra pessoa');
select tests.affects($$update public.activities set distance_km = 1 where id = '00000000-0000-4000-8000-0000000000a3'$$, 0,
  'member: não altera atividade de outra pessoa');
select tests.affects($$delete from public.activities where id = '00000000-0000-4000-8000-0000000000a2'$$, 0,
  'member: não exclui atividade de outra pessoa');

select tests.throws($$insert into public.member_permissions (user_id, permission) values (auth.uid(), 'activities.review')$$,
  'member: não concede permissão a si mesmo', '42501');
select tests.throws($$insert into public.events (title, starts_at, location) values ('Meu evento', now(), 'Rua')$$,
  'member: não cria evento sem events.manage', '42501');
select tests.throws($$insert into public.event_attendance (event_id, member_id, attendance_status) values ('00000000-0000-4000-8000-000000000e01', auth.uid(), 'present')$$,
  'member: não marca a própria presença efetiva', '42501');
select tests.ok(tests.count('select 1 from public.admin_audit_logs') = 0, 'member: não lê a auditoria');
select tests.throws($$insert into public.admin_audit_logs (action, entity_type) values ('fake', 'x')$$,
  'member: não insere na auditoria', '42501');
select tests.throws($$update public.app_settings set allow_reapply = false$$,
  'member: não altera configurações', '42501');
select tests.throws($$insert into public.notifications (user_id, title, message) values (auth.uid(), 'x', 'y')$$,
  'member: não cria notificações', '42501');
select tests.throws($$update public.notifications set message = 'alterada' where user_id = auth.uid()$$,
  'member: não altera o texto da notificação', '42501');
select tests.affects($$update public.notifications set read_at = now() where user_id = auth.uid()$$, 1,
  'member: marca a própria notificação como lida');
select tests.throws($$truncate public.activities$$, 'member: não executa TRUNCATE', '42501');
select tests.throws($$select * from public.outbound_messages$$, 'member: sem acesso à fila de mensagens', '42501');
select tests.throws($$select public.log_admin_action('x', 'y', null, '{}')$$,
  'member: não executa função interna de auditoria', '42501');
select tests.throws($$select public.notify_user(auth.uid(), 'general', 'x', 'y', null)$$,
  'member: não executa função interna de notificação', '42501');
select tests.throws($$insert into public.posts (content, post_type) values ('Olá', 'story')$$,
  'member: não publica no mural com publicações de membros desativadas', '42501');
select tests.throws($$insert into public.posts (content, post_type) values ('Aviso', 'announcement')$$,
  'member: não publica comunicado oficial', '42501');

-- =============================================================================
-- ORGANIZER (events.manage + attendance.manage; sem activities.review)
-- =============================================================================
select tests.login('organizer');
select tests.ok(public.has_role('organizer') and not public.has_role('admin'), 'organizer: papel resolvido corretamente');
select tests.ok(public.has_permission('events.manage'), 'organizer: tem events.manage concedida');
select tests.ok(not public.has_permission('activities.review'), 'organizer: sem activities.review');
select tests.ok(public.get_my_permissions() = array['attendance.manage', 'events.manage'], 'organizer: get_my_permissions() lista só as concedidas');
select tests.throws($$update public.activities set status = 'approved' where id = '00000000-0000-4000-8000-0000000000a2'$$,
  'organizer sem activities.review: não aprova atividade', '42501');
select tests.ok(tests.count('select 1 from public.activities where status = ''pending''') = 0,
  'organizer sem activities.review: não vê atividades pendentes de outros');
select tests.affects(
  $$insert into public.events (title, starts_at, location, created_by) values ('Longão de domingo', now() + interval '5 days', 'Parque', tests.uid('member'))$$, 1,
  'organizer: cria evento com events.manage');
select tests.ok(
  (select created_by = auth.uid() from public.events where title = 'Longão de domingo'),
  'organizer: autoria do evento é definida pelo servidor (ignora created_by enviado)');
select tests.throws($$insert into public.member_permissions (user_id, permission) values (auth.uid(), 'activities.review')$$,
  'organizer: não concede permissão a si mesmo', '42501');
select tests.throws($$update public.profiles set role = 'admin' where id = auth.uid()$$,
  'organizer: não se promove', '42501');
select tests.affects($$delete from public.events where title = 'Longão de domingo'$$, 0,
  'organizer: eventos não são apagados (cancelar = status)');

-- =============================================================================
-- ADMIN
-- =============================================================================
select tests.login('admin');
select tests.ok(public.has_role('admin') and not public.has_role('owner'), 'admin: papel resolvido corretamente');
select tests.ok(public.has_permission('activities.review') and public.has_permission('settings.manage'),
  'admin: tem todas as permissões granulares');
select tests.ok(not public.has_permission('permissao.inexistente'), 'admin: permissão fora da lista é negada');
select tests.ok(tests.count('select 1 from public.profiles where id = tests.uid(''pending'')') = 1,
  'admin (members.approve): vê perfis pendentes');
select tests.ok(tests.count('select 1 from public.membership_requests') >= 1,
  'admin (members.approve): vê a fila de solicitações');
select tests.throws($$update public.profiles set role = 'admin' where id = tests.uid('member')$$,
  'admin: não cria outro admin por UPDATE direto', '42501');
select tests.throws($$update public.profiles set role = 'owner' where id = auth.uid()$$,
  'admin: não altera o próprio role', '42501');
select tests.throws($$insert into public.member_permissions (user_id, permission) values (tests.uid('member'), 'events.manage')$$,
  'admin: concessão de permissão só por função (sem INSERT direto)', '42501');
select tests.affects($$update public.events set title = 'Treino de sábado (editado)' where id = '00000000-0000-4000-8000-000000000e01'$$, 1,
  'admin: edita evento');
select tests.ok(
  (select count(*) = 1 from public.admin_audit_logs where action = 'events.update' and actor_id = auth.uid()),
  'admin: edição de evento gera log de auditoria (antes/depois)');
select tests.ok(tests.count('select 1 from public.admin_audit_logs where actor_id is distinct from auth.uid()') = 0,
  'admin: vê apenas as próprias ações na auditoria');
select tests.throws($$update public.admin_audit_logs set action = 'apagado'$$,
  'admin: não altera auditoria', '42501');
select tests.throws($$delete from public.admin_audit_logs$$, 'admin: não apaga auditoria', '42501');
select tests.throws($$truncate public.admin_audit_logs$$, 'admin: não trunca auditoria', '42501');

-- =============================================================================
-- OWNER
-- =============================================================================
select tests.login('owner');
select tests.ok(public.has_role('owner'), 'owner: has_role(owner)');
select tests.ok(tests.count('select 1 from public.admin_audit_logs') >= 2, 'owner: vê a auditoria completa');
select tests.throws($$delete from public.admin_audit_logs$$, 'owner: também não apaga auditoria', '42501');

-- =============================================================================
-- ADMIN SUSPENSO perde todos os poderes
-- =============================================================================
select tests.login('suspended');
select tests.ok(not public.is_approved(), 'suspenso: não está aprovado');
select tests.ok(not public.has_permission('activities.review'), 'suspenso: admin suspenso perde permissões');
select tests.ok(tests.count('select 1 from public.events') = 0, 'suspenso: não lê a área exclusiva');

-- =============================================================================
-- Ninguém (nem o sistema) altera a auditoria
-- =============================================================================
select tests.logout();
select tests.throws($$update public.admin_audit_logs set action = 'x'$$, 'sistema: UPDATE na auditoria bloqueado por gatilho', '42501');
select tests.throws($$delete from public.admin_audit_logs$$, 'sistema: DELETE na auditoria bloqueado por gatilho', '42501');

-- =============================================================================
-- VISITANTE ANÔNIMO
-- =============================================================================
select tests.login_anon();
select tests.throws($$select id from public.profiles$$, 'anon: não lê perfis', '42501');
select tests.throws($$select id from public.events$$, 'anon: não lê eventos', '42501');
select tests.throws($$select id from public.activities$$, 'anon: não lê atividades', '42501');
select tests.throws($$select id from public.app_settings$$, 'anon: não lê configurações direto', '42501');
select tests.throws($$select id from public.posts$$, 'anon: não lê o mural direto', '42501');
select tests.throws($$select public.get_my_profile()$$, 'anon: não executa funções de usuário logado', '42501');
select tests.throws($$select public.has_permission('events.manage')$$, 'anon: não executa has_permission', '42501');

-- =============================================================================
-- STORAGE
-- =============================================================================
select tests.logout();
insert into storage.objects (bucket_id, name) values
  ('public-media',  'brand/logo.webp'),
  ('private-media', 'activities/' || tests.uid('member2') || '/corrida.webp'),
  ('private-media', 'gallery/rascunho.webp'),
  ('avatars',       tests.uid('member2') || '/avatar.webp');
update public.profiles set show_public_profile = true where id = tests.uid('member2');
insert into storage.objects (bucket_id, name) values ('avatars', tests.uid('member') || '/avatar.webp');

select tests.ok((select public from storage.buckets where id = 'public-media'), 'storage: public-media é público');
select tests.ok((select not public from storage.buckets where id = 'private-media'), 'storage: private-media é privado');
select tests.ok((select not public from storage.buckets where id = 'avatars'), 'storage: avatars é privado');

select tests.login_anon();
select tests.ok(tests.count($$select 1 from storage.objects where bucket_id = 'public-media'$$) = 1, 'anon: lê arquivos públicos');
select tests.ok(tests.count($$select 1 from storage.objects where bucket_id = 'private-media'$$) = 0,
  'anon: não enxerga arquivos privados (não consegue gerar URL assinada)');
select tests.ok(tests.count($$select 1 from storage.objects where bucket_id = 'avatars'$$) = 1,
  'anon: enxerga só o avatar de quem tem perfil público');
select tests.throws($$insert into storage.objects (bucket_id, name) values ('public-media', 'brand/hack.webp')$$,
  'anon: não envia arquivos', '42501');

select tests.login('member');
select tests.affects($$insert into storage.objects (bucket_id, name) values ('avatars', auth.uid() || '/novo.webp')$$, 1,
  'member: envia avatar na própria pasta');
select tests.throws($$insert into storage.objects (bucket_id, name) values ('avatars', tests.uid('member2') || '/troca.webp')$$,
  'member: não envia avatar na pasta de outra pessoa', '42501');
select tests.affects($$insert into storage.objects (bucket_id, name) values ('private-media', 'activities/' || auth.uid() || '/minha.webp')$$, 1,
  'member: envia foto de atividade na própria pasta');
select tests.ok(tests.count($$select 1 from storage.objects where name like 'activities/' || tests.uid('member2') || '/%'$$) = 0,
  'member: não vê foto de atividade de outra pessoa');
select tests.ok(tests.count($$select 1 from storage.objects where name = 'gallery/rascunho.webp'$$) = 0,
  'member: não vê foto de galeria não publicada');
select tests.throws($$insert into storage.objects (bucket_id, name) values ('public-media', 'gallery/x.webp')$$,
  'member: não envia para a galeria pública', '42501');
select tests.affects($$delete from storage.objects where name = 'brand/logo.webp'$$, 0,
  'member: não apaga a logo');

select tests.login('organizer');
select tests.affects($$insert into storage.objects (bucket_id, name) values ('public-media', 'events/capa.webp')$$, 1,
  'organizer (events.manage): envia imagem de evento');
select tests.throws($$insert into storage.objects (bucket_id, name) values ('public-media', 'brand/logo2.webp')$$,
  'organizer sem settings.manage: não troca a logo', '42501');

select tests.login('admin');
select tests.ok(tests.count($$select 1 from storage.objects where name like 'activities/' || tests.uid('member2') || '/%'$$) = 1,
  'admin (activities.review): vê foto de atividade para revisar');
select tests.affects($$insert into storage.objects (bucket_id, name) values ('public-media', 'brand/logo-nova.webp')$$, 1,
  'admin (settings.manage): troca a logo');

select tests.logout();
rollback;
