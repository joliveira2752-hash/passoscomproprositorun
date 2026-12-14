import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Badge, Button, Card, ConfirmDialog, EmptyState, ErrorState, PageHeader, Skeleton, useToast } from '@/components/ui'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { translateError } from '@/lib/errors'
import { formatDateTime } from '@/lib/format'
import { listDeletionRequests, processDeletionRequest, type DeletionRequest } from '@/services/members'

export function DeletionsPage() {
  const qc = useQueryClient()
  const toast = useToast()
  const [status, setStatus] = useState<'open' | 'completed' | 'rejected'>('open')
  const [target, setTarget] = useState<{ r: DeletionRequest; action: 'complete' | 'reject' } | null>(null)
  const q = useQuery({ queryKey: ['deletions', status], queryFn: () => listDeletionRequests(status) })
  const run = useMutation({
    mutationFn: ({ r, action, note }: { r: DeletionRequest; action: 'complete' | 'reject'; note?: string }) => processDeletionRequest(r.id!, action, note),
    onSuccess: (_d, v) => { toast.success(v.action === 'complete' ? 'Conta e dados apagados.' : 'Pedido recusado.'); qc.invalidateQueries({ queryKey: ['deletions'] }); qc.invalidateQueries({ queryKey: ['admin-members'] }) },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <div className="space-y-6">
      <PageHeader eyebrow="Painel administrativo" title="Pedidos de exclusão" description="Pedidos de integrantes para apagar a conta e os dados pessoais (LGPD)." />
      <SegmentedTabs label="Status" value={status} onChange={setStatus} options={[{ value: 'open', label: 'Abertos' }, { value: 'rejected', label: 'Recusados' }]} />
      {q.isLoading && <Skeleton className="h-24" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.length === 0 && <EmptyState title="Nenhum pedido" />}
      {q.data?.map((r) => (
        <Card key={r.id}>
          <div className="flex flex-wrap items-center gap-2"><strong>{r.full_name}</strong><Badge>{r.member_role}</Badge><span className="text-xs text-muted">{r.created_at && formatDateTime(r.created_at)}</span></div>
          {r.reason && <p className="mt-1 text-sm">Motivo: {r.reason}</p>}
          {status === 'open' && (
            <div className="mt-3 flex gap-2">
              <Button variant="danger" size="sm" onClick={() => setTarget({ r, action: 'complete' })}>Apagar conta e dados</Button>
              <Button variant="secondary" size="sm" onClick={() => setTarget({ r, action: 'reject' })}>Recusar</Button>
            </div>
          )}
        </Card>
      ))}
      <ConfirmDialog open={target !== null} onClose={() => setTarget(null)} tone={target?.action === 'complete' ? 'danger' : 'primary'}
        title={target?.action === 'complete' ? 'Apagar conta e dados' : 'Recusar pedido'}
        description={target?.action === 'complete' ? `Isso apaga de forma definitiva a conta de ${target.r.full_name}, com atividades, presenças e conquistas. Não dá para desfazer.` : undefined}
        confirmLabel={target?.action === 'complete' ? 'Apagar definitivamente' : 'Recusar'}
        confirmText={target?.action === 'complete' ? 'APAGAR' : undefined}
        reason={target?.action === 'reject' ? { label: 'Motivo (o integrante será avisado)', minLength: 3 } : undefined}
        onConfirm={async (note) => { await run.mutateAsync({ r: target!.r, action: target!.action, note }).catch(() => undefined); setTarget(null) }} />
    </div>
  )
}
