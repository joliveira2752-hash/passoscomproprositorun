-- =============================================================================
-- Testes — Fase 2: aprovação, papéis, permissões, transferência, auditoria
-- Roda numa transação e desfaz tudo (ROLLBACK).
-- =============================================================================
begin;
\ir support/helpers.sql

-- ---- Contas ------------------------------------------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'owner@t.local',  '{"full_name":"Olivia Owner"}'),
 (gen_random_uuid(), 'admin@t.local',  '{"full_name":"Ana Admin"}'),
 (gen_random_uuid(), 'admin2@t.local', '{"full_name":"Alberto Admin"}'),
 (gen_random_uuid(), 'org@t.local',    '{"full_name":"Otávio Organizador"}'),
 (gen_random_uuid(), 'mem@t.local',    '{"full_name":"Marina Membro"}');
insert into tests.users select split_part(email, '@', 1), id from auth.users;

update public.profiles set membership_status = 'approved', approved_at = now();
update public.membership_requests set status = 'approved', reviewed_at = now();
update public.profiles set role = 'owner'     where id = tests.uid('owner');
update public.profiles set role = 'admin'     where id in (tests.uid('admin'), tests.uid('admin2'));
update public.profiles set role = 'organizer' where id = tests.uid('org');
insert into public.member_permissions (user_id, permission) values (tests.uid('org'), 'members.approve');
update public.app_settings set whatsapp = '66999990000' where id = 1;

-- Os pendentes se cadastram depois: quem aprova já existe e é notificado.
insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'p1@t.local', '{"full_name":"Paulo Pendente","terms_accepted":true}'),
 (gen_random_uuid(), 'p2@t.local', '{"full_name":"Paula Pendente","terms_accepted":true}');
insert into tests.users select split_part(email, '@', 1), id from auth.users where email in ('p1@t.local', 'p2@t.local');

select tests.ok(
  (select count(*) from public.notifications
    where user_id = tests.uid('org') and notification_type = 'new_member_request') >= 1,
  'organizer com members.approve recebe aviso de novo cadastro');

-- ---- Integrante comum --------------------------------------------------------
select tests.login('mem');
select tests.throws($$select public.approve_member(tests.uid('p1'))$$, 'member não aprova cadastro', '42501');
select tests.throws($$select * from public.admin_list_membership_requests()$$, 'member não lista solicitações', '42501');
select tests.throws($$select * from public.admin_list_members()$$, 'member não lista integrantes (com e-mail)', '42501');
select tests.throws($$select * from public.list_audit_logs()$$, 'member não lê auditoria', '42501');
select tests.throws($$select public.set_member_role(tests.uid('mem'), 'admin')$$, 'member não se promove', '42501');
select tests.throws($$select public.grant_permission(tests.uid('mem'), 'settings.manage')$$, 'member não se concede permissão', '42501');
select tests.throws($$select * from public.admin_list_staff()$$, 'member não lista a equipe', '42501');
select tests.ok((select terms_version from public.get_my_profile()) is null, 'member começa sem aceite dos termos');
select public.accept_terms();
select tests.ok((select terms_version from public.get_my_profile()) = '1.0', 'accept_terms registra a versão atual dos termos');

-- ---- Pendente ----------------------------------------------------------------
select tests.login('p1');
select tests.throws($$select public.approve_member(tests.uid('p1'))$$, 'pendente não se aprova', '42501');
select tests.ok(public.get_public_settings() ->> 'terms_version' = '1.0', 'pendente lê as configurações públicas');
select tests.throws($$select public.reapply_membership('de novo')$$, 'só quem foi recusado pode pedir de novo', 'P0001');

-- ---- Organizer com members.approve --------------------------------------------
select tests.login('org');
select tests.ok((select count(*) from public.admin_list_membership_requests('pending')) = 2, 'lista as 2 solicitações pendentes');
select tests.ok((select max(total_count) from public.admin_list_membership_requests('pending', null, 1, 0)) = 2,
  'paginação no servidor: total_count correto com limit 1');
select tests.ok((select count(*) from public.admin_list_membership_requests('pending', null, 1, 0)) = 1, 'limit 1 devolve 1 linha');
select tests.ok((select count(*) from public.admin_list_membership_requests('pending', 'Paula')) = 1, 'busca no servidor por nome');
select tests.throws($$select * from public.admin_list_membership_requests('xyz')$$, 'filtro de situação inválido é recusado', 'P0001');
select tests.throws($$select public.reject_member(tests.uid('p1'), 'x')$$, 'rejeição exige motivo', 'P0001');
select public.reject_member(tests.uid('p1'), 'Cadastro incompleto');
select public.approve_member(tests.uid('p2'));
select tests.throws($$select public.approve_member(tests.uid('p2'))$$, 'não aprova duas vezes', 'P0001');
select tests.throws($$select public.approve_member(tests.uid('org'))$$, 'não aprova a própria conta', '42501');
select tests.throws($$select public.suspend_member(tests.uid('mem'), 'teste')$$, 'sem members.manage não suspende', '42501');
select tests.throws($$select * from public.list_audit_logs()$$, 'organizer não lê auditoria', '42501');
select tests.throws($$select public.set_member_role(tests.uid('mem'), 'organizer')$$, 'organizer não altera papéis', '42501');
select tests.ok(((public.admin_get_member(tests.uid('p1'))) -> 'profile' ->> 'membership_status') = 'rejected', 'detalhe do integrante mostra a situação');
select tests.ok(((public.admin_get_member(tests.uid('p1'))) -> 'requests' -> 0 ->> 'rejection_reason') = 'Cadastro incompleto', 'detalhe mostra o histórico de solicitações');

-- ---- Rejeitado: vê o motivo, não acessa nada ----------------------------------
select tests.login('p1');
select tests.ok((select membership_status from public.get_my_profile()) = 'rejected', 'rejeitado vê a própria situação');
select tests.ok((select rejection_reason from public.membership_requests where status = 'rejected') = 'Cadastro incompleto', 'rejeitado vê o motivo');
select tests.ok((select count(*) from public.notifications where notification_type = 'membership_rejected') = 1, 'rejeitado foi notificado');
select tests.ok(not public.is_approved(), 'rejeitado não acessa a área exclusiva');
select tests.ok((select count(*) from public.events) = 0, 'rejeitado não lê eventos');

select tests.logout();
update public.app_settings set allow_reapply = false where id = 1;
select tests.login('p1');
select tests.throws($$select public.reapply_membership('quero tentar')$$, 'novo pedido bloqueado quando a configuração não permite', 'P0001');
select tests.logout();
update public.app_settings set allow_reapply = true where id = 1;
select tests.login('p1');
select public.reapply_membership('Completei meus dados');
select tests.ok((select membership_status from public.get_my_profile()) = 'pending', 'pedido novo volta o status para pendente');
select tests.throws($$select public.reapply_membership('de novo')$$, 'não pode pedir novamente enquanto pendente', 'P0001');
select tests.ok((select count(*) from public.membership_requests) = 2, 'histórico guarda as duas solicitações');

-- ---- Aprovado: ganha acesso ---------------------------------------------------
select tests.login('p2');
select tests.ok(public.is_approved(), 'aprovado acessa a área exclusiva');
select tests.ok((select count(*) from public.notifications where notification_type = 'membership_approved') = 1, 'aprovado foi notificado');

-- ---- Admin: suspende, reativa, promove organizer ------------------------------
select tests.login('admin');
select tests.throws($$select public.suspend_member(tests.uid('mem'), 'x')$$, 'suspensão exige motivo', 'P0001');
select public.suspend_member(tests.uid('mem'), 'Conduta inadequada no grupo');
select tests.throws($$select public.suspend_member(tests.uid('mem'), 'Conduta inadequada')$$, 'não suspende quem já está suspenso', 'P0001');
select tests.throws($$select public.suspend_member(tests.uid('owner'), 'Teste motivo')$$, 'ninguém suspende o owner', '42501');
select tests.throws($$select public.suspend_member(tests.uid('admin2'), 'Teste motivo')$$, 'admin não suspende outro admin (mesmo nível)', '42501');
select tests.throws($$select public.suspend_member(tests.uid('admin'), 'Teste motivo')$$, 'não suspende a si mesmo', '42501');

select tests.login('mem');
select tests.ok(not public.is_approved(), 'suspenso perde o acesso');
select tests.ok((select suspended_reason from public.get_my_profile()) = 'Conduta inadequada no grupo', 'suspenso vê o motivo via get_my_profile()');
select tests.ok(not public.has_permission('events.manage'), 'suspenso sem permissões');

select tests.login('admin');
select public.reactivate_member(tests.uid('mem'));
select tests.throws($$select public.reactivate_member(tests.uid('mem'))$$, 'não reativa quem não está suspenso', 'P0001');
select tests.login('mem');
select tests.ok(public.is_approved(), 'reativado volta a ter acesso');
select tests.ok((select suspended_reason from public.get_my_profile()) is null, 'motivo da suspensão é limpo');

-- Papéis: admin promove member -> organizer e concede permissões
select tests.login('admin');
select public.set_member_role(tests.uid('mem'), 'organizer');
select tests.throws($$select public.set_member_role(tests.uid('mem'), 'organizer')$$, 'papel repetido é recusado', 'P0001');
select public.grant_permission(tests.uid('mem'), 'events.manage');
select tests.throws($$select public.grant_permission(tests.uid('mem'), 'events.manage')$$, 'permissão repetida é recusada', 'P0001');
select tests.throws($$select public.grant_permission(tests.uid('mem'), 'inexistente.x')$$, 'permissão fora da lista é recusada', 'P0001');
select tests.throws($$select public.grant_permission(tests.uid('admin2'), 'events.manage')$$, 'permissão individual só para organizer', 'P0001');
select tests.throws($$select public.set_member_role(tests.uid('p2'), 'owner')$$, 'ninguém vira owner por set_member_role', 'P0001');
select tests.throws($$select public.set_member_role(tests.uid('p2'), 'admin')$$, 'admin não cria outro admin', '42501');
select tests.throws($$select public.set_member_role(tests.uid('admin2'), 'member')$$, 'admin não remove outro admin', '42501');
select tests.throws($$select public.set_member_role(tests.uid('admin'), 'member')$$, 'admin não altera o próprio papel', '42501');
select tests.throws($$select public.set_member_role(tests.uid('owner'), 'admin')$$, 'admin não rebaixa o owner', '42501');
select tests.throws($$select public.grant_permission(tests.uid('admin'), 'settings.manage')$$, 'ninguém concede permissão a si mesmo', '42501');
select tests.throws($$select public.revoke_permission(tests.uid('mem'), 'settings.manage')$$, 'revogar permissão que não existe é recusado', 'P0001');
select tests.ok(array(select permission from public.member_permissions where user_id = tests.uid('mem')) = array['events.manage'], 'permissão concedida está no banco');

select tests.login('mem');
select tests.ok(public.has_permission('events.manage') and not public.has_permission('settings.manage'), 'organizer recém-promovido tem só o que foi concedido');
select tests.ok((select count(*) from public.notifications where notification_type in ('role_changed', 'permission_changed')) = 2, 'organizer foi notificado do papel e da permissão');

select tests.login('admin');
select public.revoke_permission(tests.uid('mem'), 'events.manage');
select tests.login('mem');
select tests.ok(not public.has_permission('events.manage'), 'permissão revogada deixa de valer');
select tests.login('admin');
select public.grant_permission(tests.uid('mem'), 'gallery.manage');
select public.set_member_role(tests.uid('mem'), 'member');
select tests.ok((select count(*) from public.member_permissions where user_id = tests.uid('mem')) = 0, 'ao voltar a member, as permissões individuais são removidas');
select tests.ok((select count(*) from public.admin_list_staff()) = 4, 'admin lista a equipe (owner, 2 admins, 1 organizer)');

-- Auditoria do admin: só as próprias ações
select tests.ok((select count(*) from public.list_audit_logs()) >= 5, 'admin vê as próprias ações na auditoria');
select tests.ok((select count(*) from public.list_audit_logs() where actor_id <> tests.uid('admin')) = 0, 'admin não vê ações de outros');
select tests.ok((select count(*) from public.list_audit_logs(tests.uid('org'))) = 0 or (select count(*) from public.list_audit_logs(tests.uid('org')) where actor_id <> tests.uid('admin')) = 0,
  'admin não consegue ver outro ator passando o filtro');
select tests.ok((select count(*) from public.list_audit_logs(null, 'member.suspend')) = 1, 'filtro por ação');
select tests.ok((select count(*) from public.list_audit_logs(null, null, 'profiles', current_date, current_date)) >= 5, 'filtro por entidade e período');
select tests.ok((select (details -> 'before' ->> 'membership_status') = 'approved' and (details -> 'after' ->> 'membership_status') = 'suspended'
                   from public.list_audit_logs(null, 'member.suspend')), 'auditoria guarda antes/depois');
select tests.ok(jsonb_typeof(public.audit_filter_options() -> 'actions') = 'array', 'opções de filtro disponíveis');

-- ---- Owner --------------------------------------------------------------------
select tests.login('owner');
select tests.ok((select count(*) from public.list_audit_logs()) >= 8, 'owner vê a auditoria completa');
select tests.ok((select count(distinct actor_id) from public.list_audit_logs()) >= 2, 'owner vê ações de vários atores');
select public.set_member_role(tests.uid('p2'), 'admin');
select tests.ok((select role from public.get_my_profile() where id = tests.uid('owner')) = 'owner', 'owner segue owner');
select public.set_member_role(tests.uid('p2'), 'organizer');
select tests.throws($$select public.transfer_ownership(tests.uid('p2'), 'Paula Pendente')$$, 'só transfere para admin', 'P0001');
select tests.throws($$select public.transfer_ownership(tests.uid('admin'), 'nome errado')$$, 'confirmação precisa do nome exato', 'P0001');
select tests.throws($$select public.transfer_ownership(tests.uid('owner'), 'Olivia Owner')$$, 'não transfere para si mesmo', '42501');
select public.transfer_ownership(tests.uid('admin'), 'ana admin');
select tests.ok((select role from public.get_my_profile()) = 'admin', 'owner anterior vira admin');

select tests.login('admin');
select tests.ok(public.has_role('owner'), 'novo owner tem papel owner');
select tests.login('owner');
select tests.throws($$select public.transfer_ownership(tests.uid('admin'), 'Ana Admin')$$, 'antigo owner (agora admin) não transfere', '42501');
select tests.login('admin');

-- Sempre deve existir um owner
select tests.logout();
select tests.throws($$update public.profiles set role = 'admin' where id = tests.uid('admin')$$, 'não é possível ficar sem owner (UPDATE)', 'P0001');
select tests.throws($$update public.profiles set membership_status = 'suspended' where id = tests.uid('admin')$$, 'não é possível suspender o último owner', 'P0001');
select tests.throws($$delete from public.profiles where id = tests.uid('admin')$$, 'não é possível apagar o último owner', 'P0001');
select tests.ok((select count(*) from public.admin_audit_logs where action = 'ownership.transfer') = 1, 'transferência registrada na auditoria');

-- ---- Privilégios de execução --------------------------------------------------
select tests.login_anon();
select tests.throws($$select public.approve_member(gen_random_uuid())$$, 'anon não executa approve_member', '42501');
select tests.throws($$select * from public.admin_list_members()$$, 'anon não executa listagens administrativas', '42501');
select tests.ok(public.get_public_settings() is not null, 'anon lê configurações públicas');
select tests.ok(not (public.get_public_settings() ? 'updated_by'), 'configurações públicas não expõem campos internos');
select tests.login('mem');
select tests.throws($$select public.lock_target_profile(tests.uid('mem'), true)$$, 'funções internas não são executáveis pelo navegador', '42501');

select tests.logout();
rollback;
