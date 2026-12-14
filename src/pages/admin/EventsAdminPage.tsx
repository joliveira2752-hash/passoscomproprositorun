import { useEffect, useMemo, useState } from 'react'
import { useForm, type Resolver } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { Badge, Button, Card, ConfirmDialog, EmptyState, ErrorState, Input, Modal, PageHeader, Select, Skeleton, Textarea, useToast } from '@/components/ui'
import { EventDetails, EventStatusBadges, eventWhen } from '@/components/EventBits'
import { MemberAvatar } from '@/components/MemberAvatar'
import { Pager } from '@/components/Pager'
import { SearchBox } from '@/components/SearchBox'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { useAuth } from '@/hooks/useAuth'
import { useDebounced } from '@/hooks/useDebounced'
import { usePermissions } from '@/hooks/usePermissions'
import { EVENT_TYPES, EVENT_TYPE_LABELS } from '@/lib/constants'
import { translateError } from '@/lib/errors'
import { isoToLocalInput } from '@/lib/format'
import { eventSchema, type EventFormValues } from '@/lib/schemas'
import {
  cancelEvent, completeEvent, createEvent, getEventAttendees, getEventRoster, listEvents, markAllConfirmedPresent, markAttendance, updateEvent,
  type EventRow, type EventScope,
} from '@/services/events'

const PAGE_SIZE = 10
const EMPTY: EventFormValues = {
  title: '', description: '', instructions: '', startsAt: '', endsAt: '', location: '', address: '', latitude: '', longitude: '',
  plannedDistance: '', eventType: 'group_training', capacity: '', visibility: 'members',
}

function fromRow(e: EventRow): EventFormValues {
  return {
    title: e.title ?? '', description: e.description ?? '', instructions: e.instructions ?? '',
    startsAt: isoToLocalInput(e.starts_at!), endsAt: e.ends_at ? isoToLocalInput(e.ends_at) : '',
    location: e.location ?? '', address: e.address ?? '',
    latitude: e.latitude != null ? String(e.latitude).replace('.', ',') : '', longitude: e.longitude != null ? String(e.longitude).replace('.', ',') : '',
    plannedDistance: e.planned_distance_km != null ? String(e.planned_distance_km).replace('.', ',') : '',
    eventType: e.event_type as EventFormValues['eventType'], capacity: e.capacity != null ? String(e.capacity) : '', visibility: e.visibility as EventFormValues['visibility'],
  }
}

function EventForm({ open, editing, onClose, onDone }: { open: boolean; editing: EventRow | null; onClose: () => void; onDone: () => void }) {
  const toast = useToast()
  const { profile } = useAuth()
  const { register, handleSubmit, reset, formState: { errors } } = useForm<EventFormValues>({
    resolver: zodResolver(eventSchema) as unknown as Resolver<EventFormValues>, defaultValues: EMPTY,
  })
  useEffect(() => { if (open) reset(editing ? fromRow(editing) : EMPTY) }, [open, editing, reset])
  const save = useMutation({
    mutationFn: (v: EventFormValues) => (editing ? updateEvent(editing.id!, v) : createEvent(v, profile!.id)),
    onSuccess: () => { toast.success(editing ? 'Evento atualizado. Os confirmados foram avisados se houve mudança de data ou local.' : 'Evento criado.'); onDone(); onClose() },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open={open} onClose={onClose} title={editing ? 'Editar evento' : 'Novo evento'} size="lg"
      footer={<><Button variant="ghost" onClick={onClose}>Fechar</Button><Button type="submit" form="event-form" loading={save.isPending}>Salvar</Button></>}>
      <form id="event-form" onSubmit={handleSubmit((v) => save.mutate(v))} noValidate className="space-y-3">
        <Input label="Nome" required error={errors.title?.message} {...register('title')} />
        <div className="grid gap-3 sm:grid-cols-2">
          <Input label="Início" type="datetime-local" required error={errors.startsAt?.message} {...register('startsAt')} />
          <Input label="Término previsto" type="datetime-local" error={errors.endsAt?.message} {...register('endsAt')} />
        </div>
        <Input label="Local" required error={errors.location?.message} {...register('location')} />
        <Input label="Endereço" error={errors.address?.message} {...register('address')} />
        <div className="grid grid-cols-2 gap-3">
          <Input label="Latitude (opcional)" inputMode="decimal" placeholder="-12,5430" error={errors.latitude?.message} {...register('latitude')} />
          <Input label="Longitude (opcional)" inputMode="decimal" placeholder="-55,7210" error={errors.longitude?.message} {...register('longitude')} />
        </div>
        <div className="grid gap-3 sm:grid-cols-2">
          <Select label="Tipo de encontro" error={errors.eventType?.message} {...register('eventType')}>
            {EVENT_TYPES.map((t) => <option key={t} value={t}>{EVENT_TYPE_LABELS[t]}</option>)}
          </Select>
          <Select label="Visibilidade" {...register('visibility')}>
            <option value="members">Somente integrantes</option><option value="public">Público</option>
          </Select>
          <Input label="Distância prevista (km)" inputMode="decimal" error={errors.plannedDistance?.message} {...register('plannedDistance')} />
          <Input label="Limite de participantes" inputMode="numeric" hint="Em branco = sem limite" error={errors.capacity?.message} {...register('capacity')} />
        </div>
        <Textarea label="Descrição" rows={3} error={errors.description?.message} {...register('description')} />
        <Textarea label="Orientações (o que levar, ponto de encontro)" rows={2} error={errors.instructions?.message} {...register('instructions')} />
      </form>
    </Modal>
  )
}

function Confirmed({ event, onClose }: { event: EventRow | null; onClose: () => void }) {
  const q = useQuery({ queryKey: ['event-attendees', event?.id], queryFn: () => getEventAttendees(event!.id!), enabled: Boolean(event) })
  return (
    <Modal open={Boolean(event)} onClose={onClose} title="Quem confirmou" description={event?.title}>
      {q.isLoading ? <Skeleton className="h-24" /> : q.error ? <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} /> : q.data?.length === 0 ? <p className="text-muted">Ninguém confirmou ainda.</p> : (
        <ul className="space-y-2">{q.data?.map((a) => (
          <li key={a.id} className="flex items-center gap-3"><MemberAvatar name={a.full_name} path={a.avatar_path} size="sm" />{a.full_name}</li>
        ))}</ul>
      )}
    </Modal>
  )
}

function Roster({ event, onClose }: { event: EventRow | null; onClose: () => void }) {
  const toast = useToast()
  const qc = useQueryClient()
  const [search, setSearch] = useState('')
  const debounced = useDebounced(search)
  useEffect(() => { setSearch('') }, [event?.id])
  const key = ['admin', 'roster', event?.id, debounced]
  const q = useQuery({ queryKey: key, queryFn: () => getEventRoster(event!.id!, debounced), enabled: Boolean(event) })
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['admin', 'roster'] }); void qc.invalidateQueries({ queryKey: ['ranking'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] }) }
  const mark = useMutation({
    mutationFn: ({ id, status }: { id: string; status: 'present' | 'absent' | 'unmarked' }) => markAttendance(event!.id!, id, status),
    onSuccess: refresh, onError: (e) => toast.error(translateError(e)),
  })
  const all = useMutation({
    mutationFn: () => markAllConfirmedPresent(event!.id!),
    onSuccess: (n) => { toast.success(n ? `${n} presença(s) registrada(s).` : 'Todos os confirmados já estavam marcados.'); refresh() },
    onError: (e) => toast.error(translateError(e)),
  })
  const rows = q.data ?? []
  const present = rows.filter((r) => r.attendance_status === 'present').length
  return (
    <Modal open={Boolean(event)} onClose={onClose} title="Lista de chamada" size="lg" description={event ? `${event.title} — ${present} presente(s)` : undefined}
      footer={<Button variant="secondary" loading={all.isPending} onClick={() => all.mutate()}>Marcar todos os confirmados</Button>}>
      <SearchBox value={search} onChange={setSearch} placeholder="Buscar integrante pelo nome" />
      <p className="mt-1 text-xs text-muted">A busca também encontra quem não confirmou — você pode marcá-lo como presente.</p>
      <ul className="mt-3 divide-y divide-border">
        {q.isLoading && <li><Skeleton className="h-14" /></li>}
        {q.data && rows.length === 0 && <li className="py-4 text-muted">Ninguém confirmou ainda. Use a busca para marcar presença.</li>}
        {rows.map((r) => (
          <li key={r.member_id} className="flex items-center gap-3 py-2">
            <MemberAvatar name={r.full_name} path={r.avatar_path} size="sm" />
            <div className="min-w-0 flex-1"><p className="truncate">{r.full_name}</p>
              {r.confirmation_status !== 'confirmed' && <p className="text-xs text-muted">Não confirmou</p>}</div>
            <Button size="sm" variant={r.attendance_status === 'present' ? 'primary' : 'secondary'} aria-pressed={r.attendance_status === 'present'}
              onClick={() => mark.mutate({ id: r.member_id!, status: r.attendance_status === 'present' ? 'unmarked' : 'present' })}>Presente</Button>
            <Button size="sm" variant={r.attendance_status === 'absent' ? 'danger' : 'ghost'} aria-pressed={r.attendance_status === 'absent'}
              onClick={() => mark.mutate({ id: r.member_id!, status: r.attendance_status === 'absent' ? 'unmarked' : 'absent' })}>Faltou</Button>
          </li>
        ))}
      </ul>
    </Modal>
  )
}

export function EventsAdminPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const { can } = usePermissions()
  const canManage = can('events.manage')
  const canAttend = can('attendance.manage')
  const [scope, setScope] = useState<EventScope>('upcoming')
  const [page, setPage] = useState(1)
  const [formOpen, setFormOpen] = useState(false)
  const [editing, setEditing] = useState<EventRow | null>(null)
  const [canceling, setCanceling] = useState<EventRow | null>(null)
  const [completing, setCompleting] = useState<EventRow | null>(null)
  const [roster, setRoster] = useState<EventRow | null>(null)
  const [confirmed, setConfirmed] = useState<EventRow | null>(null)

  const q = useQuery({ queryKey: ['events', 'admin', scope, page], queryFn: () => listEvents(scope, page, PAGE_SIZE), placeholderData: (p) => p })
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['events'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] }) }
  const now = useMemo(() => Date.now(), [q.data])

  return (
    <div className="max-w-4xl">
      <PageHeader title="Eventos e presenças" description="Crie encontros, acompanhe confirmações e registre quem esteve presente."
        actions={canManage ? <Button icon={<Plus className="h-4 w-4" aria-hidden />} onClick={() => { setEditing(null); setFormOpen(true) }}>Novo evento</Button> : undefined} />
      <SegmentedTabs label="Período" value={scope} onChange={(v) => { setScope(v); setPage(1) }}
        options={[{ value: 'upcoming', label: 'Próximos' }, { value: 'past', label: 'Anteriores' }, { value: 'all', label: 'Todos' }]} />
      <div className="mt-4 space-y-3">
        {q.isLoading && [0, 1].map((i) => <Skeleton key={i} className="h-40" />)}
        {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
        {q.data?.rows.length === 0 && <EmptyState title="Nenhum evento" description={canManage ? 'Crie o primeiro encontro em "Novo evento".' : undefined} />}
        {q.data?.rows.map((e) => {
          const started = new Date(e.starts_at!).getTime() <= now
          const live = e.status === 'scheduled'
          return (
            <Card key={e.id}>
              <div className="mb-2 flex flex-wrap items-start justify-between gap-2">
                <div><h2 className="font-display text-xl font-semibold">{e.title}</h2><p className="text-sm text-muted">{eventWhen(e)}</p></div>
                <EventStatusBadges e={e} />
              </div>
              <EventDetails e={e} />
              <div className="mt-3 flex flex-wrap items-center gap-2">
                <Button variant="secondary" onClick={() => setConfirmed(e)}>Ver confirmados ({e.confirmed_count ?? 0})</Button>
                {canAttend && e.status !== 'canceled' && started && <Button onClick={() => setRoster(e)}>Lista de chamada</Button>}
                {canAttend && e.status !== 'canceled' && !started && <Badge>Chamada abre no início</Badge>}
                {canManage && live && <Button variant="secondary" onClick={() => { setEditing(e); setFormOpen(true) }}>Editar</Button>}
                {canManage && live && started && <Button variant="ghost" onClick={() => setCompleting(e)}>Encerrar evento</Button>}
                {canManage && live && <Button variant="ghost" onClick={() => setCanceling(e)}>Cancelar evento</Button>}
              </div>
            </Card>
          )
        })}
        <Pager page={page} pageSize={PAGE_SIZE} total={q.data?.total ?? 0} onChange={setPage} />
      </div>

      <EventForm open={formOpen} editing={editing} onClose={() => setFormOpen(false)} onDone={refresh} />
      <Roster event={roster} onClose={() => setRoster(null)} />
      <Confirmed event={confirmed} onClose={() => setConfirmed(null)} />
      <ConfirmDialog open={Boolean(canceling)} onClose={() => setCanceling(null)} tone="danger" title="Cancelar evento?"
        description="Os confirmados serão notificados com o motivo. Evento cancelado não pode ser reaberto." confirmLabel="Cancelar evento"
        reason={{ label: 'Motivo do cancelamento', minLength: 3, maxLength: 500 }}
        onConfirm={async (reason) => { try { await cancelEvent(canceling!.id!, reason); toast.success('Evento cancelado.'); refresh() } catch (e) { toast.error(translateError(e)); throw e } }} />
      <ConfirmDialog open={Boolean(completing)} onClose={() => setCompleting(null)} title="Encerrar evento?"
        description="Marca o evento como realizado. A lista de chamada continua disponível." confirmLabel="Encerrar"
        onConfirm={async () => { try { await completeEvent(completing!.id!); toast.success('Evento encerrado.'); refresh() } catch (e) { toast.error(translateError(e)); throw e } }} />
    </div>
  )
}
