import { requireSupabase } from '@/lib/supabase'
import type { Functions } from '@/types/database.types'
import type { Page } from './members'

export type AuditRow = NonNullable<Functions<'list_audit_logs'>['Returns']>[number]

export interface AuditFilters {
  actor: string | null
  action: string | null
  entityType: string | null
  from: string | null
  to: string | null
  page: number
  pageSize: number
}

export async function listAuditLogs(f: AuditFilters): Promise<Page<AuditRow>> {
  const { data, error } = await requireSupabase().rpc('list_audit_logs', {
    p_actor: f.actor ?? undefined,
    p_action: f.action ?? undefined,
    p_entity_type: f.entityType ?? undefined,
    p_from: f.from ?? undefined,
    p_to: f.to ?? undefined,
    p_limit: f.pageSize,
    p_offset: (f.page - 1) * f.pageSize,
  })
  if (error) throw error
  const rows = data ?? []
  return { rows, total: Number(rows[0]?.total_count ?? 0) }
}

export interface AuditFilterOptions {
  actions: string[]
  entity_types: string[]
  actors: Array<{ id: string; name: string }>
}

export async function getAuditFilterOptions(): Promise<AuditFilterOptions> {
  const { data, error } = await requireSupabase().rpc('audit_filter_options')
  if (error) throw error
  return data as unknown as AuditFilterOptions
}
