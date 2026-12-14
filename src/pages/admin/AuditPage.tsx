import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { ChevronDown } from 'lucide-react'
import { Badge, DataTable, Input, PageHeader, Select, type Column } from '@/components/ui'
import { getAuditFilterOptions, listAuditLogs, type AuditRow } from '@/services/audit'
import { useAuth } from '@/hooks/useAuth'
import { translateError } from '@/lib/errors'
import { formatDateTime } from '@/lib/format'

const PAGE_SIZE = 20

const ACTION_LABELS: Record<string, string> = {
  'member.approve': 'Aprovou cadastro', 'member.reject': 'Recusou cadastro', 'member.suspend': 'Suspendeu integrante',
  'member.reactivate': 'Reativou integrante', 'member.set_role': 'Alterou papel', 'permission.grant': 'Concedeu permissão',
  'permission.revoke': 'Revogou permissão', 'ownership.transfer': 'Transferiu a responsabilidade',
}
const label = (a: string) => ACTION_LABELS[a] ?? a

function Details({ row }: { row: AuditRow }) {
  const d = (row.details ?? {}) as Record<string, unknown>
  const { before, after, ...rest } = d
  return (
    <details className="group text-xs">
      <summary className="inline-flex min-h-touch cursor-pointer list-none items-center gap-1 text-gold md:min-h-0">
        Ver detalhes <ChevronDown className="h-3.5 w-3.5 transition-transform group-open:rotate-180" aria-hidden />
      </summary>
      <div className="mt-2 grid gap-2 sm:grid-cols-2">
        {before !== undefined && <pre className="overflow-x-auto rounded-lg border border-border bg-surface-2 p-2" aria-label="Antes">{'Antes\n' + JSON.stringify(before, null, 2)}</pre>}
        {after !== undefined && <pre className="overflow-x-auto rounded-lg border border-border bg-surface-2 p-2" aria-label="Depois">{'Depois\n' + JSON.stringify(after, null, 2)}</pre>}
      </div>
      {Object.keys(rest).length > 0 && <pre className="mt-2 overflow-x-auto rounded-lg border border-border bg-surface-2 p-2">{JSON.stringify(rest, null, 2)}</pre>}
    </details>
  )
}

/** Somente leitura. Owner vê tudo; admin vê só as próprias ações (o banco decide). */
export function AuditPage() {
  const { profile } = useAuth()
  const isOwner = profile?.role === 'owner'
  const [actor, setActor] = useState('')
  const [action, setAction] = useState('')
  const [entity, setEntity] = useState('')
  const [from, setFrom] = useState('')
  const [to, setTo] = useState('')
  const [page, setPage] = useState(1)
  const reset = <T,>(set: (v: T) => void) => (v: T) => { set(v); setPage(1) }

  const options = useQuery({ queryKey: ['admin', 'audit-options'], queryFn: getAuditFilterOptions })
  const query = useQuery({
    queryKey: ['admin', 'audit', actor, action, entity, from, to, page],
    queryFn: () => listAuditLogs({ actor: actor || null, action: action || null, entityType: entity || null, from: from || null, to: to || null, page, pageSize: PAGE_SIZE }),
    placeholderData: (prev) => prev,
  })

  const who = (r: AuditRow) => r.actor_name ?? 'Conta removida'
  const columns: Column<AuditRow>[] = [
    { key: 'when', header: 'Quando', cell: (r) => <span className="tabular whitespace-nowrap">{formatDateTime(r.created_at!)}</span> },
    { key: 'who', header: 'Quem', cell: who },
    { key: 'action', header: 'Ação', cell: (r) => <Badge tone="gold">{label(r.action!)}</Badge> },
    { key: 'entity', header: 'Alvo', cell: (r) => r.entity_name ?? r.entity_type },
    { key: 'details', header: 'Detalhes', cell: (r) => <Details row={r} /> },
  ]

  return (
    <div>
      <PageHeader title="Auditoria"
        description={isOwner ? 'Todas as ações administrativas. Registros não podem ser alterados nem apagados.' : 'Suas ações administrativas. A auditoria completa é visível apenas ao responsável (owner).'} />
      <div className="mb-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-5">
        {isOwner && (
          <Select label="Pessoa" value={actor} onChange={(e) => reset(setActor)(e.target.value)}>
            <option value="">Todas</option>
            {options.data?.actors.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}
          </Select>
        )}
        <Select label="Ação" value={action} onChange={(e) => reset(setAction)(e.target.value)}>
          <option value="">Todas</option>
          {options.data?.actions.map((a) => <option key={a} value={a}>{label(a)}</option>)}
        </Select>
        <Select label="Entidade" value={entity} onChange={(e) => reset(setEntity)(e.target.value)}>
          <option value="">Todas</option>
          {options.data?.entity_types.map((a) => <option key={a} value={a}>{a}</option>)}
        </Select>
        <Input label="De" type="date" value={from} onChange={(e) => reset(setFrom)(e.target.value)} />
        <Input label="Até" type="date" value={to} onChange={(e) => reset(setTo)(e.target.value)} />
      </div>
      <DataTable
        caption="Registros de auditoria"
        columns={columns}
        rows={query.data?.rows}
        rowKey={(r) => r.id!}
        loading={query.isLoading}
        error={query.isError ? translateError(query.error) : null}
        onRetry={() => void query.refetch()}
        empty={{ title: 'Nenhum registro encontrado', description: 'As ações administrativas aparecerão aqui.' }}
        pagination={{ page, pageSize: PAGE_SIZE, total: query.data?.total ?? 0, onPageChange: setPage }}
        mobileCard={(r) => (
          <div className="space-y-2">
            <div className="flex items-center justify-between gap-2"><Badge tone="gold">{label(r.action!)}</Badge><span className="tabular text-xs text-muted">{formatDateTime(r.created_at!)}</span></div>
            <p className="text-sm">{who(r)}{r.entity_name ? <span className="text-muted"> → {r.entity_name}</span> : null}</p>
            <Details row={r} />
          </div>
        )}
      />
    </div>
  )
}
