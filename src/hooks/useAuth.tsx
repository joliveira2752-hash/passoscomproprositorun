import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import type { Session } from '@supabase/supabase-js'
import { isSupabaseConfigured } from '@/lib/supabase'
import * as authService from '@/services/auth'
import { getMyPermissions, getMyProfile, type MyProfile } from '@/services/profiles'
import type { Permission } from '@/lib/constants'

interface AuthState {
  /** Ainda descobrindo se há sessão/perfil. */
  loading: boolean
  session: Session | null
  profile: MyProfile | null
  permissions: Permission[]
  /** Erro ao carregar o perfil (rede, banco). */
  error: Error | null
  /** Evento de recuperação de senha detectado (link do e-mail). */
  recovering: boolean
  refresh: () => Promise<void>
  signOut: () => Promise<void>
}

const AuthContext = createContext<AuthState | null>(null)

export function AuthProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient()
  const [loading, setLoading] = useState(isSupabaseConfigured)
  const [session, setSession] = useState<Session | null>(null)
  const [profile, setProfile] = useState<MyProfile | null>(null)
  const [permissions, setPermissions] = useState<Permission[]>([])
  const [error, setError] = useState<Error | null>(null)
  const [recovering, setRecovering] = useState(false)

  const loadAccount = useCallback(async (s: Session | null) => {
    if (!s) {
      setProfile(null)
      setPermissions([])
      setError(null)
      return
    }
    try {
      const [p, perms] = await Promise.all([getMyProfile(), getMyPermissions()])
      setProfile(p)
      setPermissions(perms)
      setError(null)
    } catch (e) {
      setError(e instanceof Error ? e : new Error(String(e)))
    }
  }, [])

  useEffect(() => {
    if (!isSupabaseConfigured) return
    let active = true
    authService.getSession()
      .then((s) => { if (!active) return; setSession(s); return loadAccount(s) })
      .catch((e) => { if (active) setError(e instanceof Error ? e : new Error(String(e))) })
      .finally(() => { if (active) setLoading(false) })

    const unsubscribe = authService.onAuthChange((event, s) => {
      if (event === 'PASSWORD_RECOVERY') setRecovering(true)
      setSession(s)
      // Não chama o banco dentro do callback do Auth (evita travar); agenda.
      window.setTimeout(() => {
        if (!active) return
        if (event === 'SIGNED_OUT') queryClient.clear()
        void loadAccount(s)
      }, 0)
    })
    return () => { active = false; unsubscribe() }
  }, [loadAccount, queryClient])

  const refresh = useCallback(async () => { await loadAccount(session) }, [loadAccount, session])

  const signOut = useCallback(async () => {
    await authService.signOut()
    queryClient.clear() // limpa o cache de queries (seção 6)
    setProfile(null)
    setPermissions([])
    setSession(null)
  }, [queryClient])

  const value = useMemo<AuthState>(
    () => ({ loading, session, profile, permissions, error, recovering, refresh, signOut }),
    [loading, session, profile, permissions, error, recovering, refresh, signOut],
  )
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export function useAuth(): AuthState {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth precisa estar dentro de <AuthProvider>')
  return ctx
}
