import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Badge, Button, Card, EmptyState, ErrorState, Modal, PageHeader, Skeleton, useToast } from '@/components/ui'
import { EventDetails, EventStatusBadges, eventWhen } from '@/components/EventBits'
import { MemberAvatar } from '@/components/MemberAvatar'
import { Pager } from '@/components/Pager'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { translateError } from '@/lib/errors'
import { cancelAttendance, confirmAttendance, getEventAttendees, listEvents, type EventRow } from '@/services/events'

const PAGE_SIZE = 10

function Attendees({ event, onClose }: { event: EventRow | null; onClose: () => void }) {
  const q = useQuery({ queryKey: ['event-attendees', event?.id], queryFn: () => getEventAttendees(event!.id!), enabled: Boolean(event) })
  return (
    <Modal open={Boolean(event)} onClose={onClose} title="Confirmados" description={event?.title}>
      {q.isLoading ? <Skeleton className="h-24" /> : q.data?.length === 0 ? <p className="text-muted">Ninguém confirmou ainda.</p> : (
        <ul className="space-y-2">{q.data?.map((a) => (
          <li key={a.id} className="flex items-center gap-3"><MemberAvatar name={a.full_name} path={a.avatar_path} size="sm" />{a.full_name}</li>
        ))}</ul>
      )}
    </Modal>
  )
}

export function MemberAgendaPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const [scope, setScope] = useState<'upcoming' | 'past'>('upcoming')
  const [page, setPage] = useState(1)
  const [viewing, setViewing] = useState<EventRow | null>(null)

  const q = useQuery({ queryKey: ['events', scope, page], queryFn: () => listEvents(scope, page, PAGE_SIZE), placeholderData: (p) => p })
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['events'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] }); void qc.invalidateQueries({ queryKey: ['event-attendees'] }) }

  const toggle = useMutation({
    mutationFn: ({ e, confirm }: { e: EventRow; confirm: boolean }) => (confirm ? confirmAttendance(e.id!) : cancelAttendance(e.id!)),
    onSuccess: (_d, v) => { toast.success(v.confirm ? 'Presença confirmada!' : 'Confirmação cancelada.'); refresh() },
    onError: (e) => { toast.error(translateError(e)); refresh() },
  })

  return (
    <div className="max-w-3xl">
      <PageHeader title="Agenda e presenças" description="Confirme sua presença nos próximos encontros. A presença efetiva é registrada pela organização no dia." />
      <SegmentedTabs label="Período" value={scope} onChange={(v) => { setScope(v); setPage(1) }}
        options={[{ value: 'upcoming', label: 'Próximos' }, { value: 'past', label: 'Anteriores' }]} />
      <div className="mt-4 space-y-3">
        {q.isLoading && [0, 1].map((i) => <Skeleton key={i} className="h-40" />)}
        {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
        {q.data?.rows.length === 0 && <EmptyState title={scope === 'upcoming' ? 'Novo encontro em breve' : 'Nenhum encontro anterior'} description={scope === 'upcoming' ? 'Assim que a organização marcar, aparece aqui.' : undefined} />}
        {q.data?.rows.map((e) => {
          const full = Boolean(e.capacity) && (e.confirmed_count ?? 0) >= e.capacity!
          const open = scope === 'upcoming' && e.status === 'scheduled' && new Date(e.starts_at!) > new Date()
          return (
            <Card key={e.id}>
              <div className="mb-2 flex flex-wrap items-start justify-between gap-2">
                <div><h2 className="font-display text-xl font-semibold">{e.title}</h2><p className="text-sm text-muted">{eventWhen(e)}</p></div>
                <EventStatusBadges e={e} />
              </div>
              <EventDetails e={e} />
              <div className="mt-3 flex flex-wrap items-center gap-2">
                {open && e.my_confirmation === 'confirmed' && <Button variant="secondary" loading={toggle.isPending} onClick={() => toggle.mutate({ e, confirm: false })}>Cancelar confirmação</Button>}
                {open && e.my_confirmation !== 'confirmed' && (full
                  ? <Button disabled>Vagas esgotadas</Button>
                  : <Button loading={toggle.isPending} onClick={() => toggle.mutate({ e, confirm: true })}>Confirmar presença</Button>)}
                {open && e.my_confirmation === 'confirmed' && <Badge tone="success">Você confirmou</Badge>}
                {e.my_attendance === 'present' && <Badge tone="success">Presente</Badge>}
                {e.my_attendance === 'absent' && <Badge tone="danger">Ausente</Badge>}
                <Button variant="ghost" size="sm" onClick={() => setViewing(e)}>Ver confirmados</Button>
              </div>
            </Card>
          )
        })}
        <Pager page={page} pageSize={PAGE_SIZE} total={q.data?.total ?? 0} onChange={setPage} />
      </div>
      <Attendees event={viewing} onClose={() => setViewing(null)} />
    </div>
  )
}
