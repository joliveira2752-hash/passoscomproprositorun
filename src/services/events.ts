import { requireSupabase } from '@/lib/supabase'
import { localInputToISO, parseDecimal, parseSignedDecimal } from '@/lib/format'
import type { Functions } from '@/types/database.types'
import type { EventFormValues } from '@/lib/schemas'
import type { Page } from './members'

export type EventRow = NonNullable<Functions<'list_events'>['Returns']>[number]
export type RosterRow = NonNullable<Functions<'get_event_roster'>['Returns']>[number]
export type Attendee = NonNullable<Functions<'get_event_attendees'>['Returns']>[number]
export type EventScope = 'upcoming' | 'past' | 'all'

export async function listEvents(scope: EventScope, page: number, pageSize: number): Promise<Page<EventRow>> {
  const { data, error } = await requireSupabase().rpc('list_events', { p_scope: scope, p_limit: pageSize, p_offset: (page - 1) * pageSize })
  if (error) throw error
  const rows = data ?? []
  return { rows, total: Number(rows[0]?.total_count ?? 0) }
}

export async function getEventAttendees(eventId: string): Promise<Attendee[]> {
  const { data, error } = await requireSupabase().rpc('get_event_attendees', { p_event_id: eventId })
  if (error) throw error
  return data ?? []
}

export async function confirmAttendance(eventId: string): Promise<void> {
  const { error } = await requireSupabase().rpc('confirm_attendance', { p_event_id: eventId })
  if (error) throw error
}

export async function cancelAttendance(eventId: string): Promise<void> {
  const { error } = await requireSupabase().rpc('cancel_attendance', { p_event_id: eventId })
  if (error) throw error
}

// --- Administração (RLS: events.manage) ----------------------------------------------

function toRow(v: EventFormValues) {
  return {
    title: v.title,
    description: v.description || null,
    instructions: v.instructions || null,
    starts_at: localInputToISO(v.startsAt),
    ends_at: v.endsAt ? localInputToISO(v.endsAt) : null,
    location: v.location,
    address: v.address || null,
    latitude: v.latitude ? parseSignedDecimal(v.latitude) : null,
    longitude: v.longitude ? parseSignedDecimal(v.longitude) : null,
    planned_distance_km: v.plannedDistance ? parseDecimal(v.plannedDistance) : null,
    event_type: v.eventType,
    capacity: v.capacity ? Number(v.capacity) : null,
    visibility: v.visibility,
  }
}

export async function createEvent(v: EventFormValues, organizerId: string): Promise<void> {
  const { error } = await requireSupabase().from('events').insert({ ...toRow(v), organizer_id: organizerId })
  if (error) throw error
}

export async function updateEvent(id: string, v: EventFormValues): Promise<void> {
  const { data, error } = await requireSupabase().from('events').update(toRow(v)).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível alterar o evento.')
}

export async function cancelEvent(id: string, reason: string): Promise<void> {
  const { data, error } = await requireSupabase().from('events').update({ status: 'canceled', cancel_reason: reason }).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível cancelar o evento.')
}

export async function completeEvent(id: string): Promise<void> {
  const { data, error } = await requireSupabase().from('events').update({ status: 'completed' }).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível encerrar o evento.')
}

export async function getEventRoster(eventId: string, search: string): Promise<RosterRow[]> {
  const { data, error } = await requireSupabase().rpc('get_event_roster', { p_event_id: eventId, p_search: search || undefined })
  if (error) throw error
  return data ?? []
}

export async function markAttendance(eventId: string, memberId: string, status: 'present' | 'absent' | 'unmarked'): Promise<void> {
  const { error } = await requireSupabase().rpc('mark_attendance', { p_event_id: eventId, p_member_id: memberId, p_status: status })
  if (error) throw error
}

export async function markAllConfirmedPresent(eventId: string): Promise<number> {
  const { data, error } = await requireSupabase().rpc('mark_confirmed_present', { p_event_id: eventId })
  if (error) throw error
  return data ?? 0
}
