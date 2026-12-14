import { requireSupabase } from '@/lib/supabase'
import type { Functions } from '@/types/database.types'

export type RankingCategory = 'km' | 'activities' | 'attendance'
export type RankingPeriod = 'monthly' | 'yearly' | 'all'
export type RankingRow = NonNullable<Functions<'get_ranking'>['Returns']>[number]

export async function getRanking(category: RankingCategory, period: RankingPeriod, year: number | null, month: number | null): Promise<RankingRow[]> {
  const { data, error } = await requireSupabase().rpc('get_ranking', {
    p_category: category, p_period: period, p_year: year ?? undefined, p_month: month ?? undefined,
  })
  if (error) throw error
  return data ?? []
}
