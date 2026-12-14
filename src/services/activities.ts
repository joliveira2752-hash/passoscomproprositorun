import { requireSupabase } from '@/lib/supabase'
import type { Functions, Tables } from '@/types/database.types'
import type { ActivityType, ReviewStatus } from '@/lib/constants'
import type { Page } from './members'

export type ActivityRow = Tables<'activities'>
export type AdminActivityRow = NonNullable<Functions<'admin_list_activities'>['Returns']>[number]
export type Revision = NonNullable<Functions<'get_activity_revisions'>['Returns']>[number]

export interface CreateActivityInput {
  clientRequestId: string
  activityDate: string
  distanceKm: number
  durationSeconds: number
  activityType: ActivityType
  memberId?: string | null
  eventId?: string | null
  notes?: string | null
  imagePath?: string | null
  confirmDuplicate?: boolean
  approve?: boolean
}

export type CreateActivityResult =
  | { ok: true; id: string; status: ReviewStatus; repeated: boolean }
  | { ok: false; duplicate: true; similar: Array<{ id: string; activity_date: string; distance_km: number; duration_seconds: number; status: ReviewStatus }> }

export async function createActivity(i: CreateActivityInput): Promise<CreateActivityResult> {
  const { data, error } = await requireSupabase().rpc('create_activity', {
    p_client_request_id: i.clientRequestId,
    p_activity_date: i.activityDate,
    p_distance_km: i.distanceKm,
    p_duration_seconds: i.durationSeconds,
    p_activity_type: i.activityType,
    p_member_id: i.memberId ?? undefined,
    p_event_id: i.eventId ?? undefined,
    p_notes: i.notes ?? undefined,
    p_image_path: i.imagePath ?? undefined,
    p_confirm_duplicate: i.confirmDuplicate ?? false,
    p_approve: i.approve ?? false,
  })
  if (error) throw error
  return data as unknown as CreateActivityResult
}

// --- Minhas atividades (RLS: o integrante lê as próprias) -----------------------------

export interface MyActivityFilters { userId: string; status: ReviewStatus | null; page: number; pageSize: number }

export async function listMyActivities(f: MyActivityFilters): Promise<Page<ActivityRow>> {
  let q = requireSupabase()
    .from('activities')
    .select('*', { count: 'exact' })
    .eq('member_id', f.userId)
    .order('activity_date', { ascending: false })
    .order('created_at', { ascending: false })
    .range((f.page - 1) * f.pageSize, f.page * f.pageSize - 1)
  if (f.status) q = q.eq('status', f.status)
  const { data, error, count } = await q
  if (error) throw error
  return { rows: data ?? [], total: count ?? 0 }
}

export interface ActivityEdit {
  activity_date: string
  distance_km: number
  duration_seconds: number
  activity_type: ActivityType
  event_id: string | null
  notes: string | null
}

/** Só funciona enquanto a atividade está pendente (RLS + privilégios de coluna). */
export async function updateMyActivity(id: string, values: ActivityEdit): Promise<void> {
  const { data, error } = await requireSupabase().from('activities').update(values).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Esta atividade não pode mais ser alterada.')
}

export async function deleteMyActivity(id: string): Promise<void> {
  const { data, error } = await requireSupabase().from('activities').delete().eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Esta atividade não pode mais ser excluída.')
}

// --- Foto (bucket privado, URL assinada de curta duração) ----------------------------

export async function uploadActivityPhoto(memberId: string, blob: Blob): Promise<string> {
  const path = `activities/${memberId}/${crypto.randomUUID()}.webp`
  const { error } = await requireSupabase().storage.from('private-media').upload(path, blob, { contentType: 'image/webp' })
  if (error) throw error
  return path
}

export async function getActivityPhotoUrl(path: string): Promise<string> {
  const { data, error } = await requireSupabase().storage.from('private-media').createSignedUrl(path, 120)
  if (error) throw error
  return data.signedUrl
}

export interface EventOption { id: string; title: string; starts_at: string }

/** Eventos recentes e próximos, para "Participação em evento". */
export async function listEventOptions(): Promise<EventOption[]> {
  const since = new Date(Date.now() - 60 * 86_400_000).toISOString()
  const { data, error } = await requireSupabase()
    .from('events').select('id, title, starts_at').neq('status', 'canceled').gte('starts_at', since)
    .order('starts_at', { ascending: false }).limit(50)
  if (error) throw error
  return data ?? []
}

export async function getBackdateLimit(): Promise<number> {
  const { data, error } = await requireSupabase().from('app_settings').select('activity_backdate_limit_days').eq('id', 1).single()
  if (error) throw error
  return data.activity_backdate_limit_days
}

export async function searchMembersForActivity(search: string) {
  const { data, error } = await requireSupabase().rpc('search_members_for_activity', { p_search: search || undefined })
  if (error) throw error
  return data ?? []
}

// --- Administração --------------------------------------------------------------------

export interface AdminActivityFilters {
  status: ReviewStatus | null
  search: string
  from: string
  to: string
  sort: string
  desc: boolean
  page: number
  pageSize: number
}

export async function listAdminActivities(f: AdminActivityFilters): Promise<Page<AdminActivityRow>> {
  const { data, error } = await requireSupabase().rpc('admin_list_activities', {
    p_status: f.status ?? undefined, p_search: f.search || undefined,
    p_from: f.from || undefined, p_to: f.to || undefined,
    p_sort: f.sort, p_desc: f.desc, p_limit: f.pageSize, p_offset: (f.page - 1) * f.pageSize,
  })
  if (error) throw error
  const rows = data ?? []
  return { rows, total: Number(rows[0]?.total_count ?? 0) }
}

export async function reviewActivity(id: string, approve: boolean, reason?: string): Promise<void> {
  const { error } = await requireSupabase().rpc('review_activity', { p_activity_id: id, p_approve: approve, p_reason: reason })
  if (error) throw error
}

export async function bulkReviewActivities(ids: string[], approve: boolean, reason?: string): Promise<number> {
  const { data, error } = await requireSupabase().rpc('bulk_review_activities', { p_activity_ids: ids, p_approve: approve, p_reason: reason })
  if (error) throw error
  return data ?? 0
}

export interface CorrectionInput {
  activityId: string
  reason: string
  activityDate?: string
  distanceKm?: number
  durationSeconds?: number
  activityType?: ActivityType
  notes?: string
}

export async function correctActivity(i: CorrectionInput): Promise<void> {
  const { error } = await requireSupabase().rpc('correct_activity', {
    p_activity_id: i.activityId, p_reason: i.reason, p_activity_date: i.activityDate,
    p_distance_km: i.distanceKm, p_duration_seconds: i.durationSeconds, p_activity_type: i.activityType, p_notes: i.notes,
  })
  if (error) throw error
}

export async function getActivityRevisions(activityId: string): Promise<Revision[]> {
  const { data, error } = await requireSupabase().rpc('get_activity_revisions', { p_activity_id: activityId })
  if (error) throw error
  return data ?? []
}
