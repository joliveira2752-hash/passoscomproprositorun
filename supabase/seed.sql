-- =============================================================================
-- seed.sql — SOMENTE dados de configuração (seção 3)
-- Nada de integrantes, atividades, eventos ou números fictícios.
-- Pode ser executado mais de uma vez sem duplicar nada.
-- =============================================================================

-- Configurações gerais (a linha id = 1 já é criada pela migration 0002).
insert into public.app_settings (id) values (1) on conflict (id) do nothing;

update public.app_settings
set about_text = coalesce(about_text,
      'Somos uma comunidade de pessoas que compartilham o gosto pela corrida, a amizade, '
   || 'a saúde, a união e a superação. Aqui ninguém corre sozinho: cada passo tem um propósito.')
where id = 1;

-- Conquistas padrão (editáveis no painel administrativo).
insert into public.achievements (title, description, achievement_type, threshold, sort_order)
values
  ('Primeiros 5 km',        'Somou 5 km em atividades aprovadas.',         'total_km',            5,   10),
  ('Primeiros 10 km',       'Somou 10 km em atividades aprovadas.',        'total_km',            10,  20),
  ('Primeiros 50 km',       'Somou 50 km em atividades aprovadas.',        'total_km',            50,  30),
  ('Primeiros 100 km',      'Somou 100 km em atividades aprovadas.',       'total_km',            100, 40),
  ('5 atividades',          'Realizou 5 atividades aprovadas.',            'activity_count',      5,   50),
  ('10 encontros',          'Esteve presente em 10 encontros.',            'attendance_count',    10,  60),
  ('Desafio concluído',     'Concluiu um desafio coletivo.',               'challenge_completed', 1,   70)
on conflict (achievement_type, threshold) do nothing;
