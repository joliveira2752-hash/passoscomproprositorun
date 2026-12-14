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

## 6. Autenticação (detalhada na Fase 2)
Será documentado: URLs de redirecionamento, confirmação de e-mail e templates em português.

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
