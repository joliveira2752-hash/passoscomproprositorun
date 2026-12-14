-- =============================================================================
-- Testes — Fase 3: atividades, revisão, correção, ranking e painel
-- Roda numa transação e desfaz tudo (ROLLBACK).
-- =============================================================================
begin;
\ir support/helpers.sql

-- ---- Contas --------------------------------------------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'owner@t.local', '{"full_name":"Olivia Owner"}'),
 (gen_random_uuid(), 'rev@t.local',   '{"full_name":"Renata Revisora"}'),
 (gen_random_uuid(), 'reg@t.local',   '{"full_name":"Rui Registrador"}'),
 (gen_random_uuid(), 'both@t.local',  '{"full_name":"Bia Dupla"}'),
 (gen_random_uuid(), 'ana@t.local',   '{"full_name":"Ana Corredora"}'),
 (gen_random_uuid(), 'bob@t.local',   '{"full_name":"Bob Corredor"}'),
 (gen_random_uuid(), 'cia@t.local',   '{"full_name":"Cia Corredora"}'),
 (gen_random_uuid(), 'hid@t.local',   '{"full_name":"Hugo Oculto"}'),
 (gen_random_uuid(), 'pend@t.local',  '{"full_name":"Paulo Pendente"}');
insert into tests.users select split_part(email, '@', 1), id from auth.users;
update public.profiles set membership_status = 'approved', approved_at = now() where id <> tests.uid('pend');
update public.profiles set role = 'owner' where id = tests.uid('owner');
update public.profiles set role = 'organizer' where id in (tests.uid('rev'), tests.uid('reg'), tests.uid('both'));
insert into public.member_permissions (user_id, permission) values
 (tests.uid('rev'),  'activities.review'),
 (tests.uid('reg'),  'activities.register_for_others'),
 (tests.uid('both'), 'activities.review'),
 (tests.uid('both'), 'activities.register_for_others');
update public.profiles set show_in_ranking = false where id = tests.uid('hid');

-- ---- Registro pelo próprio integrante ------------------------------------------
select tests.login('ana');
select tests.ok((public.create_activity('a0000000-0000-4000-8000-000000000001', public.app_today(), 10.00, 3000, 'run') ->> 'status') = 'pending',
  'atividade nasce pendente');
select tests.ok((select source = 'self' and created_by = member_id from public.activities where client_request_id = 'a0000000-0000-4000-8000-000000000001'),
  'origem e autoria definidas pelo servidor (self)');
select tests.ok((public.create_activity('a0000000-0000-4000-8000-000000000001', public.app_today(), 10.00, 3000, 'run') ->> 'repeated')::boolean,
  'mesmo client_request_id: devolve o existente (sem duplicar)');
select tests.ok((select count(*) from public.activities where member_id = tests.uid('ana')) = 1, 'duplo clique não cria segunda atividade');
select tests.ok(((public.create_activity('a0000000-0000-4000-8000-000000000002', public.app_today(), 10.10, 3030, 'run')) ->> 'duplicate')::boolean,
  'parecida (±2%) na mesma data pede confirmação explícita');
select tests.ok((select count(*) from public.activities where member_id = tests.uid('ana')) = 1, 'duplicidade não grava sem confirmar');
select tests.ok((public.create_activity('a0000000-0000-4000-8000-000000000002', public.app_today(), 10.10, 3030, 'run', null, null, null, null, true) ->> 'ok')::boolean,
  'confirmando a duplicidade, grava');
select tests.ok(not ((public.create_activity('a0000000-0000-4000-8000-000000000003', public.app_today(), 12.00, 3000, 'run')) ? 'duplicate'),
  'distância diferente não é duplicidade');

select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today() + 1, 5, 1500, 'run')$$, 'data futura recusada', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today() - 61, 5, 1500, 'run')$$, 'além do prazo retroativo (60 dias) recusado', 'P0001');
select tests.ok((public.create_activity(gen_random_uuid(), public.app_today() - 60, 5, 1500, 'walk') ->> 'ok')::boolean, 'exatamente no limite de 60 dias é aceito');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 0, 1500, 'run')$$, 'distância zero recusada', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 100.01, 1500, 'run')$$, 'distância acima de 100 km recusada', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5.123, 1500, 'run')$$, 'mais de 2 casas decimais recusado', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 0, 'run')$$, 'duração zero recusada', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'voo')$$, 'tipo inválido recusado', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'event')$$, 'tipo evento exige evento', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run', null, null, repeat('x', 501))$$, 'observações acima de 500 recusadas', 'P0001');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run', null, null, null, 'activities/00000000-0000-4000-8000-000000000000/x.webp')$$,
  'foto fora da própria pasta recusada', 'P0001');
select tests.ok((public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run', null, null, null, 'activities/' || auth.uid() || '/foto.webp') ->> 'ok')::boolean,
  'foto na própria pasta é aceita');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run', tests.uid('bob'))$$,
  'sem activities.register_for_others não registra para terceiros', '42501');
select tests.ok((public.create_activity(gen_random_uuid(), public.app_today(), 3, 1000, 'run', null, null, null, null, false, true) ->> 'status') = 'pending',
  'pedir aprovação sem activities.review não aprova (continua pendente)');
select tests.throws($$select public.review_activity(gen_random_uuid(), true)$$, 'member não revisa', '42501');
select tests.throws($$select public.bulk_review_activities(array[gen_random_uuid()], true)$$, 'member não revisa em lote', '42501');
select tests.throws($$select public.correct_activity(gen_random_uuid(), 'teste', null, 5)$$, 'member não corrige', '42501');
select tests.throws($$select * from public.admin_list_activities()$$, 'member não lista a fila administrativa', '42501');
select tests.throws($$select * from public.search_members_for_activity('a')$$, 'member não busca integrantes para registrar', '42501');

-- Pendente não registra
select tests.login('pend');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run')$$, 'pendente não registra atividade', '42501');
select tests.throws($$select * from public.get_ranking()$$, 'pendente não lê o ranking', '42501');
select tests.throws($$select public.get_member_dashboard()$$, 'pendente não lê o painel', '42501');

-- ---- Antes de aprovar: nada entra no ranking nem no painel -----------------------
select tests.login('bob');
select tests.ok((select count(*) from public.get_ranking('km', 'monthly')) = 0, 'sem atividades aprovadas o ranking está vazio (pendentes não contam)');
select tests.login('ana');
select tests.ok((public.get_member_dashboard() ->> 'km_year')::numeric = 0, 'painel: pendentes não somam km');
select tests.ok(jsonb_array_length(public.get_member_dashboard() -> 'pending_activities') = 6, 'painel lista as atividades pendentes');

-- Edição/exclusão do integrante só enquanto pendente
select tests.affects($$update public.activities set distance_km = 10.50, duration_seconds = 3100
                        where client_request_id = 'a0000000-0000-4000-8000-000000000003'$$, 1, 'integrante edita a própria atividade pendente');
select tests.affects($$delete from public.activities where client_request_id = 'a0000000-0000-4000-8000-000000000003'$$, 1, 'integrante exclui a própria atividade pendente');

-- ---- Revisão ---------------------------------------------------------------------
select tests.login('rev');
select tests.ok((select count(*) from public.admin_list_activities('pending')) >= 4, 'revisor vê a fila de pendentes');
select tests.ok((select max(total_count) from public.admin_list_activities('pending', null, null, null, 'created_at', true, 1, 0)) >= 4,
  'paginação no servidor com total_count');
select tests.ok((select count(*) from public.admin_list_activities('pending', 'Ana')) >= 4, 'busca por nome do integrante');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run', tests.uid('bob'))$$,
  'revisor sem register_for_others não registra para terceiros', '42501');
select tests.throws($$select * from public.admin_list_activities('xyz')$$, 'filtro de situação inválido', 'P0001');

create temp table t_acts on commit drop as
  select id, distance_km from public.admin_list_activities('pending') order by distance_km;
grant select on t_acts to authenticated;

select tests.throws($$select public.review_activity((select id from t_acts limit 1), false)$$, 'rejeição exige motivo', 'P0001');
select tests.throws($$select public.review_activity((select id from t_acts limit 1), false, 'x')$$, 'motivo curto demais', 'P0001');
select public.review_activity((select id from t_acts where distance_km = 10.00), true);
select tests.throws($$select public.review_activity((select id from t_acts where distance_km = 10.00), true)$$, 'não revisa duas vezes', 'P0001');
select public.review_activity((select id from t_acts where distance_km = 5.00 limit 1), false, 'Distância não confere com o GPS');
select public.bulk_review_activities(array(select id from t_acts where distance_km = 10.10), true);
select tests.ok((select count(*) from public.activities where status = 'approved') = 2, 'duas atividades aprovadas (individual + lote)');
select tests.throws($$select public.bulk_review_activities(array[]::uuid[], true)$$, 'lote vazio recusado', 'P0001');
select tests.throws($$select public.bulk_review_activities(array(select id from t_acts where distance_km = 10.00), true)$$,
  'lote com atividade já analisada falha inteiro', 'P0001');
select tests.ok((select count(*) from public.activities where status = 'pending') = 2, 'lote que falhou não alterou nada (tudo ou nada)');

-- Notificações e auditoria
select tests.login('ana');
select tests.ok((select count(*) from public.notifications where notification_type = 'activity_approved') = 2, 'integrante notificado das aprovações');
select tests.ok((select count(*) from public.notifications where notification_type = 'activity_rejected' and message like '%GPS%') = 1, 'integrante notificado da rejeição com motivo');
select tests.ok((select rejection_reason from public.activities where status = 'rejected') = 'Distância não confere com o GPS', 'integrante vê o motivo da rejeição');
select tests.ok(jsonb_array_length(public.get_member_dashboard() -> 'rejected_recent') = 1, 'painel mostra rejeitada recente com motivo');
select tests.login('rev');

-- ---- Ranking: aprovadas contam; pendentes e rejeitadas não --------------------------
select tests.login('ana');
select tests.ok((select metric_value from public.get_ranking('km', 'all') where is_me) = 20.10, 'ranking geral = 20,10 km');
select tests.ok((select metric_value from public.get_ranking('activities', 'all') where is_me) = 2, 'categoria "atividades" conta 2');
select tests.ok((public.get_member_dashboard() ->> 'km_year')::numeric >= 0, 'painel responde');
select tests.ok((public.get_member_dashboard() ->> 'activities_total')::int = 2, 'painel: total de atividades = aprovadas');
select tests.ok(jsonb_array_length(public.get_member_dashboard() -> 'monthly_km') = 12, 'painel: série de 12 meses');
select tests.ok((public.get_member_dashboard() -> 'ranking' ->> 'position')::int = 1 or (public.get_member_dashboard() -> 'ranking' ->> 'position') is null, 'painel: posição no ranking mensal');
select tests.throws($$select * from public.get_ranking('xyz')$$, 'categoria inválida', 'P0001');
select tests.throws($$select * from public.get_ranking('km', 'weekly')$$, 'período inválido', 'P0001');
select tests.throws($$select * from public.get_ranking('km', 'monthly', 2026, 13)$$, 'mês inválido', 'P0001');

-- ---- Registro pelo organizador, empates e oculto no ranking -----------------------
select tests.login('reg');
select tests.ok((select count(*) from public.search_members_for_activity('Bob')) = 1, 'busca de integrante por nome');
select tests.ok((select count(*) from public.search_members_for_activity()) = 8, 'busca só devolve aprovados (sem o pendente)');
select tests.throws($$select public.create_activity(gen_random_uuid(), public.app_today(), 5, 1500, 'run', tests.uid('pend'))$$, 'não registra para integrante não aprovado', 'P0001');
select tests.ok((public.create_activity('b0000000-0000-4000-8000-000000000001', public.app_today(), 10.00, 3200, 'run', tests.uid('bob')) ->> 'status') = 'pending', 'organizer registra para Bob (pendente)');
select tests.ok((select source = 'organizer' and created_by = auth.uid() and member_id = tests.uid('bob') from public.activities where client_request_id = 'b0000000-0000-4000-8000-000000000001'),
  'origem organizer e autoria do organizador');
select tests.ok((select count(*) from public.admin_list_activities('pending')) = 1, 'quem só registra vê apenas o que registrou');
select tests.throws($$select public.review_activity((select id from public.admin_list_activities('pending') limit 1), true)$$, 'registrador sem activities.review não aprova', '42501');

select tests.login('bob');
select tests.ok((select count(*) from public.notifications where notification_type = 'activity_registered_for_you') = 1, 'Bob foi avisado do registro em seu nome');

select tests.login('both');
select tests.ok((public.create_activity(gen_random_uuid(), public.app_today(), 10.00, 3000, 'run', tests.uid('cia'), null, null, null, false, true) ->> 'status') = 'approved',
  'quem registra e revisa pode aprovar na mesma ação');
select tests.ok((select reviewed_by = auth.uid() from public.activities where member_id = tests.uid('cia')), 'revisor registrado na aprovação imediata');
select public.create_activity(gen_random_uuid(), public.app_today(), 8.00, 2400, 'run', tests.uid('hid'), null, null, null, false, true);
select public.review_activity((select id from public.admin_list_activities('pending') where member_name = 'Bob Corredor'), true);

-- Ana 20,10 | Bob 10,00 | Cia 10,00 | Hugo (oculto) 8,00
select tests.login('cia');
select tests.ok((select rank_position from public.get_ranking('km', 'all') where full_name = 'Ana Corredora') = 1, 'Ana em 1º');
select tests.ok((select rank_position from public.get_ranking('km', 'all') where full_name = 'Bob Corredor') = 2
            and (select rank_position from public.get_ranking('km', 'all') where full_name = 'Cia Corredora') = 2, 'empate compartilha a posição (2º e 2º)');
select tests.ok((select count(*) from public.get_ranking('km', 'all') where full_name = 'Hugo Oculto') = 0, 'quem optou por não aparecer fica oculto para os outros');
select tests.ok((select count(*) from public.get_ranking('km', 'all')) = 3, 'ranking tem 3 linhas visíveis');

select tests.login('hid');
select tests.ok((select rank_position = 4 and hidden_self from public.get_ranking('km', 'all') where is_me), 'oculto vê a própria posição (4º) com aviso');
select tests.ok((public.get_member_dashboard() -> 'ranking' ->> 'hidden')::boolean, 'painel: "Você está oculto no ranking"');
select tests.ok((select count(*) from public.get_ranking('km', 'all')) = 4, 'oculto vê o ranking com a própria linha');

-- ---- Correção com histórico --------------------------------------------------------
select tests.login('rev');
create temp table t_ok on commit drop as select id from public.admin_list_activities('approved', 'Ana', null, null, 'distance_km', false) limit 1;
grant select on t_ok to authenticated;
select tests.throws($$select public.correct_activity((select id from t_ok), 'x', null, 9)$$, 'correção exige motivo (3+ caracteres)', 'P0001');
select tests.throws($$select public.correct_activity((select id from t_ok), 'Erro de digitação', null, 101)$$, 'correção respeita o limite de distância', 'P0001');
select tests.throws($$select public.correct_activity((select id from t_ok), 'Sem mudança')$$, 'correção sem mudança é recusada', 'P0001');
select public.correct_activity((select id from t_ok), 'Erro de digitação do tempo', null, 9.50, 3000);
select tests.ok((select count(*) from public.activity_revisions) = 1, 'correção grava revisão');
select tests.ok((select (previous_values ->> 'distance_km')::numeric = 10.00 and (new_values ->> 'distance_km')::numeric = 9.50 from public.activity_revisions),
  'revisão guarda valores anterior e novo');
select tests.ok((select revisions = 1 from public.admin_list_activities('approved', 'Ana') where distance_km = 9.50), 'fila mostra que houve correção');
select tests.ok((select count(*) from public.get_activity_revisions((select id from t_ok))) = 1, 'histórico de correções consultável');
select tests.throws($$select public.correct_activity((select id from public.admin_list_activities('rejected') limit 1), 'Tentativa', null, 4)$$,
  'rejeitada não é corrigida por aqui', 'P0001');

select tests.login('ana');
select tests.ok((select count(*) from public.notifications where notification_type = 'activity_corrected') = 1, 'integrante avisado da correção');
select tests.ok((select metric_value from public.get_ranking('km', 'all') where is_me) = 19.60, 'ranking reflete a correção (9,50 + 10,10)');
select tests.ok((select count(*) from public.get_activity_revisions((select id from t_ok))) = 1, 'integrante vê o histórico da própria atividade');
select tests.affects($$update public.activities set distance_km = 1 where id = (select id from t_ok)$$, 0, 'integrante não altera atividade aprovada (nenhuma linha)');
select tests.affects($$delete from public.activities where id = (select id from t_ok)$$, 0, 'integrante não exclui atividade aprovada');
select tests.ok((select count(*) from public.activity_revisions) = 1, 'integrante lê só as revisões das próprias atividades');
select tests.throws($$insert into public.activity_revisions (activity_id, previous_values, new_values, reason) values ((select id from t_ok), '{}', '{}', 'fraude')$$,
  'ninguém grava revisão direto', '42501');

-- ---- Mês anterior preservado (ranking calculado, sem zerar) -------------------------
select tests.logout();
insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type, status)
select tests.uid('bob'), tests.uid('bob'), 'self', gen_random_uuid(),
       (date_trunc('month', public.app_today()) - interval '1 month')::date + 4, 7.00, 2400, 'run', 'approved';
select tests.login('bob');
select tests.ok((select metric_value from public.get_ranking('km', 'monthly', extract(year from (date_trunc('month', public.app_today()) - interval '1 month'))::int,
                                                              extract(month from (date_trunc('month', public.app_today()) - interval '1 month'))::int) where is_me) = 7.00,
  'mês anterior preservado: ranking de outro mês mostra 7,00 km');
select tests.ok((select count(*) from public.get_ranking('km', 'monthly', 2020, 1)) = 0, 'mês sem atividades: ranking vazio');

-- Tipos que contam para o ranking (configurável)
select tests.logout();
update public.app_settings set ranking_activity_types = array['run'];
insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type, status)
values (tests.uid('bob'), tests.uid('bob'), 'self', gen_random_uuid(), public.app_today() - 3, 30.00, 9000, 'walk', 'approved');
select tests.login('bob');
select tests.ok((select metric_value from public.get_ranking('km', 'all') where is_me) = 17.00, 'caminhada não conta quando fora de ranking_activity_types (10 + 7)');
select tests.logout();
update public.app_settings set ranking_activity_types = array['run', 'walk', 'group_training', 'event'];

-- ---- Fuso America/Cuiaba: virada do mês pelo horário local -------------------------
select tests.ok(public.app_today() = (now() at time zone 'America/Cuiaba')::date, 'app_today() usa o fuso America/Cuiaba');

-- ---- Privilégios de execução ----------------------------------------------------------
select tests.login_anon();
select tests.throws($$select public.create_activity(gen_random_uuid(), current_date, 5, 1500, 'run')$$, 'anon não registra atividade', '42501');
select tests.throws($$select * from public.get_ranking()$$, 'anon não lê o ranking', '42501');
select tests.login('ana');
select tests.throws($$select * from public.ranking_compute('km', 'all', null, null, auth.uid())$$, 'ranking_compute não é executável pelo navegador', '42501');
select tests.throws($$select public.apply_activity_review(gen_random_uuid(), true, null)$$, 'apply_activity_review não é executável pelo navegador', '42501');

select tests.logout();
rollback;
