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
