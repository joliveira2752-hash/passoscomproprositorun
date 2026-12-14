import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import type { Database } from '@/types/database.types'

/**
 * Cliente Supabase único da aplicação.
 *
 * Regras:
 *  - Só a chave pública "anon" é usada no navegador (nunca service_role).
 *  - Componentes NÃO importam este arquivo: usam src/services/*.
 *  - Sem variáveis de ambiente, o cliente é null e a interface mostra
 *    "Conexão com o banco não configurada" em vez de dados falsos.
 */
const url = import.meta.env.VITE_SUPABASE_URL?.trim()
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY?.trim()

function looksLikeServiceRole(key: string): boolean {
  // JWT legado: o payload declara o papel. Recusa explicitamente service_role.
  try {
    const payload = JSON.parse(atob(key.split('.')[1] ?? '')) as { role?: string }
    return payload.role === 'service_role'
  } catch {
    return key.startsWith('sb_secret_')
  }
}

export const isSupabaseConfigured = Boolean(url && anonKey && !looksLikeServiceRole(anonKey ?? ''))

if (anonKey && looksLikeServiceRole(anonKey)) {
  console.error(
    'VITE_SUPABASE_ANON_KEY contém uma chave service_role/secreta. Ela NÃO pode ser usada no navegador. Use a chave anon.',
  )
}

export const supabase: SupabaseClient<Database> | null = isSupabaseConfigured
  ? createClient<Database>(url!, anonKey!, {
      auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
    })
  : null

export class SupabaseNotConfiguredError extends Error {
  constructor() {
    super('Conexão com o banco não configurada.')
    this.name = 'SupabaseNotConfiguredError'
  }
}

/** Uso exclusivo da camada de serviços. */
export function requireSupabase(): SupabaseClient<Database> {
  if (!supabase) throw new SupabaseNotConfiguredError()
  return supabase
}
