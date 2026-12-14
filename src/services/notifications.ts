import { requireSupabase } from '@/lib/supabase'
import type { Tables } from '@/types/database.types'

export type NotificationRow = Tables<'notifications'>

export async function listNotifications(limit = 50): Promise<NotificationRow[]> {
  const { data, error } = await requireSupabase()
    .from('notifications')
    .select('*')
    .order('created_at', { ascending: false })
    .limit(limit)
  if (error) throw error
  return data ?? []
}

export async function countUnread(): Promise<number> {
  const { count, error } = await requireSupabase()
    .from('notifications')
    .select('id', { count: 'exact', head: true })
    .is('read_at', null)
  if (error) throw error
  return count ?? 0
}

export async function markRead(id: string): Promise<void> {
  const { error } = await requireSupabase().from('notifications').update({ read_at: new Date().toISOString() }).eq('id', id).is('read_at', null)
  if (error) throw error
}

export async function markAllRead(): Promise<void> {
  const { error } = await requireSupabase().from('notifications').update({ read_at: new Date().toISOString() }).is('read_at', null)
  if (error) throw error
}
