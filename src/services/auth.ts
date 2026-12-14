import type { Session } from '@supabase/supabase-js'
import { requireSupabase, supabase } from '@/lib/supabase'
import type { SignUpValues } from '@/lib/schemas'

export async function getSession(): Promise<Session | null> {
  if (!supabase) return null
  const { data, error } = await supabase.auth.getSession()
  if (error) throw error
  return data.session
}

export function onAuthChange(callback: (event: string, session: Session | null) => void): () => void {
  if (!supabase) return () => undefined
  const { data } = supabase.auth.onAuthStateChange((event, session) => callback(event, session))
  return () => data.subscription.unsubscribe()
}

/**
 * Cadastro. Os dados extras vão em raw_user_meta_data; o gatilho do banco cria
 * o perfil como member/pending e ignora qualquer role/status enviado.
 * Devolve `needsEmailConfirmation` = true quando não há sessão imediata.
 */
export async function signUp(values: SignUpValues): Promise<{ needsEmailConfirmation: boolean }> {
  const client = requireSupabase()
  const { data, error } = await client.auth.signUp({
    email: values.email,
    password: values.password,
    options: {
      emailRedirectTo: `${window.location.origin}/entrar`,
      data: {
        full_name: values.fullName,
        phone: values.phone || null,
        city: values.city,
        bio: values.bio || null,
        message: values.message || null,
        terms_accepted: true,
      },
    },
  })
  if (error) throw error
  // E-mail já cadastrado (com confirmação ativa) volta com identities vazio.
  if (data.user && data.user.identities?.length === 0) {
    throw new Error('User already registered')
  }
  return { needsEmailConfirmation: !data.session }
}

export async function signIn(email: string, password: string): Promise<void> {
  const { error } = await requireSupabase().auth.signInWithPassword({ email, password })
  if (error) throw error
}

export async function signOut(): Promise<void> {
  const { error } = await requireSupabase().auth.signOut()
  if (error) throw error
}

export async function requestPasswordReset(email: string): Promise<void> {
  const { error } = await requireSupabase().auth.resetPasswordForEmail(email, {
    redirectTo: `${window.location.origin}/nova-senha`,
  })
  if (error) throw error
}

export async function updatePassword(password: string): Promise<void> {
  const { error } = await requireSupabase().auth.updateUser({ password })
  if (error) throw error
}

export async function resendConfirmation(email: string): Promise<void> {
  const { error } = await requireSupabase().auth.resend({
    type: 'signup',
    email,
    options: { emailRedirectTo: `${window.location.origin}/entrar` },
  })
  if (error) throw error
}
