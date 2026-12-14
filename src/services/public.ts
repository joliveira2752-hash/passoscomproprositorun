import { requireSupabase } from '@/lib/supabase'
import type { Functions } from '@/types/database.types'

export type PublicEvent = NonNullable<Functions<'get_public_events'>['Returns']>[number]
export type PublicPhoto = NonNullable<Functions<'get_public_gallery'>['Returns']>[number]
export type PublicAchievement = NonNullable<Functions<'get_public_achievements'>['Returns']>[number]
export type PublicMember = NonNullable<Functions<'get_public_members'>['Returns']>[number]
export type PublicRankRow = NonNullable<Functions<'get_public_ranking'>['Returns']>[number]
export interface PublicOverview {
  members: number
  km_total: number
  events_held: number
  next_event: { id: string; title: string; starts_at: string; location: string; planned_distance_km: number | null; event_type: string } | null
}

export async function getPublicOverview(): Promise<PublicOverview> {
  const { data, error } = await requireSupabase().rpc('get_public_overview')
  if (error) throw error
  return data as unknown as PublicOverview
}
export async function getPublicEvents(scope: 'upcoming' | 'past'): Promise<PublicEvent[]> {
  const { data, error } = await requireSupabase().rpc('get_public_events', { p_scope: scope })
  if (error) throw error
  return data ?? []
}
export async function getPublicGallery(): Promise<PublicPhoto[]> {
  const { data, error } = await requireSupabase().rpc('get_public_gallery')
  if (error) throw error
  return data ?? []
}
export async function getPublicAchievements(): Promise<PublicAchievement[]> {
  const { data, error } = await requireSupabase().rpc('get_public_achievements')
  if (error) throw error
  return data ?? []
}
export async function getPublicMembers(): Promise<PublicMember[]> {
  const { data, error } = await requireSupabase().rpc('get_public_members')
  if (error) throw error
  return data ?? []
}
export async function getPublicRanking(period: 'monthly' | 'yearly' | 'all'): Promise<PublicRankRow[]> {
  const { data, error } = await requireSupabase().rpc('get_public_ranking', { p_period: period })
  if (error) throw error
  return data ?? []
}
export function publicMediaUrl(path: string): string {
  return requireSupabase().storage.from('public-media').getPublicUrl(path).data.publicUrl
}

// --- Administração -----------------------------------------------------------------
export interface AdminDashboard {
  approved_members: number; pending_requests: number; pending_activities: number; km_month: number
  scheduled_events: number; attendances_month: number; active_challenges: number
  km_by_month: { month: string; km: number; activities: number }[]
  growth_by_month: { month: string; members: number }[]
  participation: { title: string; starts_at: string; confirmed: number; present: number }[]
}
export async function getAdminDashboard(): Promise<AdminDashboard> {
  const { data, error } = await requireSupabase().rpc('get_admin_dashboard')
  if (error) throw error
  return data as unknown as AdminDashboard
}
export async function updateSettings(values: Record<string, unknown>): Promise<void> {
  const { error } = await requireSupabase().rpc('update_settings', { p_values: values as never })
  if (error) throw error
}
