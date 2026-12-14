import { useEffect, useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Check, Pencil, X } from 'lucide-react'
import { Badge, Button, ButtonLink, ConfirmDialog, DataTable, Input, Modal, PageHeader, Select, Skeleton, Textarea, useToast, type Column, type SortState } from '@/components/ui'
import { ActivityPhotoButton } from '@/components/ActivityPhotoButton'
import { MemberAvatar } from '@/components/MemberAvatar'
import { SearchBox } from '@/components/SearchBox'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { useDebounced } from '@/hooks/useDebounced'
import { usePermissions } from '@/hooks/usePermissions'
import { ACTIVITY_TYPES, ACTIVITY_TYPE_LABELS, REVIEW_STATUS_LABELS, type ActivityType, type ReviewStatus } from '@/lib/constants'
import { formatDateOnly, formatDateTime, formatDuration, formatKm, formatPace, parseDecimal, toDurationSeconds } from '@/lib/format'
import { translateError } from '@/lib/errors'
import {
  bulkReviewActivities, correctActivity, getActivityRevisions, listAdminActivities, reviewActivity, type AdminActivityRow,
} from '@/services/activities'

const PAGE_SIZE = 15
const TONE = { pending: 'warning', approved: 'success', rejected: 'danger' } as const
type Filter = ReviewStatus | 'all'
type Decision = { ids: string[]; approve: boolean }

const FIELD_LABELS: Record<string, string> = {
  activity_date: 'Data', distance_km: 'Distância (km)', duration_seconds: 'Duração (s)', activity_type: 'Tipo', notes: 'Observações',
}

function CorrectModal({ row, onClose, onDone }: { row: AdminActivityRow | null; onClose: () => void; onDone: () => void }) {
  const toast = useToast()
  const [date, setDate] = useState('')
  const [km, setKm] = useState('')
  const [h, setH] = useState(''); const [m, setM] = useState(''); const [s, setS] = useState('')
  const [type, setType] = useState<ActivityType>('run')
  const [reason, setReason] = useState('')
  const [err, setErr] = useState('')
  useEffect(() => {
    if (!row) return
    const d = row.duration_seconds ?? 0
    setDate(row.activity_date ?? ''); setKm(String(row.distance_km ?? '').replace('.', ','))
    setH(String(Math.floor(d / 3600) || '')); setM(String(Math.floor((d % 3600) / 60) || '')); setS(String(d % 60 || ''))
    setType((row.activity_type as ActivityType) ?? 'run'); setReason(''); setErr('')
  }, [row])

  const revisions = useQuery({ queryKey: ['admin', 'revisions', row?.id], queryFn: () => getActivityRevisions(row!.id!), enabled: Boolean(row && (row.revisions ?? 0) > 0) })

  const save = useMutation({
    mutationFn: () => {
      const distance = parseDecimal(km)
      if (distance === null) throw new Error('Informe uma distância válida, ex.: 5,2.')
      const duration = toDurationSeconds(Number(h) || 0, Number(m) || 0, Number(s) || 0)
      return correctActivity({
        activityId: row!.id!, reason: reason.trim(), activityDate: date, distanceKm: distance, durationSeconds: duration, activityType: type,
      })
    },
    onSuccess: () => { toast.success('Atividade corrigida. O histórico foi guardado.'); onDone(); onClose() },
    onError: (e) => setErr(translateError(e)),
  })

  return (
    <Modal open={Boolean(row)} onClose={onClose} title="Corrigir atividade" size="lg"
      description={row ? `${row.member_name} — o valor anterior fica salvo no histórico de revisões.` : undefined}
      footer={<><Button variant="ghost" onClick={onClose}>Cancelar</Button>
        <Button loading={save.isPending} disabled={reason.trim().length < 3} onClick={() => { setErr(''); save.mutate() }}>Salvar correção</Button></>}>
      <div className="space-y-3">
        <div className="grid grid-cols-2 gap-3">
          <Input label="Data" type="date" value={date} onChange={(e) => setDate(e.target.value)} />
          <Input label="Distância (km)" inputMode="decimal" value={km} onChange={(e) => setKm(e.target.value)} />
        </div>
        <div className="grid grid-cols-3 gap-3">
          <Input label="Horas" inputMode="numeric" value={h} onChange={(e) => setH(e.target.value)} />
          <Input label="Minutos" inputMode="numeric" value={m} onChange={(e) => setM(e.target.value)} />
          <Input label="Segundos" inputMode="numeric" value={s} onChange={(e) => setS(e.target.value)} />
        </div>
        <Select label="Tipo" value={type} onChange={(e) => setType(e.target.value as ActivityType)}>
          {ACTIVITY_TYPES.filter((t) => t !== 'event' || row?.activity_type === 'event').map((t) => <option key={t} value={t}>{ACTIVITY_TYPE_LABELS[t]}</option>)}
        </Select>
        <Textarea label="Motivo da correção" required rows={2} maxLength={500} value={reason} onChange={(e) => setReason(e.target.value)} />
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
        {(row?.revisions ?? 0) > 0 && (
          <div>
            <p className="mb-2 text-sm font-medium">Correções anteriores</p>
            {revisions.isLoading ? <Skeleton className="h-12" /> : (
              <ul className="space-y-2 text-sm">
                {revisions.data?.map((r) => (
                  <li key={r.id} className="rounded-lg border border-border bg-surface-2 p-3">
                    <p className="text-muted">{formatDateTime(r.changed_at!)} · {r.changed_by_name}</p>
                    <p>Motivo: {r.reason}</p>
                    <ul className="tabular mt-1 text-muted">
                      {Object.keys((r.new_values as Record<string, unknown>) ?? {}).map((k) => (
                        <li key={k}>{FIELD_LABELS[k] ?? k}: {String((r.previous_values as Record<string, unknown>)?.[k] ?? '—')} → {String((r.new_values as Record<string, unknown>)[k])}</li>
                      ))}
                    </ul>
                  </li>
                ))}
              </ul>
            )}
          </div>
        )}
      </div>
    </Modal>
  )
}

export function ActivitiesAdminPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const { can } = usePermissions()
  const canReview = can('activities.review')
  const [status, setStatus] = useState<Filter>(canReview ? 'pending' : 'all')
  const [search, setSearch] = useState('')
  const [from, setFrom] = useState('')
  const [to, setTo] = useState('')
  const [sort, setSort] = useState<SortState>({ key: 'created_at', direction: 'desc' })
  const [page, setPage] = useState(1)
  const [selected, setSelected] = useState<Set<string>>(new Set())
  const [decision, setDecision] = useState<Decision | null>(null)
  const [correcting, setCorrecting] = useState<AdminActivityRow | null>(null)
  const debounced = useDebounced(search)

  useEffect(() => { setSelected(new Set()) }, [status, debounced, from, to, page])

  const q = useQuery({
    queryKey: ['admin', 'activities', status, debounced, from, to, sort, page],
    queryFn: () => listAdminActivities({ status: status === 'all' ? null : status, search: debounced, from, to, sort: sort.key, desc: sort.direction === 'desc', page, pageSize: PAGE_SIZE }),
    placeholderData: (p) => p,
  })
  const invalidate = () => {
    void qc.invalidateQueries({ queryKey: ['admin'] }); void qc.invalidateQueries({ queryKey: ['ranking'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] })
  }

  async function decide(reason: string) {
    if (!decision) return
    try {
      if (decision.ids.length === 1) await reviewActivity(decision.ids[0]!, decision.approve, reason || undefined)
      else await bulkReviewActivities(decision.ids, decision.approve, reason || undefined)
      toast.success(decision.approve ? 'Atividades aprovadas.' : 'Atividades rejeitadas.')
      setSelected(new Set()); invalidate()
    } catch (e) { toast.error(translateError(e)); invalidate(); throw e }
  }

  const rows = q.data?.rows
  const pendingOnPage = (rows ?? []).filter((r) => r.status === 'pending')
  const allSelected = pendingOnPage.length > 0 && pendingOnPage.every((r) => selected.has(r.id!))
  const toggle = (id: string) => setSelected((s) => { const n = new Set(s); if (n.has(id)) n.delete(id); else n.add(id); return n })

  const who = (r: AdminActivityRow) => (
    <div className="flex items-center gap-3"><MemberAvatar name={r.member_name} path={r.member_avatar_path} size="sm" />
      <div className="min-w-0"><p className="truncate font-medium">{r.member_name}</p>
        {r.source === 'organizer' && <p className="text-xs text-muted">Lançada por {r.created_by_name}</p>}</div></div>
  )
  const state = (r: AdminActivityRow) => (
    <div className="flex flex-wrap gap-1"><Badge tone={TONE[r.status as ReviewStatus]}>{REVIEW_STATUS_LABELS[r.status as ReviewStatus]}</Badge>
      {(r.revisions ?? 0) > 0 && <Badge tone="gold">Corrigida</Badge>}</div>
  )
  const actions = (r: AdminActivityRow) => (
    <div className="flex flex-wrap gap-1">
      {canReview && r.status === 'pending' && (
        <>
          <Button size="sm" variant="outline" icon={<Check className="h-4 w-4" aria-hidden />} onClick={() => setDecision({ ids: [r.id!], approve: true })}>Aprovar</Button>
          <Button size="sm" variant="ghost" icon={<X className="h-4 w-4" aria-hidden />} onClick={() => setDecision({ ids: [r.id!], approve: false })}>Rejeitar</Button>
        </>
      )}
      {canReview && r.status === 'approved' && <Button size="sm" variant="ghost" icon={<Pencil className="h-4 w-4" aria-hidden />} onClick={() => setCorrecting(r)}>Corrigir</Button>}
      {r.image_path && <ActivityPhotoButton path={r.image_path} />}
    </div>
  )

  const columns: Column<AdminActivityRow>[] = [
    ...(canReview ? [{
      key: 'select',
      header: <input type="checkbox" aria-label="Selecionar pendentes da página" checked={allSelected} disabled={pendingOnPage.length === 0}
        onChange={() => setSelected(allSelected ? new Set() : new Set(pendingOnPage.map((r) => r.id!)))} className="h-5 w-5 accent-gold" />,
      cell: (r: AdminActivityRow) => r.status === 'pending'
        ? <input type="checkbox" aria-label={`Selecionar atividade de ${r.member_name}`} checked={selected.has(r.id!)} onChange={() => toggle(r.id!)} className="h-5 w-5 accent-gold" /> : null,
    }] : []),
    { key: 'member_name', header: 'Integrante', sortable: true, cell: who },
    { key: 'activity_date', header: 'Data', sortable: true, cell: (r) => formatDateOnly(r.activity_date!) },
    { key: 'distance_km', header: 'Distância', sortable: true, cell: (r) => <span className="tabular">{formatKm(r.distance_km!)}</span> },
    { key: 'time', header: 'Tempo / ritmo', cell: (r) => <span className="tabular">{formatDuration(r.duration_seconds!)} · {formatPace(r.pace_seconds_per_km)}</span> },
    { key: 'status', header: 'Situação', cell: (r) => <div>{state(r)}{r.status === 'rejected' && r.rejection_reason && <p className="mt-1 max-w-[220px] text-xs text-muted">{r.rejection_reason}</p>}</div> },
    { key: 'actions', header: '', cell: actions },
  ]

  return (
    <div>
      <PageHeader title="Atividades e aprovações" description="Aprove, rejeite ou corrija atividades. Só aprovadas entram no ranking."
        actions={can('activities.register_for_others') ? <ButtonLink to="/app/registrar" variant="secondary">Registrar para outro integrante</ButtonLink> : undefined} />
      <div className="space-y-3">
        <SegmentedTabs label="Situação" value={status} onChange={(v) => { setStatus(v); setPage(1) }}
          options={[{ value: 'pending', label: 'Pendentes' }, { value: 'approved', label: 'Aprovadas' }, { value: 'rejected', label: 'Rejeitadas' }, { value: 'all', label: 'Todas' }]} />
        <div className="grid gap-3 md:grid-cols-[1fr_auto_auto]">
          <SearchBox value={search} onChange={(v) => { setSearch(v); setPage(1) }} placeholder="Buscar integrante pelo nome" />
          <Input label="De" type="date" value={from} onChange={(e) => { setFrom(e.target.value); setPage(1) }} containerClassName="md:w-44" />
          <Input label="Até" type="date" value={to} onChange={(e) => { setTo(e.target.value); setPage(1) }} containerClassName="md:w-44" />
        </div>
        {canReview && selected.size > 0 && (
          <div className="sticky top-0 z-10 flex flex-wrap items-center gap-2 rounded-lg border border-gold/40 bg-surface p-3">
            <span className="text-sm">{selected.size} selecionada(s)</span>
            <Button size="sm" onClick={() => setDecision({ ids: [...selected], approve: true })}>Aprovar selecionadas</Button>
            <Button size="sm" variant="secondary" onClick={() => setDecision({ ids: [...selected], approve: false })}>Rejeitar selecionadas</Button>
          </div>
        )}
        <DataTable
          caption="Atividades" columns={columns} rows={rows} rowKey={(r) => r.id!} loading={q.isLoading}
          error={q.isError ? translateError(q.error) : null} onRetry={() => q.refetch()}
          empty={{ title: status === 'pending' ? 'Nenhuma atividade pendente' : 'Nenhuma atividade encontrada' }}
          sort={sort} onSortChange={(s) => { setSort(s); setPage(1) }}
          pagination={{ page, pageSize: PAGE_SIZE, total: q.data?.total ?? 0, onPageChange: setPage }}
          mobileCard={(r) => (
            <div className="space-y-2">
              <div className="flex items-start justify-between gap-2">
                {canReview && r.status === 'pending' && <input type="checkbox" aria-label={`Selecionar atividade de ${r.member_name}`} checked={selected.has(r.id!)} onChange={() => toggle(r.id!)} className="mt-1 h-5 w-5 accent-gold" />}
                <div className="min-w-0 flex-1">{who(r)}</div>{state(r)}
              </div>
              <p className="tabular text-sm">{formatDateOnly(r.activity_date!)} · {formatKm(r.distance_km!)} · {formatDuration(r.duration_seconds!)} · {formatPace(r.pace_seconds_per_km)}</p>
              {r.rejection_reason && <p className="text-sm text-muted">Motivo: {r.rejection_reason}</p>}
              {actions(r)}
            </div>
          )}
        />
      </div>

      <ConfirmDialog open={Boolean(decision)} onClose={() => setDecision(null)}
        tone={decision?.approve ? 'primary' : 'danger'}
        title={decision?.approve ? `Aprovar ${decision.ids.length} atividade(s)?` : `Rejeitar ${decision?.ids.length ?? 0} atividade(s)?`}
        description={decision?.approve ? 'Elas passam a contar no ranking e o integrante é avisado.' : 'O integrante verá o motivo.'}
        confirmLabel={decision?.approve ? 'Aprovar' : 'Rejeitar'}
        reason={decision?.approve ? undefined : { label: 'Motivo da rejeição', minLength: 3, maxLength: 500 }}
        onConfirm={decide} />
      <CorrectModal row={correcting} onClose={() => setCorrecting(null)} onDone={invalidate} />
    </div>
  )
}
