# Testes

## Fase 1 — Fundação

### Critérios de pronto
| Critério | Resultado |
|---|---|
| Migrations rodam do zero sem erro | ✅ `npm run db:test` aplica 0001–0007 num banco vazio |
| Seed idempotente | ✅ aplicado duas vezes sem erro nem duplicidade |
| Testes de RLS básicos passam | ✅ 122 verificações em `supabase/tests/0001_rls_basico.sql` |
| Layouts navegam no celular | ✅ 390×844 (Chromium): menu público em tela cheia, barra inferior + "Mais" na área do membro, gaveta no admin; sem erros de console; todos os alvos de toque ≥ 44 px |
| `npm run build` e tipos sem erros | ✅ |
| Testes unitários | ✅ 13 (formatação pt-BR, fuso America/Cuiaba, ritmo, tradução de erros) |

### O que os testes de segurança cobrem (contas: pending, member, member2, organizer com permissões parciais, admin, admin suspenso, owner, visitante)
- Cadastro: gatilho ignora `role`/`status` enviados pelo navegador; cria solicitação; registra termos com a versão do servidor; notifica quem tem `members.approve`; no máximo uma solicitação pendente.
- **pending** não lê nada da área exclusiva (eventos, atividades, presenças, mural, desafios, conquistas, galeria) e não se autoaprova.
- **member** não altera o próprio role/status/e-mail; não lê telefone/e-mail de outros; não insere atividade direto, não registra para terceiros, não aprova nem muda a origem; edita só a própria atividade pendente, respeitando data futura e prazo retroativo; não vê pendentes de outros; não concede permissões, não cria evento, não marca presença, não lê/insere auditoria, não altera configurações, não cria notificações (só marca como lida), não executa TRUNCATE nem funções internas, não publica comunicado.
- **organizer** sem `activities.review` não aprova atividade nem vê pendentes de outros; cria evento com `events.manage` e a autoria é definida pelo servidor; não se promove.
- **admin** tem todas as permissões granulares, vê a fila de solicitações; não cria outro admin; não altera/apaga/trunca a auditoria; vê só as próprias ações na auditoria; edição de evento gera log antes/depois.
- **owner** vê a auditoria completa e também não a apaga.
- **admin suspenso** perde todas as permissões e o acesso.
- **visitante** não lê nenhuma tabela nem executa funções de usuário logado.
- **Storage**: visitante lê `public-media` e não enxerga `private-media` (não consegue assinar URL); avatar só de perfil público; integrante envia só para a própria pasta; não vê foto de atividade de outros nem foto de galeria não publicada; permissões por pasta (`events/`, `brand/`, ...).

### A verificar com um projeto Supabase real (fases seguintes)
- URL de arquivo privado não abre sem assinatura (comportamento do serviço de Storage).
- Roteiro funcional completo (seção 23) — preenchido a cada fase.

## Fase 2 — Autenticação e aprovação

### Critérios de pronto
| Critério | Resultado |
|---|---|
| Fluxo pending → approved/rejected/suspended ponta a ponta | ✅ no banco (testes SQL com as funções reais); ✅ na interface (navegador real, backend simulado). ⏳ **Falta rodar com um projeto Supabase real e contas reais** (e-mail de confirmação, senha) — veja o roteiro abaixo |
| Testes SQL | ✅ `supabase/tests/0002_aprovacao_papeis.sql` (aprovação, recusa com motivo, nova solicitação, suspensão/reativação, hierarquia, papéis, permissões, transferência de owner, "sempre um owner", auditoria por papel, privilégios de execução) |
| Testes unitários | ✅ formulários (Zod), formatadores, erros |
| Build e tipos | ✅ |

### Interface (Chromium 390×844, respostas do backend simuladas)
Visitante em `/app` e `/admin` → `/entrar` · validação do cadastro e máscara de telefone · pendente → "Solicitação em análise" e bloqueado em `/app` ·
rejeitado vê o motivo e "Solicitar novamente" chama `reapply_membership` · suspenso vê motivo e contato · aprovado entra em `/app` ·
member em `/admin` → 403 · contador de notificações · nova versão dos termos pede novo aceite · organizer com 1 permissão vê só 3 itens no menu e leva 403 em Auditoria/Administradores digitando a URL ·
owner vê os 13 itens · sair limpa a sessão e `/app` volta a pedir login.

### Roteiro com Supabase real (marcar ao executar)
- [ ] Cadastro → e-mail de confirmação chega e o link volta para `/entrar`
- [ ] Login → "Solicitação em análise"; quem tem `members.approve` recebe o sino
- [ ] Aprovar → usuário recebe notificação e acessa `/app`
- [ ] Recusar com motivo → usuário vê o motivo; "Solicitar novamente" cria nova solicitação
- [ ] Suspender → usuário perde acesso e vê o motivo; Reativar → volta
- [ ] Recuperação de senha → e-mail → `/nova-senha` → entra com a nova senha
- [ ] Promover organizer, ligar/desligar permissões, conferir 403 nas telas sem permissão
- [ ] Transferir owner (digitando o nome) e conferir a auditoria
- [ ] Trocar versão dos termos em `app_settings` e conferir o novo aceite

## Fase 3 — Atividades, painel e ranking

Automatizado: `npm run db:test` (312 verificações; 100 da Fase 3 em `0003_atividades_ranking.sql`), `npm test` (24),
`npm run build`. Interface conferida em 390×844 com o Supabase simulado (painel, registro com duplicidade,
histórico/edição, ranking, aprovação em lote).

Checklist com Supabase real:
- [ ] Registrar corrida (vírgula decimal, ritmo ao vivo, foto) → fica **pendente** e não entra no ranking
- [ ] Registrar a mesma corrida de novo → aviso de duplicidade; "mesmo assim" registra
- [ ] Aprovar/rejeitar (com motivo) como organizer com `activities.review`; integrante recebe notificação
- [ ] Aprovação em lote; ranking mensal/anual/geral muda só depois da aprovação
- [ ] Corrigir atividade aprovada → histórico de revisões e ranking atualizado
- [ ] Desligar "aparecer no ranking" → some para os outros e aparece o aviso para o próprio
- [ ] Organizer com `register_for_others` registra para outro integrante
- [ ] Foto: só o dono e quem revisa abre (URL assinada de 2 min)

## Fase 4 — Agenda e presenças

Automatizado: `npm run db:test` (0004: vagas, concorrência lógica, presença só após o início, notificações, lembretes,
privilégios), `npm test` (25), `npm run build`. Interface conferida em 390×844 com o Supabase simulado
(agenda, confirmação, lista de chamada, criação de evento com fuso de Cuiabá).

Checklist com Supabase real:
- [ ] Criar evento com limite de 2 vagas; 3 integrantes tentam confirmar → o terceiro vê "Vagas esgotadas"
- [ ] Cancelar uma confirmação libera a vaga; depois do início não é possível cancelar
- [ ] Editar local/horário → confirmados recebem notificação; cancelar evento → notificação com o motivo
- [ ] Após o início: lista de chamada, busca, marcar quem não confirmou, "Marcar todos os confirmados"
- [ ] Presença marcada aparece no ranking de presenças e no painel; ausente não pontua
- [ ] Ativar o pg_cron (ver `docs/instalacao.md`) e conferir o lembrete 24 h antes

## Fase 5 — Desafios e conquistas

Automatizado: `npm run db:test` (0005: conquistas por km, correção que reduz total, revogação, ciclo do desafio,
progresso coletivo/individual/inscrição, encerramento, privilégios), `npm test` (31), `npm run build`.
Interface conferida em 390×844 com o Supabase simulado.

Checklist com Supabase real:
- [ ] Criar desafio (rascunho) → integrantes não veem; publicar → todos recebem notificação
- [ ] Desafio coletivo: soma de todos; desafio com inscrição: só inscritos; atividade pendente não conta
- [ ] Progresso e gráfico diário mudam ao aprovar uma atividade
- [ ] Encerrar → quem atingiu a meta é notificado e ganha "Desafio concluído"
- [ ] Aprovar 5 km acumulados → "Primeiros 5 km" + notificação; corrigir para menos não remove
- [ ] Revogar conquista com motivo → aparece na auditoria e não volta sozinha
- [ ] Agendar `finish_due_challenges()` no pg_cron (ver `docs/instalacao.md`)

## Checklist final com Supabase real (fazer uma vez)
1. Rodar `supabase/setup_completo.sql` no SQL Editor (inclui as migrações 0001–0015).
2. Criar a conta, confirmar o e-mail e promover a owner (SQL em `docs/instalacao.md`).
3. Em Configurações: preencher termos e privacidade; em Publicações > Participação: ligar mural/comentários se desejado.
4. Testar: registrar atividade → aprovar → ranking; criar evento público → aparece em /agenda sem login; enviar foto, publicar como pública com consentimento → aparece em /galeria.
5. Perfil → Baixar meus dados e Pedir exclusão.
