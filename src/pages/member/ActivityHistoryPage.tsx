import { useEffect, useMemo, useState } from 'react'
import { useForm, type Resolver } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Pencil, Trash2 } from 'lucide-react'
import { Badge, Button, ButtonLink, Card, ConfirmDialog, EmptyState, ErrorState, Modal, PageHeader, Skeleton, useToast } from '@/components/ui'
import { ActivityFields } from '@/components/ActivityFields'
import { ActivityPhotoButton } from '@/components/ActivityPhotoButton'
import { Pager } from '@/components/Pager'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { useAuth } from '@/hooks/useAuth'
import { ACTIVITY_TYPE_LABELS, REVIEW_STATUS_LABELS, type ActivityType, type ReviewStatus } from '@/lib/constants'
import { formatDateOnly, formatDuration, formatKm, formatPace, parseDecimal, toDurationSeconds } from '@/lib/format'
import { translateError } from '@/lib/errors'
import { createActivitySchema, type ActivityFormInput, type ActivityFormValues } from '@/lib/schemas'
import { deleteMyActivity, getBackdateLimit, listEventOptions, listMyActivities, updateMyActivity, type ActivityRow } from '@/services/activities'

const PAGE_SIZE = 10
type Filter = ReviewStatus | 'all'
const TONE = { pending: 'warning', approved: 'success', rejected: 'danger' } as const

function splitDuration(total: number) {
  return { hours: String(Math.floor(total / 3600) || ''), minutes: String(Math.floor((total % 3600) / 60) || ''), seconds: String(total % 60 || '') }
}

function EditModal({ activity, onClose }: { activity: ActivityRow | null; onClose: () => void }) {
  const qc = useQueryClient()
  const toast = useToast()
  const { data: limitDays = 60 } = useQuery({ queryKey: ['backdate-limit'], queryFn: getBackdateLimit, staleTime: 5 * 60_000 })
  const { data: events = [] } = useQuery({ queryKey: ['event-options'], queryFn: listEventOptions, staleTime: 60_000 })
  const schema = useMemo(() => createActivitySchema(limitDays), [limitDays])
  const { register, handleSubmit, watch, reset, formState: { errors } } = useForm<ActivityFormInput, unknown, ActivityFormValues>({
    resolver: zodResolver(schema) as unknown as Resolver<ActivityFormInput, unknown, ActivityFormValues>,
  })
  useEffect(() => {
    if (!activity) return
    reset({
      activityDate: activity.activity_date, distance: String(activity.distance_km).replace('.', ','),
      ...splitDuration(activity.duration_seconds), activityType: activity.activity_type as ActivityType,
      eventId: activity.event_id ?? '', notes: activity.notes ?? '', memberId: '', approveNow: false,
    })
  }, [activity, reset])

  const save = useMutation({
    mutationFn: (v: ActivityFormValues) => updateMyActivity(activity!.id, {
      activity_date: v.activityDate, distance_km: parseDecimal(v.distance)!,
      duration_seconds: toDurationSeconds(v.hours, v.minutes, v.seconds), activity_type: v.activityType,
      event_id: v.eventId || null, notes: v.notes || null,
    }),
    onSuccess: () => {
      toast.success('Atividade atualizada.')
      void qc.invalidateQueries({ queryKey: ['my-activities'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] })
      onClose()
    },
    onError: (e) => toast.error(translateError(e)),
  })

  return (
    <Modal open={Boolean(activity)} onClose={onClose} title="Editar atividade" description="Só atividades pendentes podem ser editadas."
      footer={<><Button variant="ghost" onClick={onClose}>Cancelar</Button><Button type="submit" form="edit-activity" loading={save.isPending}>Salvar</Button></>}>
      <form id="edit-activity" onSubmit={handleSubmit((v) => save.mutate(v))} noValidate>
        <ActivityFields register={register} watch={watch} errors={errors} events={events} limitDays={limitDays} />
      </form>
    </Modal>
  )
}

export function ActivityHistoryPage() {
  const { profile } = useAuth()
  const qc = useQueryClient()
  const toast = useToast()
  const [filter, setFilter] = useState<Filter>('all')
  const [page, setPage] = useState(1)
  const [editing, setEditing] = useState<ActivityRow | null>(null)
  const [deleting, setDeleting] = useState<ActivityRow | null>(null)

  const q = useQuery({
    queryKey: ['my-activities', profile?.id, filter, page],
    queryFn: () => listMyActivities({ userId: profile!.id, status: filter === 'all' ? null : filter, page, pageSize: PAGE_SIZE }),
    enabled: Boolean(profile), placeholderData: (p) => p,
  })

  async function remove() {
    if (!deleting) return
    try {
      await deleteMyActivity(deleting.id)
      toast.success('Atividade excluída.')
      void qc.invalidateQueries({ queryKey: ['my-activities'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] })
    } catch (e) { toast.error(translateError(e)) }
  }

  return (
    <div className="max-w-3xl">
      <PageHeader title="Histórico" description="Suas atividades e o status de cada uma."
        actions={<ButtonLink to="/app/registrar">Registrar corrida</ButtonLink>} />
      <SegmentedTabs label="Filtrar por status" value={filter} onChange={(v) => { setFilter(v); setPage(1) }}
        options={[{ value: 'all', label: 'Todas' }, { value: 'pending', label: 'Pendentes' }, { value: 'approved', label: 'Aprovadas' }, { value: 'rejected', label: 'Rejeitadas' }]} />

      <div className="mt-4 space-y-3">
        {q.isLoading && [0, 1, 2].map((i) => <Skeleton key={i} className="h-28" />)}
        {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
        {q.data?.rows.length === 0 && (
          <EmptyState title={filter === 'all' ? 'Você ainda não registrou atividades' : 'Nenhuma atividade neste filtro'}
            description="Registre sua primeira corrida para começar a pontuar."
            action={<ButtonLink to="/app/registrar">Registrar corrida</ButtonLink>} />
        )}
        {q.data?.rows.map((a) => (
          <Card key={a.id}>
            <div className="flex flex-wrap items-start justify-between gap-2">
              <div>
                <p className="tabular font-display text-2xl font-semibold">{formatKm(a.distance_km)}</p>
                <p className="text-sm text-muted">{formatDateOnly(a.activity_date)} · {ACTIVITY_TYPE_LABELS[a.activity_type as ActivityType]}</p>
              </div>
              <div className="flex flex-wrap gap-1.5">
                <Badge tone={TONE[a.status as ReviewStatus]}>{REVIEW_STATUS_LABELS[a.status as ReviewStatus]}</Badge>
                {a.source === 'organizer' && <Badge>Lançada pela organização</Badge>}
              </div>
            </div>
            <dl className="tabular mt-3 grid grid-cols-2 gap-3 text-sm">
              <div><dt className="text-muted">Tempo</dt><dd>{formatDuration(a.duration_seconds)}</dd></div>
              <div><dt className="text-muted">Ritmo</dt><dd>{formatPace(a.pace_seconds_per_km)}</dd></div>
            </dl>
            {a.notes && <p className="mt-2 text-sm text-muted">{a.notes}</p>}
            {a.status === 'rejected' && a.rejection_reason && (
              <p className="mt-3 rounded-lg border border-danger/30 bg-danger-soft px-3 py-2 text-sm text-danger">Motivo: {a.rejection_reason}</p>
            )}
            <div className="mt-3 flex flex-wrap items-center gap-1">
              {a.image_path && <ActivityPhotoButton path={a.image_path} />}
              {a.status === 'pending' && (
                <>
                  <Button variant="ghost" size="sm" icon={<Pencil className="h-4 w-4" aria-hidden />} onClick={() => setEditing(a)}>Editar</Button>
                  <Button variant="ghost" size="sm" icon={<Trash2 className="h-4 w-4" aria-hidden />} onClick={() => setDeleting(a)}>Excluir</Button>
                </>
              )}
            </div>
          </Card>
        ))}
        <Pager page={page} pageSize={PAGE_SIZE} total={q.data?.total ?? 0} onChange={setPage} />
      </div>

      <EditModal activity={editing} onClose={() => setEditing(null)} />
      <ConfirmDialog open={Boolean(deleting)} onClose={() => setDeleting(null)} tone="danger" title="Excluir atividade?"
        description="Essa ação não pode ser desfeita." confirmLabel="Excluir" onConfirm={remove} />
    </div>
  )
}
