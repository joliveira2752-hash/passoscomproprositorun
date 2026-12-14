import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Button, ConfirmDialog, DataTable, ErrorState, Modal, PageHeader, Select, Skeleton, useToast, type Column, type SortState } from '@/components/ui'
import { MemberAvatar } from '@/components/MemberAvatar'
import { SearchBox } from '@/components/SearchBox'
import { MembershipBadge, RoleBadge } from '@/components/StatusBadges'
import { useDebounced } from '@/hooks/useDebounced'
import { usePermissions } from '@/hooks/usePermissions'
import { useAuth } from '@/hooks/useAuth'
import { getMemberDetail, listMembers, reactivateMember, suspendMember, type MemberRow } from '@/services/members'
import { MEMBERSHIP_STATUSES, MEMBERSHIP_STATUS_LABELS, PERMISSION_LABELS, ROLES, ROLE_LABELS, ROLE_RANK, type MembershipStatus, type Role } from '@/lib/constants'
import { translateError } from '@/lib/errors'
import { formatDate, formatDateTime } from '@/lib/format'

const PAGE_SIZE = 15

export function MembersAdminPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const { profile } = useAuth()
  const { can, role: myRole } = usePermissions()
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<MembershipStatus | ''>('')
  const [role, setRole] = useState<Role | ''>('')
  const [sort, setSort] = useState<SortState>({ key: 'full_name', direction: 'asc' })
  const [page, setPage] = useState(1)
  const [detailId, setDetailId] = useState<string | null>(null)
  const [suspending, setSuspending] = useState<MemberRow | null>(null)
  const debounced = useDebounced(search)

  const query = useQuery({
    queryKey: ['admin', 'members', debounced, status, role, sort, page],
    queryFn: () => listMembers({ search: debounced, status: status || null, role: role || null, sort: sort.key, desc: sort.direction === 'desc', page, pageSize: PAGE_SIZE }),
    placeholderData: (prev) => prev,
  })
  const invalidate = () => qc.invalidateQueries({ queryKey: ['admin'] })

  const suspend = useMutation({
    mutationFn: ({ m, reason }: { m: MemberRow; reason: string }) => suspendMember(m.id!, reason),
    onSuccess: () => { toast.success('Integrante suspenso.'); void invalidate() },
    onError: (e) => { toast.error(translateError(e)); void invalidate() },
  })
  const reactivate = useMutation({
    mutationFn: (m: MemberRow) => reactivateMember(m.id!),
    onSuccess: () => { toast.success('Integrante reativado.'); void invalidate() },
    onError: (e) => toast.error(translateError(e)),
  })

  // O botão só aparece quando o banco permitiria (hierarquia); o banco decide de verdade.
  const canActOn = (m: MemberRow) =>
    can('members.manage') && m.id !== profile?.id && !!myRole && ROLE_RANK[m.role as Role] < ROLE_RANK[myRole]
  const actions = (m: MemberRow) => (
    <div className="flex gap-2">
      <Button size="sm" variant="secondary" onClick={() => setDetailId(m.id!)}>Detalhes</Button>
      {canActOn(m) && m.membership_status === 'approved' && <Button size="sm" variant="ghost" onClick={() => setSuspending(m)}>Suspender</Button>}
      {canActOn(m) && m.membership_status === 'suspended' && <Button size="sm" variant="outline" loading={reactivate.isPending} onClick={() => reactivate.mutate(m)}>Reativar</Button>}
    </div>
  )
  const person = (m: MemberRow) => (
    <div className="flex items-center gap-3">
      <MemberAvatar name={m.full_name} path={m.avatar_path} />
      <div className="min-w-0"><p className="truncate font-medium">{m.full_name}</p><p className="truncate text-xs text-muted">{m.email}</p></div>
    </div>
  )

  const columns: Column<MemberRow>[] = [
    { key: 'full_name', header: 'Integrante', sortable: true, cell: person },
    { key: 'city', header: 'Cidade', sortable: true, cell: (m) => m.city ?? '—' },
    { key: 'role', header: 'Papel', sortable: true, cell: (m) => <RoleBadge role={m.role!} /> },
    { key: 'status', header: 'Situação', cell: (m) => <MembershipBadge status={m.membership_status!} /> },
    { key: 'created_at', header: 'Cadastro', sortable: true, cell: (m) => <span className="tabular">{formatDate(m.created_at!)}</span> },
    { key: 'actions', header: 'Ações', cell: actions },
  ]

  return (
    <div>
      <PageHeader title="Integrantes" description="Todos os cadastros da comunidade. Suspender e reativar exige a permissão de gestão de integrantes." />
      <div className="mb-4 grid gap-3 md:grid-cols-[1fr_200px_200px]">
        <SearchBox value={search} onChange={(v) => { setSearch(v); setPage(1) }} />
        <Select label="Situação" value={status} onChange={(e) => { setStatus(e.target.value as MembershipStatus | ''); setPage(1) }} containerClassName="[&>label]:sr-only">
          <option value="">Todas as situações</option>
          {MEMBERSHIP_STATUSES.map((s) => <option key={s} value={s}>{MEMBERSHIP_STATUS_LABELS[s]}</option>)}
        </Select>
        <Select label="Papel" value={role} onChange={(e) => { setRole(e.target.value as Role | ''); setPage(1) }} containerClassName="[&>label]:sr-only">
          <option value="">Todos os papéis</option>
          {ROLES.map((r) => <option key={r} value={r}>{ROLE_LABELS[r]}</option>)}
        </Select>
      </div>

      <DataTable
        caption="Integrantes"
        columns={columns}
        rows={query.data?.rows}
        rowKey={(m) => m.id!}
        loading={query.isLoading}
        error={query.isError ? translateError(query.error) : null}
        onRetry={() => void query.refetch()}
        empty={{ title: 'Nenhum integrante encontrado', description: 'Ajuste a busca ou os filtros.' }}
        sort={sort}
        onSortChange={(s) => { setSort(s); setPage(1) }}
        pagination={{ page, pageSize: PAGE_SIZE, total: query.data?.total ?? 0, onPageChange: setPage }}
        mobileCard={(m) => (
          <div className="space-y-3">
            {person(m)}
            <div className="flex flex-wrap gap-2"><RoleBadge role={m.role!} /><MembershipBadge status={m.membership_status!} /></div>
            {actions(m)}
          </div>
        )}
      />

      <MemberDetailModal userId={detailId} onClose={() => setDetailId(null)} />
      <ConfirmDialog
        open={Boolean(suspending)}
        onClose={() => setSuspending(null)}
        title="Suspender integrante"
        description={suspending && <>{suspending.full_name} perderá o acesso à área exclusiva e verá o motivo.</>}
        confirmLabel="Suspender"
        tone="danger"
        reason={{ label: 'Motivo da suspensão' }}
        onConfirm={async (reason) => { if (suspending) await suspend.mutateAsync({ m: suspending, reason }).catch(() => undefined) }}
      />
    </div>
  )
}

function MemberDetailModal({ userId, onClose }: { userId: string | null; onClose: () => void }) {
  const { data, isLoading, error, refetch } = useQuery({
    queryKey: ['admin', 'member', userId],
    queryFn: () => getMemberDetail(userId!),
    enabled: Boolean(userId),
  })
  const p = data?.profile
  return (
    <Modal open={Boolean(userId)} onClose={onClose} title={p?.full_name ?? 'Integrante'} size="lg"
      footer={<Button variant="secondary" onClick={onClose}>Fechar</Button>}>
      {isLoading && <div className="space-y-2"><Skeleton className="h-6" /><Skeleton className="h-24" /></div>}
      {error && <ErrorState message={translateError(error)} onRetry={() => void refetch()} />}
      {p && data && (
        <div className="space-y-5 text-sm">
          <div className="flex flex-wrap gap-2"><RoleBadge role={p.role} /><MembershipBadge status={p.membership_status} /></div>
          <dl className="grid gap-x-6 gap-y-3 sm:grid-cols-2">
            {[['E-mail', p.email], ['Telefone', p.phone], ['Cidade', p.city], ['Cadastro', formatDateTime(p.created_at)],
              ['Aprovado em', p.approved_at ? formatDateTime(p.approved_at) : null]].map(([k, v]) => (
              <div key={k as string}><dt className="text-xs uppercase tracking-wider text-muted">{k}</dt><dd className="break-words">{v || '—'}</dd></div>
            ))}
          </dl>
          {p.bio && <div><p className="text-xs uppercase tracking-wider text-muted">Apresentação</p><p>{p.bio}</p></div>}
          {p.suspended_reason && <div className="rounded-lg border border-warning/30 bg-warning-soft p-3">Motivo da suspensão: {p.suspended_reason}</div>}
          {data.permissions.length > 0 && (
            <div><p className="mb-1 text-xs uppercase tracking-wider text-muted">Permissões</p>
              <ul className="list-disc space-y-0.5 pl-5">{data.permissions.map((x) => <li key={x}>{PERMISSION_LABELS[x]}</li>)}</ul></div>
          )}
          <div>
            <p className="mb-2 text-xs uppercase tracking-wider text-muted">Histórico de solicitações</p>
            <ul className="space-y-2">
              {data.requests.map((r) => (
                <li key={r.id} className="rounded-lg border border-border bg-surface-2 p-3">
                  <p>{r.status === 'approved' ? 'Aprovada' : r.status === 'rejected' ? 'Recusada' : 'Pendente'} · <span className="tabular text-muted">{formatDateTime(r.created_at)}</span></p>
                  {r.message && <p className="text-muted">“{r.message}”</p>}
                  {r.rejection_reason && <p className="text-muted">Motivo: {r.rejection_reason}</p>}
                  {r.reviewed_by_name && <p className="text-xs text-muted">Analisada por {r.reviewed_by_name}</p>}
                </li>
              ))}
            </ul>
          </div>
        </div>
      )}
    </Modal>
  )
}
