# Passos com Propósito Run

Aplicação web da comunidade de corrida **Passos com Propósito Run** — Sorriso, MT.
*"Não importa o ritmo. Importa caminhar juntos."*

Três ambientes sobre o mesmo banco Supabase: **site público** (`/`), **área dos
integrantes** (`/app`) e **painel administrativo** (`/admin`).

> Status: **Fase 2 — Autenticação e aprovação** concluída (Fase 1 — Fundação também) (veja `docs/testes.md`). As fases seguintes
> estão descritas na especificação (seção 24).

## Começo rápido

```bash
npm install
cp .env.example .env.local   # preencha URL e chave anon do Supabase
npm run dev
```

Sem `.env.local`, a aplicação abre normalmente e exibe
"Conexão com o banco não configurada" — nunca dados fictícios.

## Scripts

| Comando | O que faz |
|---|---|
| `npm run dev` | Servidor de desenvolvimento |
| `npm run build` | Checagem de tipos + build de produção |
| `npm run typecheck` | Só a checagem de tipos |
| `npm test` | Testes unitários (formatadores, erros) |
| `npm run db:test` | Sobe um PostgreSQL temporário, aplica **todas as migrations do zero**, o seed, e roda os testes de segurança (RLS) — não precisa de Docker |
| `GEN_TYPES=1 npm run db:test` | Idem + regenera `src/types/database.types.ts` |
| `npm run gen:types` | Gera os tipos pelo Supabase CLI (projeto vinculado) |
| `npm run brand:icons` | Regenera favicon/ícones/OG a partir de `public/brand/logo-original.png` |

## Primeiro owner (uma única vez)

Depois de criar sua conta pelo formulário de cadastro, rode no **SQL Editor** do Supabase:

```sql
update public.profiles
set role = 'owner', membership_status = 'approved', approved_at = now()
where id = (select id from auth.users where email = 'SEU-EMAIL@exemplo.com');
```

A partir daí, toda gestão de papéis acontece pelo painel (e fica registrada na auditoria).

## Documentação

- `docs/instalacao.md` — Supabase, migrations, Auth, Storage, variáveis, publicação
- `docs/permissoes.md` — matriz papel × permissão × tela
- `docs/decisoes.md` — decisões técnicas e pontos da especificação ajustados
- `docs/testes.md` — roteiro e resultados
- `docs/integracoes-futuras.md` — WhatsApp e dependências externas
