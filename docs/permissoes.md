# Papéis, permissões e telas

Toda regra vale **no banco** (RLS + funções). A interface só esconde/mostra elementos.

## Hierarquia
`member` < `organizer` < `admin` < `owner`. Papéis e permissões só valem com
`membership_status = 'approved'` — um admin suspenso perde todos os poderes.

| Papel | Permissões |
|---|---|
| member | nenhuma permissão administrativa |
| organizer | somente as concedidas individualmente (`member_permissions`) |
| admin | todas as permissões granulares; não gerencia admins; na auditoria vê só as próprias ações |
| owner | tudo, inclusive gerenciar admins, auditoria completa e transferência de responsabilidade |

## Matriz permissão × tela do painel

| Tela (`/admin/...`) | Acesso |
|---|---|
| Dashboard (`/admin`) | organizer ou superior |
| Solicitações | `members.approve` |
| Integrantes | `members.manage` |
| Administradores e permissões | admin ou superior (só o owner altera admins) |
| Eventos e presenças | `events.manage` ou `attendance.manage` |
| Atividades e aprovações | `activities.review` ou `activities.register_for_others` |
| Desafios | `challenges.manage` |
| Conquistas | `challenges.manage` |
| Ranking | organizer ou superior |
| Galeria | `gallery.manage` |
| Publicações e comunicados | `posts.moderate` |
| Auditoria | admin (próprias ações) / owner (tudo) |
| Configurações | `settings.manage` |

A mesma tabela está em código em `src/app/navigation.ts` (`adminNav[].access`) e será aplicada
pelas guardas de rota na Fase 2 (sem permissão → página 403).

## Funções auxiliares (banco)
| Função | Uso |
|---|---|
| `is_approved()` | usuário atual aprovado? |
| `current_app_role()` | papel do usuário atual (veja `docs/decisoes.md`) |
| `has_role(min_role)` | aprovado e papel ≥ `min_role` |
| `has_permission(perm)` | resolve papel + permissões individuais |
| `get_my_permissions()` | lista efetiva para a interface |
| `get_my_profile()` | o próprio perfil, inclusive e-mail e telefone |

## Proteções em vigor (Fase 1)
- `profiles`: o navegador só lê colunas não sensíveis (sem e-mail/telefone/motivo de suspensão) e
  só edita: nome, telefone, cidade, avatar, bio, perfil público, aparecer no ranking, consentimento
  de fotos. Gatilho reforça: `role`, `membership_status`, `approved_at`, `email`, termos não mudam
  por requisição do navegador.
- Visitante anônimo não lê nenhuma tabela (só funções públicas, nas próximas fases, e arquivos públicos).
- `TRUNCATE` revogado de `authenticated`.
- Auditoria: sem UPDATE/DELETE/TRUNCATE para nenhum papel (privilégios revogados **e** gatilho).
- Atividades: criação só por função RPC; o integrante edita/exclui só as próprias pendentes, e só
  colunas de conteúdo (nunca status, origem, autor).
- Notificações: o usuário só altera `read_at`.
- Autoria (`created_by`, `uploaded_by`, `author_id`, `reported_by`) sempre definida pelo servidor.

## Funções RPC da Fase 2

| Função | Quem pode | Regras principais |
|---|---|---|
| `approve_member(user)` | `members.approve` | só pendentes; não na própria conta; notifica e audita |
| `reject_member(user, motivo)` | `members.approve` | motivo 3–500 caracteres, visível ao usuário |
| `suspend_member(user, motivo)` | `members.manage` | só aprovados; nunca o owner; ator precisa estar acima do alvo na hierarquia |
| `reactivate_member(user)` | `members.manage` | só suspensos; hierarquia |
| `set_member_role(user, papel)` | admin+ | member/organizer/admin; só o **owner** cria ou remove admins; nunca altera o próprio papel nem o do owner; ao sair de organizer as permissões individuais são removidas |
| `grant_permission` / `revoke_permission` | admin+ | só a organizers aprovados; lista fechada; nunca a si mesmo |
| `transfer_ownership(user, nome)` | owner | destino = admin aprovado; confirmação digitando o nome; o owner anterior vira admin |
| `reapply_membership(msg)` | o próprio recusado | exige `allow_reapply`; no máximo uma pendente |
| `accept_terms()` | logado | grava a versão atual dos termos |
| `admin_list_membership_requests` / `admin_list_members` / `admin_get_member` | `members.approve` ou `members.manage` | busca, filtro, ordenação e paginação no servidor; é a única via para ler e-mail/telefone de outras pessoas |
| `admin_list_staff` | admin+ | equipe com permissões |
| `list_audit_logs` / `audit_filter_options` | admin+ | **owner** vê tudo; admin só as próprias ações (forçado no banco) |

Regra extra: **sempre existe pelo menos um owner aprovado** (gatilho em `profiles`: não é possível rebaixar,
suspender ou apagar o último).

## Funções RPC da Fase 3 (atividades e ranking)

| Função | Quem | Regra |
|---|---|---|
| `create_activity` | aprovado | origem/autor/status decididos no servidor; para outro integrante exige `activities.register_for_others`; `p_approve` só vale com `activities.review`; idempotente por `client_request_id`; duplicidade (±2 %) pede confirmação |
| `search_members_for_activity` | `register_for_others` | só integrantes aprovados, máx. 20 |
| `review_activity` / `bulk_review_activities` | `activities.review` | só pendentes; rejeição exige motivo (3–500); lote é tudo-ou-nada (máx. 100) |
| `correct_activity` | `activities.review` | só aprovadas; motivo obrigatório; valores anteriores em `activity_revisions` |
| `admin_list_activities` / `get_activity_revisions` | `review` ou `register_for_others` | quem só registra vê apenas o que lançou |
| `get_ranking` | aprovado | calculado na hora (nada é zerado); oculto só para os outros; empates dividem posição |
| `get_member_dashboard` | aprovado | dados do próprio usuário |
| `ranking_compute`, `apply_activity_review` | — | internas, sem EXECUTE para o navegador |

## Funções RPC da Fase 4 (agenda e presenças)

| Função | Quem | Regra |
|---|---|---|
| CRUD de `events` (direto, RLS) | `events.manage` | `created_by` forçado pelo servidor; cancelar = `status='canceled'` + motivo (≥3); evento cancelado não é alterado nem reaberto |
| `list_events(escopo)` | aprovado (`all`: events/attendance.manage) | traz contagem de confirmados e a minha confirmação/presença |
| `get_event_attendees` | aprovado | só nome e foto dos confirmados |
| `confirm_attendance` / `cancel_attendance` | aprovado | trava o evento (`FOR UPDATE`) e respeita o limite de vagas ("Vagas esgotadas"); só antes do início |
| `mark_attendance` / `mark_confirmed_present` / `get_event_roster` | `attendance.manage` | só a partir do início, evento não cancelado, integrante aprovado; pode marcar quem não confirmou; auditado |
| `send_event_reminders`, `apply_attendance` | — | internas (sem EXECUTE para o navegador) |

Notificações automáticas: evento cancelado, evento alterado (data/horário/local), presença registrada e lembrete 24 h antes.

## Funções RPC da Fase 5 (desafios e conquistas)

| Função | Quem | Regra |
|---|---|---|
| CRUD de `challenges` (direto, RLS) | `challenges.manage` | rascunho invisível aos integrantes; ativo/encerrado não é excluído; encerrado/cancelado é imutável; tipo de meta, data inicial e inscrição não mudam depois de publicado; `finished` só pela função |
| inscrição (`challenge_participants`) | aprovado | só em desafio ativo que exige inscrição; `member_id` sempre o do usuário; só sai enquanto ativo e sem ter concluído |
| `list_challenges`, `get_challenge_progress` | aprovado | progresso calculado; lista de participantes respeita `show_in_ranking` |
| `finish_challenge` | `challenges.manage` | fecha o resultado, marca quem concluiu, notifica e avalia conquistas |
| `get_my_achievements` | aprovado | progresso até cada conquista |
| `list_achievement_holders`, `revoke_achievement` | `challenges.manage` | revogação exige motivo e é auditada |
| `evaluate_achievements`, `close_challenge`, `finish_due_challenges` | — | internas (sem EXECUTE para o navegador) |

`evaluate_achievements` roda por gatilho quando uma atividade é aprovada/corrigida, quando uma presença é marcada e ao encerrar um desafio.
