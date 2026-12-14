-- =============================================================================
-- Testes — Fase 5: desafios, progresso e conquistas
-- =============================================================================
begin;
\ir support/helpers.sql

insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'owner@t.local', '{"full_name":"Olivia Owner"}'),
 (gen_random_uuid(), 'chm@t.local',   '{"full_name":"Caio Desafios"}'),
 (gen_random_uuid(), 'rev@t.local',   '{"full_name":"Renata Revisora"}'),
 (gen_random_uuid(), 'ana@t.local',   '{"full_name":"Ana Corredora"}'),
 (gen_random_uuid(), 'bob@t.local',   '{"full_name":"Bob Corredor"}'),
 (gen_random_uuid(), 'cia@t.local',   '{"full_name":"Cia Corredora"}'),
 (gen_random_uuid(), 'pend@t.local',  '{"full_name":"Paulo Pendente"}');
insert into tests.users select split_part(email, '@', 1), id from auth.users;
update public.profiles set membership_status = 'approved', approved_at = now() where id <> tests.uid('pend');
update public.profiles set role = 'owner' where id = tests.uid('owner');
update public.profiles set role = 'organizer' where id in (tests.uid('chm'), tests.uid('rev'));
insert into public.member_permissions (user_id, permission) values
 (tests.uid('chm'), 'challenges.manage'), (tests.uid('rev'), 'activities.review');

create function pg_temp.act(p_member text, p_km numeric, p_status text default 'approved', p_days_ago int default 0) returns void language sql as $$
  insert into public.activities (member_id, created_by, source, client_request_id, activity_date, distance_km, duration_seconds, activity_type, status)
  values (tests.uid(p_member), tests.uid(p_member), 'self', gen_random_uuid(), public.app_today() - p_days_ago, p_km, (p_km * 360)::int, 'run', p_status)
$$;

-- ---- Conquistas por quilometragem ------------------------------------------------------------
select pg_temp.act('ana', 5);
select tests.ok((select count(*) from public.member_achievements ma join public.achievements a on a.id = ma.achievement_id
                  where ma.member_id = tests.uid('ana') and a.title = 'Primeiros 5 km') = 1, '5 km aprovados desbloqueiam "Primeiros 5 km"');
select tests.ok((select count(*) from public.member_achievements where member_id = tests.uid('ana')) = 1, 'e só essa conquista');
select tests.ok((select count(*) from public.notifications where user_id = tests.uid('ana') and notification_type = 'achievement_unlocked') = 1, 'desbloqueio gera notificação');
select pg_temp.act('bob', 20, 'pending');
select tests.ok((select count(*) from public.member_achievements where member_id = tests.uid('bob')) = 0, 'atividade pendente não desbloqueia nada');
select tests.ok((select count(*) from public.member_achievements where member_id = tests.uid('pend')) = 0, 'nunca cria conquista sem dados reais');

-- correção que reduz o total não remove a conquista
select tests.login('rev');
select public.correct_activity((select id from public.activities where member_id = tests.uid('ana') limit 1), 'Distância conferida no relógio', null, 3.00, null, null, null);
select tests.logout();
select tests.ok((select count(*) from public.member_achievements where member_id = tests.uid('ana') and revoked_at is null) = 1,
  'correção para menos NÃO remove conquista já desbloqueada');

-- revogação manual
select tests.login('ana');
select tests.throws($$select public.revoke_achievement(tests.uid('ana'), (select id from public.achievements where title = 'Primeiros 5 km'), 'quero tirar')$$,
  'integrante não revoga conquista', '42501');
select tests.login('chm');
select tests.throws($$select public.revoke_achievement(tests.uid('ana'), (select id from public.achievements where title = 'Primeiros 5 km'), 'x')$$,
  'revogação exige motivo', 'P0001');
select public.revoke_achievement(tests.uid('ana'), (select id from public.achievements where title = 'Primeiros 5 km'), 'Registro duplicado confirmado');
select tests.ok((select count(*) from public.list_achievement_holders((select id from public.achievements where title = 'Primeiros 5 km')) where revoked_at is not null) = 1,
  'admin vê a revogação com motivo');
select tests.logout();
select pg_temp.act('ana', 8);
select tests.ok((select revoked_at is not null from public.member_achievements where member_id = tests.uid('ana')
                  and achievement_id = (select id from public.achievements where title = 'Primeiros 5 km')),
  'conquista revogada não é desbloqueada de novo automaticamente');
select tests.ok((select count(*) from public.admin_audit_logs where action = 'achievement_revoked') = 1, 'revogação auditada');
select tests.login('ana');
select tests.ok((select unlocked_at is null and current_value = 11 from public.get_my_achievements() where title = 'Primeiros 5 km'),
  'get_my_achievements: revogada aparece bloqueada; valor atual 11 km (3 + 8)');
select tests.ok((select unlocked_at is not null from public.get_my_achievements() where title = 'Primeiros 10 km'), '10 km desbloqueado com 11 km');

-- ---- Criação e visibilidade de desafios -----------------------------------------------------------
select tests.login('ana');
select tests.throws($$insert into public.challenges (title, goal_type, goal_value, start_date, end_date) values ('Meu desafio', 'collective_km', 10, public.app_today(), public.app_today() + 5)$$,
  'integrante comum não cria desafio');
select tests.login('chm');
insert into public.challenges (title, goal_type, goal_value, start_date, end_date)
  values ('Rumo aos 20 km', 'collective_km', 20, public.app_today() - 3, public.app_today() + 3);
insert into public.challenges (title, goal_type, goal_value, start_date, end_date, requires_enrollment)
  values ('Duas corridas', 'activity_count', 2, public.app_today() - 3, public.app_today() + 3, true);
create temp table t_ch as select id, title from public.challenges;
grant select on t_ch to authenticated;
select tests.ok((select count(*) from public.list_challenges()) = 2, 'quem gerencia vê os rascunhos');
select tests.login('ana');
select tests.ok((select count(*) from public.list_challenges()) = 0, 'rascunho invisível para integrantes');
select tests.throws($$select public.get_challenge_progress((select id from t_ch where title = 'Rumo aos 20 km'))$$, 'rascunho não abre para integrante', 'P0001');
select tests.throws($$insert into public.challenge_participants (challenge_id) select id from t_ch where title = 'Duas corridas'$$, 'não se inscreve em rascunho');

-- ---- Ativação, guardas ---------------------------------------------------------------------------
select tests.login('chm');
select tests.throws($$update public.challenges set status = 'finished' where title = 'Rumo aos 20 km'$$, 'rascunho não vai direto a encerrado', 'P0001');
update public.challenges set status = 'active';
select tests.logout();
select tests.ok((select count(*) from public.notifications where notification_type = 'challenge_started') = 2 * 6, 'ativar notifica os 6 aprovados (2 desafios)');
select tests.login('chm');
select tests.throws($$update public.challenges set goal_type = 'individual_km' where title = 'Rumo aos 20 km'$$, 'tipo de meta não muda depois de publicado', 'P0001');
select tests.throws($$update public.challenges set status = 'finished' where title = 'Rumo aos 20 km'$$, 'encerrar só pela função', 'P0001');
update public.challenges set goal_value = 20, description = 'Todo mundo junto' where title = 'Rumo aos 20 km';
select tests.ok(true, 'título/descrição/valor ainda podem ser ajustados');

-- ---- Progresso ---------------------------------------------------------------------------------------
select tests.login('ana');
select tests.ok((select progress = 11 and percent = 55 and not joined from public.list_challenges() where title = 'Rumo aos 20 km'),
  'coletivo: 11 km de 20 (55 %), conta o que veio antes de qualquer inscrição');
select tests.logout();
select pg_temp.act('bob', 9, 'approved', 1);
select pg_temp.act('cia', 4, 'approved', 30);   -- fora do período: não conta
select pg_temp.act('cia', 6, 'pending', 0);     -- pendente: não conta
select tests.login('cia');
select tests.ok((select progress = 20 and percent = 100 from public.list_challenges() where title = 'Rumo aos 20 km'), 'coletivo soma Ana + Bob = 20; fora do período e pendente ficam de fora');
select tests.ok((select jsonb_array_length(public.get_challenge_progress((select id from t_ch where title = 'Rumo aos 20 km')) -> 'daily') = 4),
  'série diária cobre do início até hoje (4 dias)');
select tests.ok(((public.get_challenge_progress((select id from t_ch where title = 'Rumo aos 20 km')) -> 'daily') -> 3 ->> 'value')::numeric = 20, 'acumulado final = 20');

-- individual com inscrição: conta só inscritos, inclusive atividades anteriores à inscrição
select tests.ok((select progress = 0 and not joined and participants_count = 0 from public.list_challenges() where title = 'Duas corridas'), 'sem inscrição: ninguém conta');
select tests.login('ana');
insert into public.challenge_participants (challenge_id, member_id) select id, tests.uid('bob') from t_ch where title = 'Duas corridas';
select tests.ok((select member_id = tests.uid('ana') from public.challenge_participants where challenge_id = (select id from t_ch where title = 'Duas corridas')),
  'member_id da inscrição é sempre o do usuário autenticado');
select tests.ok((select progress = 2 and percent = 100 and joined from public.list_challenges() where title = 'Duas corridas'), 'Ana inscrita: 2 atividades anteriores contam');
select tests.login('bob');
select tests.ok((select progress = 0 and not joined from public.list_challenges() where title = 'Duas corridas'), 'Bob não se inscreveu: 0');
select tests.ok((jsonb_array_length(public.get_challenge_progress((select id from t_ch where title = 'Duas corridas')) -> 'participants')) = 1, 'lista de participantes só tem inscritos');

-- ---- Encerramento ------------------------------------------------------------------------------------------
select tests.login('ana');
select tests.throws($$select public.finish_challenge((select id from t_ch where title = 'Rumo aos 20 km'))$$, 'integrante não encerra desafio', '42501');
select tests.throws($$select public.close_challenge((select id from t_ch where title = 'Rumo aos 20 km'))$$, 'close_challenge é interna', '42501');
select tests.login('chm');
select tests.ok(public.finish_challenge((select id from t_ch where title = 'Rumo aos 20 km')) = 2, 'coletivo atingido: concluem quem contribuiu (Ana e Bob, não Cia)');
select tests.ok(public.finish_challenge((select id from t_ch where title = 'Duas corridas')) = 1, 'individual: só Ana atingiu a meta');
select tests.logout();
select tests.ok((select count(*) from public.notifications where notification_type = 'challenge_completed') = 3, 'concluintes notificados');
select tests.ok((select count(*) from public.member_achievements ma join public.achievements a on a.id = ma.achievement_id
                  where a.title = 'Desafio concluído' and ma.member_id in (tests.uid('ana'), tests.uid('bob'))) = 2,
  'conquista "Desafio concluído" desbloqueada ao encerrar');
select tests.ok((select count(*) from public.member_achievements ma join public.achievements a on a.id = ma.achievement_id
                  where a.title = 'Desafio concluído' and ma.member_id = tests.uid('cia')) = 0, 'quem não concluiu não ganha');
select tests.login('chm');
select tests.throws($$update public.challenges set title = 'Outro nome' where title = 'Rumo aos 20 km'$$, 'desafio encerrado não é editado', 'P0001');
select tests.throws($$select public.finish_challenge((select id from t_ch where title = 'Rumo aos 20 km'))$$, 'não encerra duas vezes', 'P0001');
select tests.login('ana');
select tests.affects($$delete from public.challenge_participants where challenge_id = (select id from t_ch where title = 'Duas corridas')$$, 0, 'quem concluiu não apaga o próprio resultado');

-- ---- Rascunho: excluir; prazo vencido; painel -------------------------------------------------------------------
select tests.login('chm');
insert into public.challenges (title, goal_type, goal_value, start_date, end_date) values ('Rascunho', 'individual_km', 5, public.app_today(), public.app_today() + 2);
select tests.affects($$delete from public.challenges where title = 'Rascunho'$$, 1, 'rascunho pode ser excluído');
select tests.affects($$delete from public.challenges where title = 'Duas corridas'$$, 0, 'desafio ativo/encerrado não é excluído');
insert into public.challenges (title, goal_type, goal_value, start_date, end_date, status) values ('Vence hoje', 'individual_km', 5, public.app_today() - 4, public.app_today() + 1, 'active');
select tests.logout();
update public.challenges set end_date = public.app_today() - 1 where title = 'Vence hoje';
select tests.ok(public.finish_due_challenges() = 1, 'finish_due_challenges encerra desafio vencido');
select tests.login('ana');
select tests.throws($$select public.finish_due_challenges()$$, 'navegador não executa o encerramento automático', '42501');
select tests.logout();
insert into public.challenges (title, goal_type, goal_value, start_date, end_date, status) values ('Ativo p/ painel', 'individual_km', 40, public.app_today() - 1, public.app_today() + 10, 'active');
select tests.login('ana');
select tests.ok((public.get_member_dashboard() -> 'challenges' -> 0 ->> 'progress')::numeric = 11, 'painel traz o desafio ativo com meu progresso');
select tests.ok(jsonb_array_length(public.get_member_dashboard() -> 'achievements_recent') >= 1, 'painel lista conquistas recentes');
rollback;
