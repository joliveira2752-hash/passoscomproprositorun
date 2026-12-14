import { SupabaseNotConfiguredError } from './supabase'

/**
 * Traduz erros do Supabase/PostgreSQL para mensagens claras em português
 * (seção 22). Mensagens P0001/23514 levantadas pelas nossas funções já vêm
 * em português e são repassadas.
 */
type MaybePgError = { code?: string; message?: string; status?: number; name?: string }

const AUTH_MESSAGES: Array<[RegExp, string]> = [
  [/invalid login credentials/i, 'E-mail ou senha incorretos.'],
  [/email not confirmed/i, 'Confirme seu e-mail antes de entrar. Verifique sua caixa de entrada.'],
  [/user already registered/i, 'Já existe uma conta com este e-mail.'],
  [/password should be at least/i, 'A senha deve ter pelo menos 8 caracteres.'],
  [/rate limit|too many requests/i, 'Muitas tentativas. Aguarde alguns minutos e tente novamente.'],
  [/jwt expired|refresh token/i, 'Sua sessão expirou. Entre novamente.'],
]

export function translateError(error: unknown): string {
  if (error instanceof SupabaseNotConfiguredError) return 'Conexão com o banco não configurada.'
  if (typeof navigator !== 'undefined' && navigator.onLine === false) return 'Sem conexão — tente novamente.'

  const e = (error ?? {}) as MaybePgError
  const message = e.message ?? ''

  for (const [pattern, text] of AUTH_MESSAGES) if (pattern.test(message)) return text

  switch (e.code) {
    case '42501':
      return /alterar|permitid|permissão/i.test(message) && !/permission denied/i.test(message)
        ? message
        : 'Você não tem permissão para esta ação.'
    case 'PGRST301':
    case 'PGRST302':
      return 'Sua sessão expirou. Entre novamente.'
    case 'PGRST202':
    case '42883':
      return 'O banco ainda não tem esta função. Rode o arquivo supabase/atualizar_0012_a_0014.sql no SQL Editor do Supabase e recarregue a página.'
    case '23505':
      return 'Este registro já existe.'
    case '23503':
      return 'Este registro está vinculado a outro item e não pode ser alterado assim.'
    case '23514':
    case '23502':
    case '22001':
      return isPortuguese(message) ? message : 'Algum dado informado é inválido. Confira os campos.'
    case 'P0001':
      return message || 'Não foi possível concluir a ação.'
  }

  if (/failed to fetch|networkerror|load failed/i.test(message)) return 'Sem conexão — tente novamente.'
  if (isPortuguese(message)) return message
  return 'Algo deu errado. Tente novamente em instantes.'
}

function isPortuguese(text: string): boolean {
  return /[ãõçáéíóúâêô]|\b(não|você|atividade|evento|data|informe)\b/i.test(text)
}
