import { requireSupabase } from '@/lib/supabase'
import { parseDecimal } from '@/lib/format'
import type { Functions, Tables } from '@/types/database.types'
import type { AchievementFormValues } from '@/lib/schemas'

export type MyAchievement = NonNullable<Functions<'get_my_achievements'>['Returns']>[number]
export type Holder = NonNullable<Functions<'list_achievement_holders'>['Returns']>[number]
export type AchievementRow = Tables<'achievements'>

export async function getMyAchievements(): Promise<MyAchievement[]> {
  const { data, error } = await requireSupabase().rpc('get_my_achievements')
  if (error) throw error
  return data ?? []
}

export async function listAchievementsAdmin(): Promise<AchievementRow[]> {
  const { data, error } = await requireSupabase().from('achievements').select('*').order('sort_order').order('threshold')
  if (error) throw error
  return data ?? []
}

function toRow(v: AchievementFormValues) {
  return {
    title: v.title, description: v.description || null, achievement_type: v.achievementType,
    threshold: parseDecimal(v.threshold)!, sort_order: Number(v.sortOrder), is_active: v.isActive,
  }
}

export async function createAchievement(v: AchievementFormValues): Promise<void> {
  const { error } = await requireSupabase().from('achievements').insert(toRow(v))
  if (error) throw error
}

export async function updateAchievement(id: string, v: AchievementFormValues): Promise<void> {
  const { data, error } = await requireSupabase().from('achievements').update(toRow(v)).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível alterar a conquista.')
}

export async function listHolders(achievementId: string): Promise<Holder[]> {
  const { data, error } = await requireSupabase().rpc('list_achievement_holders', { p_achievement_id: achievementId })
  if (error) throw error
  return data ?? []
}

export async function revokeAchievement(memberId: string, achievementId: string, reason: string): Promise<void> {
  const { error } = await requireSupabase().rpc('revoke_achievement', { p_member_id: memberId, p_achievement_id: achievementId, p_reason: reason })
  if (error) throw error
}
