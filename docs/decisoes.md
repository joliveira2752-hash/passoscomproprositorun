# Decisões técnicas e ajustes à especificação

Pontos em que a especificação foi seguida com um ajuste necessário (regra 0.1: em caso de
contradição, vale a opção mais restritiva em segurança).

1. **`current_role()` → `current_app_role()`**. Em PostgreSQL, `CURRENT_ROLE` é palavra reservada
   (sinônimo de `current_user`); uma função com esse nome não pode ser chamada como
   `current_role()`. Comportamento idêntico ao especificado.

2. **E-mail e telefone em `profiles` protegidos por coluna**. A seção 18 exige que membros
   aprovados leiam outros perfis, mas que telefone/e-mail sejam privados. Como RLS filtra linhas
   (não colunas), o `SELECT` dessas colunas foi revogado de `authenticated`; o próprio usuário
   os lê por `get_my_profile()`, e o admin por funções administrativas (Fase 2). Consequência:
   serviços nunca usam `select('*')` em `profiles`.

3. **Visitante anônimo sem acesso a tabelas**. Todo conteúdo público (indicadores, eventos
   públicos, integrantes públicos, galeria pública) sai de funções `get_public_*`.

4. **Colunas de autoria sem chave estrangeira** (`activities.created_by`, `events.created_by`,
   `admin_audit_logs.actor_id`, ...). A especificação pede `created_by NOT NULL` e também a
   exclusão de conta (LGPD). Com FK, excluir a conta de um organizador falharia (ou apagaria o
   histórico). Sem FK, o registro histórico sobrevive.

5. **Linha única de `app_settings` criada na migration** (além do seed). O seed não roda
   automaticamente em produção; sem a linha, a aplicação ficaria sem configurações. O seed
   continua definindo os textos padrão e as conquistas.

6. **Auditoria genérica para CRUD direto** (eventos, desafios, conquistas, álbuns, fotos):
   um gatilho grava antes/depois (só campos alterados) quando a alteração vem do navegador.
   Ações feitas por funções RPC gravam eventos próprios, mais descritivos.

7. **Eventos não são apagados pelo navegador** — cancelar é mudar o status (com motivo).
   Desafios só podem ser apagados em rascunho. Conquistas são desativadas (`is_active`), não
   apagadas, porque podem já ter sido desbloqueadas.

8. **Galeria: original sempre em `private-media`**; ao publicar como pública, uma cópia vai para
   `public-media` (`gallery_photos.public_path`) e é removida ao despublicar. Foto pública
   publicada exige `consent_confirmed` (CHECK no banco).

9. **Avatares de perfis públicos**: o bucket `avatars` é privado; a política de leitura permite
   que visitantes gerem URL assinada apenas para avatares de quem ativou `show_public_profile`.

10. **Links de notificação só internos** (começando com `/`), para evitar links externos maliciosos.

11. **`supabase gen types` sem Docker**: o CLI precisa de Docker para gerar tipos de um banco
    local. Foi incluído `scripts/gen-types-from-db.mjs`, que gera o mesmo formato a partir do
    banco de teste. Com o projeto vinculado, `npm run gen:types` (CLI) continua sendo o padrão.

12. **Tailwind 3 / React 18 / React Router 6** — versões estáveis e maduras para todas as
    bibliotecas pedidas (Recharts, React Hook Form, TanStack Query).

13. **Ranking calculado, sem tabela**: `get_ranking` soma na consulta; "virar o mês" é só um filtro de data,
    então nada é zerado e o histórico permanece. `ranking_compute` é interna (sem EXECUTE para o navegador).
14. **Quem tem `activities.review` pode aprovar a própria atividade** (marcando "Aprovar já"); a ação fica
    na auditoria. Separar revisor e autor exigiria mais de uma pessoa com a permissão.
15. **Conquistas**: a avaliação automática (`evaluate_achievements`) entra na Fase 5; o painel já mostra o que existir.
16. **Atalhos do painel**: só "Registrar corrida" e "Ver ranking" nesta fase; agenda e desafios aparecem quando existirem.

17. **Evento em andamento ainda é "próximo"**: sem término informado, o evento permanece em "Próximos" até 3 h após o início.
18. **Imagem do evento**: não incluída nesta fase (a imagem de evento público depende da galeria/site público, Fases 6–7).
19. **Responsável do evento**: preenchido com quem cria; seleção de outro responsável fica para a Fase 7 (configurações).
20. **Visibilidade "público"**: já gravada no evento; a exibição no site público (sem login) entra na Fase 7 via função própria, sem dados pessoais.

21. **Quilômetros e atividades dos desafios/conquistas** usam os mesmos tipos do ranking (`app_settings.ranking_activity_types`).
22. **Conclusão do desafio**: individual = atingiu a meta; coletivo = meta total atingida e a pessoa contribuiu com algo.
    Desafio sem inscrição vale para todos os aprovados; o resultado é calculado ao encerrar.
23. **Conquistas**: nunca são removidas por correção posterior; revogada manualmente não é reconcedida. A publicação
    automática no mural ao desbloquear fica para a Fase 6 (depende do mural) e só para perfil público.
24. **Aviso de meta coletiva atingida** (`challenge_goal_reached`) não é enviado nesta fase; a conclusão notifica ao encerrar.
25. **Coordenadas** aceitam sinal e não tratam o ponto como separador de milhar (`parseSignedDecimal`) — corrige erro da Fase 4,
    que recusava latitudes negativas no formulário de evento.

26. **Mural e galeria (Fase 6):** publicações de integrantes e comentários vêm **desativados** e só um usuário com `settings.manage` liga (`set_community_features`). O banco força autor, visibilidade `members` e status; foto pública exige confirmação de consentimento e cópia em `public-media`. Moderar exige motivo e avisa o autor.

27. **Site público e dashboard (Fase 7):** dados públicos saem só de RPCs (`get_public_*`), sem telefone/e-mail. Ranking e lista de integrantes públicos vêm desligados e só mostram quem optou por perfil público. Fotos públicas exigem consentimento e cópia em `public-media`. Configurações via `update_settings` (lista fechada de campos, auditada).

28. **LGPD e PWA (Fase 8):** `export_my_data` entrega só os dados do próprio usuário; `request_account_deletion` cria um pedido (um por vez) tratado por quem tem `members.manage`. O service worker guarda apenas o casco do app e nunca chamadas ao Supabase.
