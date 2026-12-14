import { ExternalLink, MapPin, Users } from 'lucide-react'
import { Badge } from '@/components/ui'
import { EVENT_STATUS_LABELS, EVENT_TYPE_LABELS, type EventType } from '@/lib/constants'
import { formatKm, formatLongDate, formatTime } from '@/lib/format'
import type { EventRow } from '@/services/events'

export function eventWhen(e: EventRow) {
  const end = e.ends_at ? ` – ${formatTime(e.ends_at)}` : ''
  return `${formatLongDate(e.starts_at!)} · ${formatTime(e.starts_at!)}${end}`
}

export function spotsLabel(e: EventRow) {
  const n = e.confirmed_count ?? 0
  if (!e.capacity) return `${n} confirmado(s)`
  const left = e.capacity - n
  return left <= 0 ? `Vagas esgotadas (${n}/${e.capacity})` : `${n}/${e.capacity} vagas preenchidas`
}

export function EventStatusBadges({ e }: { e: EventRow }) {
  return (
    <div className="flex flex-wrap gap-1.5">
      <Badge tone="gold">{EVENT_TYPE_LABELS[e.event_type as EventType]}</Badge>
      {e.status !== 'scheduled' && <Badge tone={e.status === 'canceled' ? 'danger' : 'neutral'}>{EVENT_STATUS_LABELS[e.status as keyof typeof EVENT_STATUS_LABELS]}</Badge>}
      {e.visibility === 'public' && <Badge>Público</Badge>}
    </div>
  )
}

export function EventDetails({ e }: { e: EventRow }) {
  const map = e.latitude != null && e.longitude != null ? `https://www.google.com/maps?q=${e.latitude},${e.longitude}` : null
  return (
    <div className="space-y-2 text-sm">
      <p className="flex items-start gap-2"><MapPin className="mt-0.5 h-4 w-4 shrink-0 text-gold" aria-hidden />
        <span>{e.location}{e.address ? ` — ${e.address}` : ''}
          {map && <a href={map} target="_blank" rel="noopener noreferrer" className="ml-2 inline-flex items-center gap-1 text-gold underline">Abrir no mapa<ExternalLink className="h-3 w-3" aria-hidden /></a>}</span></p>
      <p className="flex items-center gap-2 text-muted"><Users className="h-4 w-4 shrink-0 text-gold" aria-hidden />{spotsLabel(e)}
        {e.planned_distance_km != null && <span> · {formatKm(e.planned_distance_km)} previstos</span>}</p>
      {e.description && <p className="whitespace-pre-line text-muted">{e.description}</p>}
      {e.instructions && <p className="whitespace-pre-line rounded-lg border border-border bg-surface-2 px-3 py-2"><strong className="text-text">Orientações: </strong>{e.instructions}</p>}
      {e.status === 'canceled' && e.cancel_reason && <p className="rounded-lg border border-danger/30 bg-danger-soft px-3 py-2 text-danger">Cancelado: {e.cancel_reason}</p>}
    </div>
  )
}
