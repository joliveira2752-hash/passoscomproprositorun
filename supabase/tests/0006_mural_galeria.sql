-- Testes — Fase 6: mural, moderação, denúncias, galeria
begin;
\ir support/helpers.sql
insert into auth.users (id, email, raw_user_meta_data) values
 (gen_random_uuid(), 'owner@t.local', '{"full_name":"Olivia Owner"}'),
 (gen_random_uuid(), 'mod@t.local',   '{"full_name":"Mara Moderadora"}'),
 (gen_random_uuid(), 'gal@t.local',   '{"full_name":"Gil Galeria"}'),
 (gen_random_uuid(), 'ana@t.local',   '{"full_name":"Ana Corredora"}'),
 (gen_random_uuid(), 'bob@t.local',   '{"full_name":"Bob Corredor"}'),
 (gen_random_uuid(), 'pend@t.local',  '{"full_name":"Paulo Pendente"}');
insert into tests.users select split_part(email, '@', 1), id from auth.users;
update public.profiles set membership_status = 'approved', approved_at = now() where id <> tests.uid('pend');
update public.profiles set role = 'owner' where id = tests.uid('owner');
update public.profiles set role = 'organizer' where id in (tests.uid('mod'), tests.uid('gal'));
insert into public.member_permissions (user_id, permission) values (tests.uid('mod'), 'posts.moderate'), (tests.uid('gal'), 'gallery.manage');

-- publicações
select tests.login('ana');
select tests.throws($$insert into public.posts (content, post_type) values ('Oi', 'announcement')$$, 'integrante não publica comunicado');
select tests.throws($$insert into public.posts (content, post_type) values ('Minha história', 'story')$$, 'publicação de integrante desligada por padrão');
select tests.logout();
select tests.login('owner');
select public.set_community_features(true, true);
select tests.logout();
select tests.login('ana');
select tests.throws($$select public.set_community_features(false, false)$$, 'integrante não altera configuração do mural', '42501');
insert into public.posts (content, post_type, visibility, status) values ('Minha história', 'story', 'public', 'hidden');
select tests.ok((select visibility = 'members' and status = 'published' and author_id = tests.uid('ana') from public.posts), 'post de integrante: visibilidade members, publicado, autor = eu');
select tests.throws($$insert into public.posts (content, post_type, visibility, image_path) values ('x', 'photo', 'members', 'posts/outra-pessoa/a.webp')$$, 'imagem fora da pasta do autor é recusada', 'P0001');
select tests.throws($$update public.posts set post_type = 'announcement'$$, 'autor não muda o tipo', '42501');
select tests.ok((public.get_feature_flags() ->> 'comments_enabled')::boolean, 'flags visíveis a aprovados');
select tests.login('mod');
insert into public.posts (content, title, post_type, visibility) values ('Treino sábado às 6h', 'Aviso', 'announcement', 'public');
select tests.throws($$insert into public.posts (content, post_type, visibility, image_path, photo_consent_confirmed) values ('foto','photo','public','posts/a.webp', false)$$, 'foto pública exige confirmação das pessoas');
select tests.login('bob');
select tests.ok((select count(*) from public.list_posts()) = 2, 'bob vê as 2 publicações');
select tests.throws($$select * from public.list_posts(null, 'moderation')$$, 'feed de moderação só para moderador', '42501');
-- comentários e denúncias
insert into public.post_comments (post_id, content) select id, 'Boa!' from public.posts where post_type = 'story';
select tests.ok((select count(*) from public.list_comments((select id from public.posts where post_type = 'story'))) = 1, 'comentário publicado');
select public.report_content((select id from public.posts where post_type = 'story'), null, 'Conteúdo impróprio');
select tests.throws($$select public.report_content((select id from public.posts where post_type = 'story'), null, 'de novo')$$, 'mesma denúncia não se repete', 'P0001');
select tests.logout();
select tests.ok((select count(*) from public.notifications where user_id = tests.uid('mod') and title = 'Nova denúncia no mural') = 1, 'moderador é avisado da denúncia');
-- moderação
select tests.login('mod');
select tests.ok((select count(*) from public.list_reports('open')) = 1, 'moderador vê a denúncia aberta');
select tests.throws($$select public.moderate_post((select id from public.posts where post_type = 'story'), 'hidden', '')$$, 'ocultar exige motivo', 'P0001');
select public.moderate_post((select id from public.posts where post_type = 'story'), 'hidden', 'Fora das regras');
select tests.ok((select count(*) from public.list_reports('open')) = 0, 'decisão resolve a denúncia');
select tests.login('bob');
select tests.ok((select count(*) from public.list_posts()) = 1, 'post oculto some do feed');
select tests.login('ana');
select tests.ok((select count(*) from public.notifications where notification_type = 'post_moderated') = 1, 'autor é avisado com o motivo');
select tests.throws($$select public.moderate_post((select id from public.posts limit 1), 'hidden', 'x y z')$$, 'integrante não modera', '42501');
select tests.logout();
-- galeria
select tests.login('gal');
insert into public.gallery_albums (title, album_type) values ('Treino de sábado', 'meeting');
insert into public.gallery_photos (album_id, storage_path, published, visibility) select id, 'gallery/a/1.webp', true, 'members' from public.gallery_albums;
select tests.throws($$insert into public.gallery_photos (album_id, storage_path) select id, '../x.webp' from public.gallery_albums$$, 'caminho inválido recusado', 'P0001');
select tests.throws($$update public.gallery_photos set visibility = 'public'$$, 'pública exige cópia pública', 'P0001');
select tests.throws($$update public.gallery_photos set visibility = 'public', public_path = 'gallery/p1.webp'$$, 'pública exige consentimento', 'P0001');
update public.gallery_photos set visibility = 'public', public_path = 'gallery/p1.webp', consent_confirmed = true;
select tests.ok((select public_path = 'gallery/p1.webp' from public.gallery_photos), 'pública com cópia e consentimento');
update public.gallery_photos set visibility = 'members';
select tests.ok((select public_path is null from public.gallery_photos), 'deixar de ser pública limpa public_path');
select tests.login('bob');
select tests.ok((select count(*) from public.gallery_photos) = 1, 'integrante vê foto publicada');
select tests.throws($$insert into public.gallery_albums (title) values ('x y')$$, 'integrante não cria álbum');
select tests.login('gal');
update public.gallery_photos set published = false;
select tests.login('bob');
select tests.ok((select count(*) from public.gallery_photos) = 0, 'foto não publicada some para integrantes');
select tests.login('pend');
select tests.throws($$select * from public.list_posts()$$, 'pendente não vê o mural', '42501');
rollback;
