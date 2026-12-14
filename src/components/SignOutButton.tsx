import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { LogOut } from 'lucide-react'
import { useAuth } from '@/hooks/useAuth'
import { useToast } from '@/components/ui'
import { translateError } from '@/lib/errors'
import { cn } from '@/lib/cn'

export function SignOutButton({ className, label = 'Sair' }: { className?: string; label?: string }) {
  const { signOut } = useAuth()
  const navigate = useNavigate()
  const toast = useToast()
  const [busy, setBusy] = useState(false)
  async function handle() {
    setBusy(true)
    try { await signOut(); navigate('/', { replace: true }) } catch (e) { toast.error(translateError(e)); setBusy(false) }
  }
  return (
    <button type="button" onClick={handle} disabled={busy}
      className={cn('flex min-h-touch items-center gap-3 rounded-lg px-3 text-sm text-muted hover:text-text disabled:opacity-60', className)}>
      <LogOut className="h-[18px] w-[18px]" aria-hidden />{label}
    </button>
  )
}
