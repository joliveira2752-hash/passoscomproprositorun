import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useNavigate } from 'react-router-dom'
import { Bell, CheckCheck } from 'lucide-react'
import { Button, EmptyState, ErrorState, PageHeader, Skeleton } from '@/components/ui'
import { listNotifications, markAllRead, markRead, type NotificationRow } from '@/services/notifications'
import { translateError } from '@/lib/errors'
import { formatDateTime } from '@/lib/format'
import { cn } from '@/lib/cn'

export function NotificationsPage() {
  const qc = useQueryClient()
  const navigate = useNavigate()
  const query = useQuery({ queryKey: ['notifications', 'list'], queryFn: () => listNotifications() })
  const refresh = () => qc.invalidateQueries({ queryKey: ['notifications'] })
  const readOne = useMutation({ mutationFn: markRead, onSuccess: refresh })
  const readAll = useMutation({ mutationFn: markAllRead, onSuccess: refresh })

  function open(n: NotificationRow) {
    if (!n.read_at) readOne.mutate(n.id)
    if (n.link) navigate(n.link)
  }
  const unread = query.data?.filter((n) => !n.read_at).length ?? 0

  return (
    <div>
      <PageHeader title="Notificações" description="Avisos sobre seu cadastro, atividades, eventos e conquistas."
        actions={unread > 0 && <Button variant="secondary" size="sm" loading={readAll.isPending} icon={<CheckCheck className="h-4 w-4" aria-hidden />} onClick={() => readAll.mutate()}>Marcar todas como lidas</Button>} />
      {query.isLoading && <div className="space-y-2">{Array.from({ length: 4 }).map((_, i) => <Skeleton key={i} className="h-20" />)}</div>}
      {query.isError && <ErrorState message={translateError(query.error)} onRetry={() => void query.refetch()} />}
      {query.data?.length === 0 && <EmptyState icon={<Bell className="h-6 w-6" aria-hidden />} title="Nenhuma notificação" description="Quando houver novidades, elas aparecem aqui." />}
      <ul className="space-y-2">
        {query.data?.map((n) => (
          <li key={n.id}>
            <button type="button" onClick={() => open(n)}
              className={cn('w-full rounded-card border p-4 text-left transition-colors hover:border-gold/50', n.read_at ? 'border-border bg-surface' : 'border-gold/40 bg-gold/5')}>
              <div className="flex items-start justify-between gap-3">
                <p className="font-medium text-text">{!n.read_at && <span className="mr-2 inline-block h-2 w-2 rounded-full bg-gold align-middle" aria-label="Não lida" />}{n.title}</p>
                <span className="tabular shrink-0 text-xs text-muted">{formatDateTime(n.created_at)}</span>
              </div>
              <p className="mt-1 text-sm text-muted">{n.message}</p>
            </button>
          </li>
        ))}
      </ul>
    </div>
  )
}
