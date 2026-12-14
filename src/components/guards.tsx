import { useEffect, useState, type ReactNode } from 'react'
import { Navigate, Outlet, useLocation } from 'react-router-dom'
import { PageSkeleton, ErrorState, NotConfiguredState, Button, Modal } from '@/components/ui'
import { useAuth } from '@/hooks/useAuth'
import { usePermissions } from '@/hooks/usePermissions'
import { isSupabaseConfigured } from '@/lib/supabase'
import { translateError } from '@/lib/errors'
import { ForbiddenPage } from '@/pages/StatusPages'
import type { AdminAccess } from '@/app/navigation'
import { acceptTerms, getPublicSettings } from '@/services/profiles'
import { useQuery } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { useToast } from '@/components/ui'

function FullPageState({ children }: { children: ReactNode }) {
  return <div className="container-page grid min-h-dvh place-items-center py-10"><div className="w-full max-w-lg">{children}</div></div>
}

/** Exige sessão; senão manda para /entrar guardando a página pedida. */
export function RequireAuth() {
  const { loading, session, profile, error, refresh } = useAuth()
  const location = useLocation()

  if (!isSupabaseConfigured) return <FullPageState><NotConfiguredState /></FullPageState>
  if (loading) return <FullPageState><PageSkeleton /></FullPageState>
  if (!session) return <Navigate to="/entrar" replace state={{ from: location.pathname + location.search }} />
  if (error && !profile) return <FullPageState><ErrorState message={translateError(error)} onRetry={() => void refresh()} /></FullPageState>
  if (!profile) return <FullPageState><PageSkeleton /></FullPageState>
  return <Outlet />
}

/** Só integrantes aprovados; os demais vão para a página de situação. */
export function RequireApproved() {
  const { profile } = useAuth()
  if (profile?.membership_status !== 'approved') return <Navigate to="/status" replace />
  return (
    <>
      <TermsGate />
      <Outlet />
    </>
  )
}

/** Nova versão dos termos → pede novo aceite (não bloqueia quem já aceitou antes de mudar). */
function TermsGate() {
  const { profile, refresh } = useAuth()
  const toast = useToast()
  const [busy, setBusy] = useState(false)
  const { data: settings } = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings, staleTime: 5 * 60_000 })

  const outdated = Boolean(settings && profile && profile.terms_version !== settings.terms_version)
  const [open, setOpen] = useState(false)
  useEffect(() => { setOpen(outdated) }, [outdated])

  async function accept() {
    setBusy(true)
    try {
      await acceptTerms()
      await refresh()
      setOpen(false)
      toast.success('Termos aceitos. Obrigado!')
    } catch (e) {
      toast.error(translateError(e))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      open={open}
      onClose={() => undefined}
      dismissible={false}
      title="Atualizamos nossos termos"
      description="Para continuar usando a área do integrante, leia e aceite a nova versão."
      footer={<Button loading={busy} onClick={accept}>Li e aceito (versão {settings?.terms_version})</Button>}
    >
      <p className="text-sm text-muted">
        Leia os <Link to="/termos" target="_blank" className="text-gold underline">termos de uso</Link> e a{' '}
        <Link to="/privacidade" target="_blank" className="text-gold underline">política de privacidade</Link>.
      </p>
    </Modal>
  )
}

/** Painel administrativo: organizer ou superior. */
export function RequireStaff() {
  const { isStaff } = usePermissions()
  const { profile } = useAuth()
  if (profile?.membership_status !== 'approved') return <Navigate to="/status" replace />
  if (!isStaff) return <Navigate to="/403" replace />
  return <Outlet />
}

/** Página do admin com regra própria (papel mínimo e/ou permissões). Sem acesso → 403. */
export function RequireAccess({ access, children }: { access: AdminAccess; children: ReactNode }) {
  const { canAccess } = usePermissions()
  if (!canAccess(access)) return <ForbiddenPage />
  return <>{children}</>
}

/** Quem já está logado e aprovado não precisa ver login/cadastro. */
export function RedirectIfSignedIn({ children }: { children: ReactNode }) {
  const { session, profile, loading } = useAuth()
  const location = useLocation()
  if (loading || !session || !profile) return <>{children}</>
  const from = (location.state as { from?: string } | null)?.from
  return <Navigate to={profile.membership_status === 'approved' ? (from ?? '/app') : '/status'} replace />
}
