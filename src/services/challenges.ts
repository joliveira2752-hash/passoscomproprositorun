import { requireSupabase } from '@/lib/supabase'
import { parseDecimal } from '@/lib/format'
import type { Functions } from '@/types/database.types'
import type { ChallengeFormValues } from '@/lib/schemas'

export type ChallengeRow = NonNullable<Functions<'list_challenges'>['Returns']>[number]

export interface ChallengeProgress {
  id: string; title: string; description: string | null
  goal_type: 'collective_km' | 'individual_km' | 'activity_count' | 'attendance_count'
  goal_value: number; start_date: string; end_date: string; requires_enrollment: boolean
  status: 'draft' | 'active' | 'finished' | 'canceled'
  progress: number; percent: number; days_left: number; joined: boolean; participants_count: number
  daily: Array<{ day: string; value: number }>
  participants: Array<{ user_id: string; full_name: string; avatar_path: string | null; value: number; percent: number; is_me: boolean; completed: boolean }>
}

export async function listChallenges(status?: string): Promise<ChallengeRow[]> {
  const { data, error } = await requireSupabase().rpc('list_challenges', { p_status: status })
  if (error) throw error
  return data ?? []
}

export async function getChallengeProgress(id: string): Promise<ChallengeProgress> {
  const { data, error } = await requireSupabase().rpc('get_challenge_progress', { p_id: id })
  if (error) throw error
  return data as unknown as ChallengeProgress
}

/** member_id é sempre o do usuário autenticado (default + gatilho no banco). */
export async function joinChallenge(challengeId: string): Promise<void> {
  const { error } = await requireSupabase().from('challenge_participants').insert({ challenge_id: challengeId })
  if (error) throw error
}

export async function leaveChallenge(challengeId: string): Promise<void> {
  const { data, error } = await requireSupabase().from('challenge_participants').delete().eq('challenge_id', challengeId).select('challenge_id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível sair do desafio.')
}

// --- Administração (RLS: challenges.manage) -------------------------------------------
function toRow(v: ChallengeFormValues) {
  return {
    title: v.title, description: v.description || null, goal_type: v.goalType, goal_value: parseDecimal(v.goalValue)!,
    start_date: v.startDate, end_date: v.endDate, requires_enrollment: v.requiresEnrollment,
  }
}

export async function createChallenge(v: ChallengeFormValues): Promise<void> {
  const { error } = await requireSupabase().from('challenges').insert(toRow(v))
  if (error) throw error
}

export async function updateChallenge(id: string, v: ChallengeFormValues, locked: boolean): Promise<void> {
  // Depois de publicado, tipo/início/inscrição não mudam (o banco também recusa).
  const row = toRow(v)
  const values = locked
    ? { title: row.title, description: row.description, goal_value: row.goal_value, end_date: row.end_date }
    : row
  const { data, error } = await requireSupabase().from('challenges').update(values).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível alterar o desafio.')
}

export async function setChallengeStatus(id: string, status: 'active' | 'canceled'): Promise<void> {
  const { data, error } = await requireSupabase().from('challenges').update({ status }).eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Não foi possível alterar o desafio.')
}

export async function deleteDraftChallenge(id: string): Promise<void> {
  const { data, error } = await requireSupabase().from('challenges').delete().eq('id', id).select('id')
  if (error) throw error
  if (!data?.length) throw new Error('Só rascunhos podem ser excluídos.')
}

export async function finishChallenge(id: string): Promise<number> {
  const { data, error } = await requireSupabase().rpc('finish_challenge', { p_id: id })
  if (error) throw error
  return data ?? 0
}
