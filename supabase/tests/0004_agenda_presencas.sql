-- =============================================================================
-- Testes — Fase 4: eventos, confirmação com vagas, presença efetiva, lembretes
-- =============================================================================
begin;
\ir support/helpers.sql

insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'owner@t.local', '{"full_name":"Olivia Owner"}'),
 (gen_random_uuid(), 'ev@t.local',    '{"full_name":"Eva Eventos"}'),
 (gen_random_uuid(), 'att@t.local',   '{"full_name":"Aldo Chamada"}'),
 (gen_random_uuid(), 'ana@t.local',   '{"full_name":"Ana Corredora"}'),
 (gen_random_uuid(), 'bob@t.local',   '{"full_name":"Bob Corredor"}'),
 (gen_random_uuid(), 'cia@t.local',   '{"full_name":"Cia Corredora"}'),
 (gen_random_uuid(), 'pend@t.local',  '{"full_name":"Paulo Pendente"}');
insert into tests.users select split_part(email, '@', 1), id from auth.users;
update public.profiles set membership_status = 'approved', approved_at = now() where id <> tests.uid('pend');
update public.profiles set role = 'owner' where id = tests.uid('owner');
update public.profiles set role = 'organizer' where id in (tests.uid('ev'), tests.uid('att'));
insert into public.member_permissions (user_id, permission) values
 (tests.uid('ev'), 'events.manage'), (tests.uid('att'), 'attendance.manage');

-- ---- Criação: só quem tem events.manage -------------------------------------------
select tests.login('ana');
select tests.throws($$insert into public.events (title, starts_at, location) values ('Treino', now() + interval '2 days', 'Praça')$$,
  'integrante comum não cria evento');
select tests.login('att');
select tests.throws($$insert into public.events (title, starts_at, location) values ('Treino', now() + interval '2 days', 'Praça')$$,
  'quem só marca presença não cria evento');
select tests.login('ev');
insert into public.events (title, starts_at, location, capacity, created_by)
  values ('Treino de sábado', now() + interval '2 days', 'Praça Central', 2, tests.uid('ana'));
insert into public.events (title, starts_at, location) values ('Longão passado', now() - interval '5 hours', 'Parque');
insert into public.events (title, starts_at, location) values ('Encontro sem limite', now() + interval '5 days', 'Café');
select tests.ok((select created_by = tests.uid('ev') from public.events where title = 'Treino de sábado'),
  'created_by definido pelo servidor (ignora o enviado)');
select tests.throws($$insert into public.events (title, starts_at, ends_at, location) values ('X evento', now() + interval '1 day', now(), 'L')$$,
  'término antes do início é recusado');
select tests.throws($$update public.events set status = 'canceled' where title = 'Encontro sem limite'$$,
  'cancelar sem motivo é recusado', 'P0001');

create temp table t_ev as select id, title from public.events;
grant select on t_ev to authenticated;

-- ---- Confirmação e limite de vagas ----------------------------------------------------
select tests.login('pend');
select tests.throws($$select public.confirm_attendance((select id from t_ev where title = 'Treino de sábado'))$$,
  'pendente não confirma presença', '42501');
select tests.login_anon();
select tests.throws($$select * from public.list_events()$$, 'anônimo não lista eventos', '42501');

select tests.login('ana');
select tests.ok((select count(*) from public.list_events('upcoming')) = 2, 'integrante vê os 2 próximos eventos');
select tests.ok((select count(*) from public.list_events('past')) = 1, 'e 1 passado');
select tests.ok((public.confirm_attendance((select id from t_ev where title = 'Treino de sábado')) ->> 'confirmed')::boolean, 'Ana confirma');
select tests.ok((public.confirm_attendance((select id from t_ev where title = 'Treino de sábado')) ->> 'repeated')::boolean, 'confirmar duas vezes é idempotente');
select tests.login('bob');
select tests.ok((public.confirm_attendance((select id from t_ev where title = 'Treino de sábado')) ->> 'confirmed')::boolean, 'Bob confirma (2ª vaga)');
select tests.login('cia');
select tests.throws($$select public.confirm_attendance((select id from t_ev where title = 'Treino de sábado'))$$,
  'evento lotado: "Vagas esgotadas"', 'P0001');
select tests.ok((select confirmed_count = 2 and my_confirmation = 'none' from public.list_events('upcoming') where title = 'Treino de sábado'),
  'contagem de confirmados correta e minha situação = none');
select tests.throws($$select public.confirm_attendance((select id from t_ev where title = 'Longão passado'))$$,
  'não confirma evento que já começou', 'P0001');
select tests.ok((select count(*) from public.get_event_attendees((select id from t_ev where title = 'Treino de sábado'))) = 2,
  'lista de confirmados visível ao integrante');
select tests.throws($$insert into public.event_attendance (event_id, member_id) values ((select id from t_ev where title = 'Treino de sábado'), tests.uid('cia'))$$,
  'integrante não escreve direto em event_attendance');

-- cancelar libera a vaga
select tests.login('bob');
select public.cancel_attendance((select id from t_ev where title = 'Treino de sábado'));
select tests.login('cia');
select tests.ok((public.confirm_attendance((select id from t_ev where title = 'Treino de sábado')) ->> 'confirmed')::boolean,
  'vaga liberada por cancelamento pode ser ocupada');
select tests.throws($$select public.cancel_attendance((select id from t_ev where title = 'Longão passado'))$$,
  'não cancela confirmação depois do início', 'P0001');

-- ---- Presença efetiva ------------------------------------------------------------------
select tests.login('ana');
select tests.throws($$select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('ana'), 'present')$$,
  'integrante não marca a própria presença', '42501');
select tests.login('ev');
select tests.throws($$select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('ana'), 'present')$$,
  'events.manage sozinho não marca presença', '42501');

-- confirmados no evento passado (inseridos pelo sistema para simular confirmação antes do início)
select tests.logout();
insert into public.event_attendance (event_id, member_id, confirmation_status)
  select id, tests.uid('ana'), 'confirmed' from t_ev where title = 'Longão passado'
  union all select id, tests.uid('bob'), 'confirmed' from t_ev where title = 'Longão passado';

select tests.login('att');
select tests.throws($$select public.mark_attendance((select id from t_ev where title = 'Treino de sábado'), tests.uid('ana'), 'present')$$,
  'presença só a partir do início do evento', 'P0001');
select tests.ok((select count(*) from public.get_event_roster((select id from t_ev where title = 'Longão passado'))) = 2,
  'lista de chamada traz os 2 confirmados');
select tests.ok((select count(*) from public.get_event_roster((select id from t_ev where title = 'Longão passado'), 'cia')) = 1,
  'busca por nome encontra quem não confirmou');
select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('ana'), 'present');
select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('cia'), 'present');
select tests.ok((select attendance_status = 'present' and confirmation_status = 'none' from public.event_attendance
                  where member_id = tests.uid('cia') and event_id = (select id from t_ev where title = 'Longão passado')),
  'organizador marca presente quem não confirmou (confirmação continua "none")');
select tests.logout();
select tests.ok((select count(*) from public.notifications where user_id = tests.uid('ana') and notification_type = 'attendance_marked') = 1,
  'integrante é notificado da presença');
select tests.login('att');
select tests.ok(public.mark_confirmed_present((select id from t_ev where title = 'Longão passado')) = 1,
  '"marcar todos os confirmados" marca só quem ainda faltava (Bob)');
select tests.ok(public.mark_confirmed_present((select id from t_ev where title = 'Longão passado')) = 0, 'repetir não marca de novo');
select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('bob'), 'absent');
select tests.throws($$select public.mark_attendance((select id from t_ev where title = 'Longão passado'), gen_random_uuid(), 'present')$$,
  'integrante inexistente é recusado');
select tests.throws($$select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('pend'), 'present')$$,
  'pendente não recebe presença', 'P0001');
select tests.throws($$select public.mark_attendance((select id from t_ev where title = 'Longão passado'), tests.uid('ana'), 'talvez')$$,
  'situação inválida é recusada', 'P0001');
select tests.logout();
select tests.ok((select count(*) from public.admin_audit_logs where action = 'attendance_marked') >= 3, 'presenças ficam na auditoria');

-- só 'present' conta no ranking
select tests.login('ana');
select tests.ok((select metric_value from public.get_ranking('attendance', 'all') where user_id = tests.uid('ana')) = 1, 'ranking de presenças: Ana = 1');
select tests.ok((select count(*) from public.get_ranking('attendance', 'all') where user_id = tests.uid('bob')) = 0, 'ausente não pontua');
select tests.ok((select attendances_total from jsonb_to_record(public.get_member_dashboard()) as x(attendances_total int)) = 1, 'painel conta presença efetiva');

-- ---- Cancelamento e alteração notificam os confirmados -----------------------------------
select tests.login('ev');
update public.events set location = 'Ginásio' where title = 'Treino de sábado';
select tests.logout();
select tests.ok((select count(*) from public.notifications where notification_type = 'event_updated') = 2, 'alteração de local notifica os 2 confirmados (Ana e Cia)');
select tests.login('ev');
update public.events set status = 'canceled', cancel_reason = 'Chuva forte' where title = 'Treino de sábado';
select tests.logout();
select tests.ok((select count(*) from public.notifications where notification_type = 'event_canceled') = 2, 'cancelamento notifica os confirmados');
select tests.login('ev');
select tests.throws($$update public.events set status = 'scheduled' where title = 'Treino de sábado'$$, 'evento cancelado não é reaberto', 'P0001');
select tests.login('ana');
select tests.throws($$select public.confirm_attendance((select id from t_ev where title = 'Treino de sábado'))$$, 'não confirma evento cancelado', 'P0001');

-- ---- Lembretes -------------------------------------------------------------------------------
select tests.logout();
update public.events set starts_at = now() + interval '20 hours' where title = 'Encontro sem limite';
insert into public.event_attendance (event_id, member_id, confirmation_status)
  select id, tests.uid('ana'), 'confirmed' from t_ev where title = 'Encontro sem limite';
select tests.ok(public.send_event_reminders() = 1, 'lembrete 24 h: 1 confirmado notificado');
select tests.ok(public.send_event_reminders() = 0, 'lembrete não é enviado duas vezes');
select tests.login('ana');
select tests.throws($$select public.send_event_reminders()$$, 'navegador não executa o lembrete', '42501');
select tests.throws($$select public.apply_attendance((select id from t_ev limit 1), tests.uid('ana'), 'present', false)$$, 'apply_attendance é interna', '42501');

rollback;
