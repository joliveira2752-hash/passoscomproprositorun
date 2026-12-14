import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Check, X } from 'lucide-react'
import { Badge, Button, ConfirmDialog, DataTable, PageHeader, useToast, type Column } from '@/components/ui'
import { MemberAvatar } from '@/components/MemberAvatar'
import { SearchBox } from '@/components/SearchBox'
import { useDebounced } from '@/hooks/useDebounced'
import { approveMember, listRequests, rejectMember, type RequestRow } from '@/services/members'
import { translateError } from '@/lib/errors'
import { formatDateTime } from '@/lib/format'
import { cn } from '@/lib/cn'

const TABS = [
  { value: 'pending', label: 'Pendentes' },
  { value: 'approved', label: 'Aprovadas' },
  { value: 'rejected', label: 'Recusadas' },
  { value: null, label: 'Todas' },
] as const
const PAGE_SIZE = 15

export function RequestsPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const [status, setStatus] = useState<'pending' | 'approved' | 'rejected' | null>('pending')
  const [search, setSearch] = useState('')
  const [page, setPage] = useState(1)
  const [rejecting, setRejecting] = useState<RequestRow | null>(null)
  const [approving, setApproving] = useState<RequestRow | null>(null)
  const debounced = useDebounced(search)

  const query = useQuery({
    queryKey: ['admin', 'requests', status, debounced, page],
    queryFn: () => listRequests({ status, search: debounced, page, pageSize: PAGE_SIZE }),
    placeholderData: (prev) => prev,
  })

  const invalidate = () => qc.invalidateQueries({ queryKey: ['admin'] })
  const approve = useMutation({
    mutationFn: (r: RequestRow) => approveMember(r.user_id!),
    onSuccess: () => { toast.success('Cadastro aprovado. O integrante foi avisado.'); void invalidate() },
    onError: (e) => { toast.error(translateError(e)); void invalidate() },
  })
  const reject = useMutation({
    mutationFn: ({ r, reason }: { r: RequestRow; reason: string }) => rejectMember(r.user_id!, reason),
    onSuccess: () => { toast.success('Cadastro recusado. O motivo ficou visível ao usuário.'); void invalidate() },
    onError: (e) => { toast.error(translateError(e)); void invalidate() },
  })

  const statusBadge = (r: RequestRow) => (
    <Badge tone={r.status === 'approved' ? 'success' : r.status === 'rejected' ? 'danger' : 'warning'}>
      {r.status === 'approved' ? 'Aprovada' : r.status === 'rejected' ? 'Recusada' : 'Pendente'}
    </Badge>
  )
  const actions = (r: RequestRow) => r.status === 'pending' && (
    <div className="flex gap-2">
      <Button size="sm" icon={<Check className="h-4 w-4" aria-hidden />} onClick={() => setApproving(r)}>Aprovar</Button>
      <Button size="sm" variant="secondary" icon={<X className="h-4 w-4" aria-hidden />} onClick={() => setRejecting(r)}>Recusar</Button>
    </div>
  )
  const person = (r: RequestRow) => (
    <div className="flex items-center gap-3">
      <MemberAvatar name={r.full_name} path={r.avatar_path} />
      <div className="min-w-0">
        <p className="truncate font-medium text-text">{r.full_name}</p>
        <p className="truncate text-xs text-muted">{r.email}{r.city ? ` · ${r.city}` : ''}</p>
      </div>
    </div>
  )

  const columns: Column<RequestRow>[] = [
    { key: 'person', header: 'Pessoa', cell: person },
    { key: 'message', header: 'Mensagem', cell: (r) => <span className="line-clamp-2 max-w-xs text-muted">{r.message ?? '—'}</span> },
    { key: 'created', header: 'Recebida em', cell: (r) => <span className="tabular whitespace-nowrap">{formatDateTime(r.created_at!)}</span> },
    { key: 'status', header: 'Situação', cell: (r) => (
      <div>{statusBadge(r)}{r.status === 'rejected' && r.rejection_reason && <p className="mt-1 max-w-[16rem] text-xs text-muted">{r.rejection_reason}</p>}</div>
    ) },
    { key: 'actions', header: 'Ações', cell: (r) => actions(r) || <span className="text-xs text-muted">{r.reviewed_by_name ? `por ${r.reviewed_by_name}` : ''}</span> },
  ]

  return (
    <div>
      <PageHeader title="Solicitações" description="Analise os pedidos de entrada na comunidade. Cada decisão é registrada na auditoria e avisa a pessoa." />
      <div className="mb-4 flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
        <div role="tablist" aria-label="Situação" className="flex gap-1 overflow-x-auto">
          {TABS.map((t) => (
            <button key={t.label} role="tab" aria-selected={status === t.value} type="button"
              onClick={() => { setStatus(t.value); setPage(1) }}
              className={cn('min-h-touch whitespace-nowrap rounded-lg px-4 text-sm font-medium transition-colors',
                status === t.value ? 'bg-gold text-bg' : 'bg-surface-2 text-muted hover:text-text')}>
              {t.label}
            </button>
          ))}
        </div>
        <div className="md:w-80"><SearchBox value={search} onChange={(v) => { setSearch(v); setPage(1) }} /></div>
      </div>

      <DataTable
        caption="Solicitações de cadastro"
        columns={columns}
        rows={query.data?.rows}
        rowKey={(r) => r.request_id!}
        loading={query.isLoading}
        error={query.isError ? translateError(query.error) : null}
        onRetry={() => void query.refetch()}
        empty={{ title: status === 'pending' ? 'Nenhuma solicitação pendente' : 'Nenhuma solicitação encontrada', description: status === 'pending' ? 'Quando alguém pedir para participar, aparecerá aqui.' : 'Ajuste a busca ou o filtro.' }}
        pagination={{ page, pageSize: PAGE_SIZE, total: query.data?.total ?? 0, onPageChange: setPage }}
        mobileCard={(r) => (
          <div className="space-y-3">
            {person(r)}
            {r.message && <p className="text-sm text-muted">“{r.message}”</p>}
            <div className="flex items-center justify-between gap-2 text-xs text-muted">
              <span className="tabular">{formatDateTime(r.created_at!)}</span>{statusBadge(r)}
            </div>
            {r.status === 'rejected' && r.rejection_reason && <p className="text-xs text-muted">Motivo: {r.rejection_reason}</p>}
            {actions(r)}
          </div>
        )}
      />

      <ConfirmDialog
        open={Boolean(approving)}
        onClose={() => setApproving(null)}
        title="Aprovar cadastro?"
        description={approving && <>{approving.full_name} passará a ter acesso à área exclusiva dos integrantes.</>}
        confirmLabel="Aprovar"
        onConfirm={async () => { if (approving) await approve.mutateAsync(approving).catch(() => undefined) }}
      />
      <ConfirmDialog
        open={Boolean(rejecting)}
        onClose={() => setRejecting(null)}
        title="Recusar cadastro"
        description={rejecting && <>{rejecting.full_name} verá o motivo informado.</>}
        confirmLabel="Recusar"
        tone="danger"
        reason={{ label: 'Motivo da recusa' }}
        onConfirm={async (reason) => { if (rejecting) await reject.mutateAsync({ r: rejecting, reason }).catch(() => undefined) }}
      />
    </div>
  )
}
