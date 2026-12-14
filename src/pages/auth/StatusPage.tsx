import { useState } from 'react'
import { Navigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { Ban, Hourglass, XCircle } from 'lucide-react'
import { AuthShell } from './AuthShell'
import { Button, Textarea, useToast } from '@/components/ui'
import { useAuth } from '@/hooks/useAuth'
import { getMyLatestRequest, getPublicSettings, reapplyMembership } from '@/services/profiles'
import { translateError } from '@/lib/errors'
import { formatDate } from '@/lib/format'

/** Situação do cadastro: pending / rejected / suspended (seção 4). */
export function StatusPage() {
  const { profile, signOut, refresh } = useAuth()
  const toast = useToast()
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const status = profile?.membership_status

  const { data: request } = useQuery({
    queryKey: ['my-request', profile?.id],
    queryFn: () => getMyLatestRequest(profile!.id),
    enabled: Boolean(profile) && status !== 'approved',
  })
  const { data: settings } = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings, staleTime: 5 * 60_000 })

  if (!profile) return <Navigate to="/entrar" replace />
  if (status === 'approved') return <Navigate to="/app" replace />

  async function reapply() {
    setBusy(true)
    try {
      await reapplyMembership(message)
      await refresh()
      toast.success('Nova solicitação enviada.')
    } catch (e) {
      toast.error(translateError(e))
    } finally { setBusy(false) }
  }

  const logout = <Button variant="ghost" onClick={() => void signOut()}>Sair</Button>
  const contact = settings?.whatsapp
    ? <a className="text-gold underline" href={`https://wa.me/55${settings.whatsapp.replace(/\D/g, '').replace(/^55/, '')}`} target="_blank" rel="noreferrer">WhatsApp da organização</a>
    : null

  if (status === 'pending') {
    return (
      <AuthShell title="Solicitação em análise">
        <div className="flex flex-col items-center text-center">
          <Hourglass className="h-10 w-10 text-gold" aria-hidden />
          <p className="mt-4 text-text">Sua solicitação foi recebida e está aguardando aprovação.</p>
          <p className="mt-2 text-sm text-muted">
            {request ? `Enviada em ${formatDate(request.created_at)}. ` : ''}Você será avisado por aqui quando for analisada.
          </p>
          <div className="mt-5 flex gap-2">
            <Button variant="secondary" onClick={() => void refresh()}>Verificar novamente</Button>
            {logout}
          </div>
        </div>
      </AuthShell>
    )
  }

  if (status === 'rejected') {
    return (
      <AuthShell title="Solicitação não aprovada">
        <div className="flex flex-col items-center text-center">
          <XCircle className="h-10 w-10 text-danger" aria-hidden />
          <p className="mt-4 text-sm text-muted">Motivo informado pela organização:</p>
          <p className="mt-1 rounded-lg border border-border bg-surface-2 p-3 text-text">{request?.rejection_reason ?? 'Não informado.'}</p>
        </div>
        {settings?.allow_reapply ? (
          <div className="mt-5 space-y-3">
            <Textarea label="Mensagem para a organização (opcional)" rows={3} maxLength={1000} value={message} onChange={(e) => setMessage(e.target.value)} />
            <Button className="w-full" loading={busy} onClick={reapply}>Solicitar novamente</Button>
          </div>
        ) : (
          <p className="mt-4 text-center text-sm text-muted">No momento não é possível enviar uma nova solicitação. {contact}</p>
        )}
        <div className="mt-4 flex justify-center">{logout}</div>
      </AuthShell>
    )
  }

  return (
    <AuthShell title="Acesso suspenso">
      <div className="flex flex-col items-center text-center">
        <Ban className="h-10 w-10 text-warning" aria-hidden />
        <p className="mt-4 text-text">Seu acesso à área exclusiva está suspenso.</p>
        {profile.suspended_reason && <p className="mt-2 rounded-lg border border-border bg-surface-2 p-3 text-sm text-muted">Motivo: {profile.suspended_reason}</p>}
        <p className="mt-3 text-sm text-muted">Para conversar com a organização {contact ?? 'entre em contato com um dos organizadores'}.</p>
        <div className="mt-5">{logout}</div>
      </div>
    </AuthShell>
  )
}
