-- Testes — Fase 7: dados públicos, dashboard e configurações
begin;
\ir support/helpers.sql
insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'owner@t.local', '{"full_name":"Olivia Owner"}'),
 (gen_random_uuid(), 'org@t.local',   '{"full_name":"Otto Organizador"}'),
 (gen_random_uuid(), 'ana@t.local',   '{"full_name":"Ana Pública"}'),
 (gen_random_uuid(), 'bob@t.local',   '{"full_name":"Bob Privado"}');
insert into tests.users select split_part(email, '@', 1), id from auth.users;
update public.profiles set membership_status = 'approved', approved_at = now();
update public.profiles set role = 'owner' where id = tests.uid('owner');
update public.profiles set role = 'organizer' where id = tests.uid('org');
update public.profiles set show_public_profile = true where id = tests.uid('ana');

-- eventos
insert into public.events (title, starts_at, location, visibility, status, cancel_reason) values
 ('Treino público', now() + interval '2 days', 'Praça', 'public', 'scheduled', null),
 ('Treino interno', now() + interval '3 days', 'Clube', 'members', 'scheduled', null),
 ('Treino cancelado', now() + interval '4 days', 'Praça', 'public', 'canceled', 'Chuva');

select tests.login_anon();
select tests.ok((select count(*) from public.get_public_events('upcoming')) = 1, 'anônimo vê só o evento público agendado');
select tests.ok((public.get_public_overview()->'next_event'->>'title') = 'Treino público', 'próximo evento público');
select tests.ok((select count(*) from public.get_public_members()) = 0, 'integrantes públicos desligado por padrão');
select tests.ok((select count(*) from public.get_public_ranking()) = 0, 'ranking público desligado por padrão');
select tests.throws($$select public.get_admin_dashboard()$$, 'anônimo não vê o dashboard', '42501');
select tests.throws($$select public.update_settings('{"city":"X"}')$$, 'anônimo não altera configurações');
select tests.logout();

select tests.login('ana');
select tests.throws($$select public.get_admin_dashboard()$$, 'integrante não vê o dashboard', '42501');
select tests.throws($$select public.update_settings('{"city":"X"}')$$, 'integrante não altera configurações', '42501');
select tests.logout();

select tests.login('org');
select tests.ok((public.get_admin_dashboard()->>'approved_members')::int = 4, 'organizador vê o dashboard');
select tests.ok(jsonb_array_length(public.get_admin_dashboard()->'km_by_month') = 6, 'série de 6 meses');
select tests.throws($$select public.update_settings('{"city":"X"}')$$, 'organizador sem permissão não altera configurações', '42501');
select tests.logout();

select tests.login('owner');
select tests.throws($$select public.update_settings('{"role":"owner"}')$$, 'campo fora da lista é recusado', 'P0001');
select public.update_settings('{"public_members_enabled":true,"public_ranking_enabled":true,"city":"Sorriso, MT"}');
select tests.logout();

select tests.login_anon();
select tests.ok((select count(*) from public.get_public_members()) = 1, 'só quem optou por perfil público aparece');
select tests.ok((select full_name from public.get_public_members()) = 'Ana Pública', 'nome do perfil público');
select tests.ok((select count(*) from public.get_public_gallery()) = 0, 'sem fotos públicas, lista vazia');
select tests.ok((select count(*) from public.get_public_achievements()) >= 1, 'catálogo de conquistas público');
select tests.logout();
select tests.login('bob');
select tests.ok((public.export_my_data()->'profile'->>'full_name') = 'Bob Privado', 'exporta só os próprios dados');
select public.request_account_deletion('quero sair');
select tests.throws($$select public.request_account_deletion('de novo')$$, 'pedido duplicado recusado', 'P0001');
select tests.logout();
select tests.login_anon();
select tests.throws($$select public.export_my_data()$$, 'anônimo não exporta');
select tests.logout();
-- pedidos de exclusão
select tests.login('ana');
select tests.throws($$select * from public.list_deletion_requests()$$, 'integrante não lista pedidos', '42501');
select tests.logout();
select tests.login('owner');
select tests.ok((select count(*) from public.list_deletion_requests()) = 1, 'dono vê o pedido aberto');
select tests.throws(format($$select public.process_deletion_request(%L, 'reject', 'x')$$, (select id from public.account_deletion_requests limit 1)), 'recusa exige motivo', 'P0001');
select public.process_deletion_request((select id from public.account_deletion_requests limit 1), 'complete');
select tests.ok(not exists (select 1 from public.profiles where id = tests.uid('bob')), 'conta e dados apagados');
select tests.throws($$select public.process_deletion_request(gen_random_uuid(), 'complete')$$, 'pedido inexistente', 'P0001');
select tests.logout();
rollback;
