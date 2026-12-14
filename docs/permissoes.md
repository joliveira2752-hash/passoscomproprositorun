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
