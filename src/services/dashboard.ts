import { requireSupabase } from '@/lib/supabase'
import type { ReviewStatus } from '@/lib/constants'

export interface MemberDashboard {
  km_month: number
  km_year: number
  activities_total: number
  attendances_total: number
  ranking: { position: number | null; hidden: boolean }
  next_event: { id: string; title: string; starts_at: string; location: string; my_confirmation: 'confirmed' | 'canceled' | 'none' } | null
  challenges: Array<{ id: string; title: string; progress: number; goal: number; unit: string }>
  achievements_recent: Array<{ id: string; title: string; unlocked_at: string }>
  achievements_total: number
  monthly_km: Array<{ month: string; km: number }>
  pending_activities: Array<{ id: string; activity_date: string; distance_km: number; duration_seconds: number }>
  rejected_recent: Array<{ id: string; activity_date: string; distance_km: number; rejection_reason: string; status?: ReviewStatus }>
}

export async function getMemberDashboard(): Promise<MemberDashboard> {
  const { data, error } = await requireSupabase().rpc('get_member_dashboard')
  if (error) throw error
  return data as unknown as MemberDashboard
}
