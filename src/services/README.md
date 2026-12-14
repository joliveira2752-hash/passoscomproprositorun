# Camada de serviços

Regra (seção 3): **componentes nunca chamam `supabase` diretamente**.

- Um arquivo por domínio: `auth.ts`, `profiles.ts`, `activities.ts`, `events.ts`, ...
- Cada serviço importa `requireSupabase()` de `@/lib/supabase`, que lança
  `SupabaseNotConfiguredError` quando o banco não está configurado — a interface
  mostra "Conexão com o banco não configurada" em vez de dados falsos.
- Operações sensíveis chamam funções RPC (`supabase.rpc(...)`); o navegador nunca
  envia `member_id`, `created_by`, `source`, `status` ou `role` para decidir algo.
- `profiles` não permite `select('*')` (e-mail/telefone são protegidos por coluna):
  liste as colunas explicitamente ou use `get_my_profile()`.
- Os hooks de query por domínio ficam em `src/hooks/` e usam estes serviços.
