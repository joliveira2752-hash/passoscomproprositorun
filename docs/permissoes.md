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
