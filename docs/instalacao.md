# Instalação e configuração

> Documento atualizado a cada fase. Versão: **Fase 1**.

## 1. Criar o projeto Supabase
1. Crie um projeto em supabase.com (região mais próxima: São Paulo).
2. Em **Project Settings → API**, copie a **Project URL** e a chave **anon / publishable**.
   A chave `service_role`/secreta **nunca** vai para o frontend (a aplicação recusa uma chave
   desse tipo se for colocada por engano).

## 2. Rodar as migrations
Opção A — Supabase CLI:
```bash
npx supabase login
npx supabase link --project-ref SEU_PROJECT_REF
npx supabase db push          # aplica supabase/migrations/*.sql em ordem
```
Opção B — SQL Editor: execute os arquivos de `supabase/migrations/` **em ordem numérica**
(0001 → 0007) e depois `supabase/seed.sql`.

O `seed.sql` contém somente configuração (textos padrão e as 7 conquistas padrão). Ele pode
ser executado mais de uma vez sem duplicar nada. A linha única de `app_settings` é criada pela
própria migration 0002.

> Não execute `supabase/tests/support/supabase_shim.sql` num projeto real — ele só simula
> o Supabase para os testes locais.

## 3. Buckets de Storage
Criados pela migration `0007_storage.sql`:

| Bucket | Acesso | Limite |
|---|---|---|
| `public-media` | leitura pública | 8 MB, JPEG/PNG/WebP |
| `private-media` | somente URL assinada | 8 MB, JPEG/PNG/WebP |
| `avatars` | privado; URL assinada (avatares de perfis públicos podem ser assinados por visitantes) | 8 MB, JPEG/PNG/WebP |

## 4. Variáveis de ambiente
```bash
cp .env.example .env.local
```
| Variável | Valor |
|---|---|
| `VITE_SUPABASE_URL` | Project URL |
| `VITE_SUPABASE_ANON_KEY` | chave anon (pública) |

## 5. Primeiro owner
Veja o README ("Primeiro owner"). É feito uma única vez, no SQL Editor.

## 6. Autenticação (Fase 2)
No painel do Supabase → **Authentication**:

1. **URL Configuration**
   - *Site URL*: o endereço publicado (ex.: `https://seu-site.vercel.app`).
   - *Redirect URLs*: adicione `https://seu-site.vercel.app/entrar` e `https://seu-site.vercel.app/nova-senha`
     (e, para desenvolvimento, `http://localhost:5173/entrar` e `http://localhost:5173/nova-senha`).
     Sem isso, os links dos e-mails (confirmação e recuperação de senha) não voltam para o site.
2. **Sign In / Providers → Email**: mantenha *Enable email provider* ligado.
   - *Confirm email* **ligado** (recomendado): o usuário confirma o e-mail antes de entrar.
     Desligado: entra direto e vai para a tela "Solicitação em análise".
   - Senha mínima: 8 caracteres (igual ao formulário).
3. **Email Templates** (em português). Sugestões:
   - *Confirm signup* — Assunto: `Confirme seu e-mail — Passos com Propósito Run`
     Corpo: `Olá! Confirme seu e-mail para concluir sua solicitação: <a href="{{ .ConfirmationURL }}">Confirmar e-mail</a>. Depois, a organização analisa seu pedido.`
   - *Reset password* — Assunto: `Redefinir sua senha — Passos com Propósito Run`
     Corpo: `Para criar uma nova senha, <a href="{{ .ConfirmationURL }}">clique aqui</a>. Se você não pediu, ignore este e-mail.`
4. **SMTP próprio** (recomendado em produção): o serviço padrão do Supabase tem limite baixo de e-mails por hora.
5. **Proteção de senha vazada** (Authentication → Policies, plano Pro) e *CAPTCHA* contra cadastros automáticos são
   recomendados, mas opcionais.

### Fluxo ponta a ponta
cadastro → (confirma e-mail) → login → **/status "Solicitação em análise"** → quem tem `members.approve`
aprova/recusa em **/admin/solicitacoes** → aprovado entra em **/app**; recusado vê o motivo em **/status**
(e, se `allow_reapply` estiver ligado, pode solicitar de novo); suspenso vê o motivo e o contato da organização.

## 7. Testes locais do banco (sem Docker)
```bash
npm run db:test
```
Requer os binários do PostgreSQL 14+ (`initdb`, `pg_ctl`, `psql`). O script cria um banco
temporário, aplica um *shim* mínimo do Supabase (papéis `anon`/`authenticated`/`service_role`,
`auth.uid()`, `storage.objects`), todas as migrations do zero, o seed (duas vezes, para provar a
idempotência) e roda `supabase/tests/*.sql`.

Com o Supabase CLI e Docker, também dá para rodar os mesmos testes no banco local oficial:
```bash
npx supabase start && npx supabase db reset
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/0001_rls_basico.sql
```
Os testes rodam dentro de uma transação e desfazem tudo ao final.

## 8. Publicação (Vercel/Netlify)
- Build: `npm run build` · Saída: `dist`
- Configure as duas variáveis `VITE_*` no painel da hospedagem.
- SPA: redirecione todas as rotas para `index.html`
  (Netlify: `/* /index.html 200`; Vercel: rewrite de `/(.*)` para `/index.html`).

## Lembretes de evento (opcional — pg_cron)

Os lembretes 24 h antes só acontecem se a função for agendada. No Supabase: **Database → Extensions → pg_cron**
(ativar) e, no SQL Editor:

```sql
select cron.schedule('lembretes-de-evento', '*/15 * * * *', $$ select public.send_event_reminders(); $$);
```

Sem isso o sistema continua funcionando; apenas não envia o lembrete (a interface não promete lembretes).
Cancelamento, alteração de evento e presença registrada notificam sem depender do cron.

Para encerrar automaticamente os desafios cujo prazo acabou (opcional; o botão "Encerrar desafio" funciona sem isso):

```sql
select cron.schedule('encerrar-desafios', '10 3 * * *', $$ select public.finish_due_challenges(); $$);
```
