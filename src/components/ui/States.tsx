import type { ReactNode } from 'react'
import { AlertTriangle, Database, Inbox, RotateCw } from 'lucide-react'
import { Button } from './Button'
import { cn } from '@/lib/cn'

interface EmptyStateProps {
  title: string
  description?: ReactNode
  icon?: ReactNode
  action?: ReactNode
  className?: string
}

/** Estado vazio: mensagem + ação útil (seção 22). Nunca dados inventados. */
export function EmptyState({ title, description, icon, action, className }: EmptyStateProps) {
  return (
    <div className={cn('flex flex-col items-center rounded-card border border-dashed border-border px-6 py-12 text-center', className)}>
      <div className="mb-4 grid h-12 w-12 place-items-center rounded-full bg-surface-2 text-gold">
        {icon ?? <Inbox className="h-6 w-6" aria-hidden />}
      </div>
      <h3 className="text-lg text-text">{title}</h3>
      {description && <p className="mt-1 max-w-md text-sm text-muted">{description}</p>}
      {action && <div className="mt-5">{action}</div>}
    </div>
  )
}

export function ErrorState({ message, onRetry }: { message: string; onRetry?: () => void }) {
  return (
    <div role="alert" className="flex flex-col items-center rounded-card border border-danger/30 bg-danger-soft px-6 py-10 text-center">
      <AlertTriangle className="mb-3 h-7 w-7 text-danger" aria-hidden />
      <p className="max-w-md text-sm text-text">{message}</p>
      {onRetry && (
        <Button variant="secondary" size="sm" className="mt-4" icon={<RotateCw className="h-4 w-4" aria-hidden />} onClick={onRetry}>
          Tentar novamente
        </Button>
      )}
    </div>
  )
}

/** Aviso exibido quando o Supabase não está configurado (regra 0.3). */
export function NotConfiguredState({ compact = false }: { compact?: boolean }) {
  return (
    <div className={cn('flex items-start gap-3 rounded-card border border-warning/40 bg-warning-soft text-sm', compact ? 'p-3' : 'p-5')}>
      <Database className="mt-0.5 h-5 w-5 shrink-0 text-warning" aria-hidden />
      <div>
        <p className="font-semibold text-text">Conexão com o banco não configurada</p>
        {!compact && (
          <p className="mt-1 text-muted">
            Defina <code className="text-text">VITE_SUPABASE_URL</code> e <code className="text-text">VITE_SUPABASE_ANON_KEY</code> no
            arquivo <code className="text-text">.env.local</code> e reinicie a aplicação. Nenhum dado é exibido até lá.
          </p>
        )}
      </div>
    </div>
  )
}
