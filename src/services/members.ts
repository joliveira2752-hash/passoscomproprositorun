import { requireSupabase } from '@/lib/supabase'
import type { Functions } from '@/types/database.types'
import type { MembershipStatus, Permission, Role } from '@/lib/constants'

export type RequestRow = NonNullable<Functions<'admin_list_membership_requests'>['Returns']>[number]
export type MemberRow = NonNullable<Functions<'admin_list_members'>['Returns']>[number]
export type StaffRow = NonNullable<Functions<'admin_list_staff'>['Returns']>[number]

export interface Page<T> { rows: T[]; total: number }

function toPage<T extends { total_count: number | null }>(rows: T[] | null): Page<T> {
  const list = rows ?? []
  return { rows: list, total: Number(list[0]?.total_count ?? 0) }
}

export interface RequestFilters { status: 'pending' | 'approved' | 'rejected' | null; search: string; page: number; pageSize: number }

export async function listRequests(f: RequestFilters): Promise<Page<RequestRow>> {
  const { data, error } = await requireSupabase().rpc('admin_list_membership_requests', {
    p_status: f.status ?? undefined,
    p_search: f.search || undefined,
    p_limit: f.pageSize,
    p_offset: (f.page - 1) * f.pageSize,
  })
  if (error) throw error
  return toPage(data)
}

export interface MemberFilters {
  search: string
  status: MembershipStatus | null
  role: Role | null
  sort: string
  desc: boolean
  page: number
  pageSize: number
}

export async function listMembers(f: MemberFilters): Promise<Page<MemberRow>> {
  const { data, error } = await requireSupabase().rpc('admin_list_members', {
    p_search: f.search || undefined,
    p_status: f.status ?? undefined,
    p_role: f.role ?? undefined,
    p_sort: f.sort,
    p_desc: f.desc,
    p_limit: f.pageSize,
    p_offset: (f.page - 1) * f.pageSize,
  })
  if (error) throw error
  return toPage(data)
}

export async function listStaff(): Promise<StaffRow[]> {
  const { data, error } = await requireSupabase().rpc('admin_list_staff')
  if (error) throw error
  return data ?? []
}

export interface MemberDetail {
  profile: Record<string, unknown> & { id: string; full_name: string; email: string | null; phone: string | null; city: string | null; bio: string | null; role: Role; membership_status: MembershipStatus; suspended_reason: string | null; created_at: string; approved_at: string | null }
  permissions: Permission[]
  requests: Array<{ id: string; status: string; message: string | null; rejection_reason: string | null; reviewed_at: string | null; reviewed_by_name: string | null; created_at: string }>
}

export async function getMemberDetail(userId: string): Promise<MemberDetail> {
  const { data, error } = await requireSupabase().rpc('admin_get_member', { p_user_id: userId })
  if (error) throw error
  return data as unknown as MemberDetail
}

// --- Ações (cada uma valida no banco e gera auditoria) -----------------------------

async function call<T extends Parameters<ReturnType<typeof requireSupabase>['rpc']>[0]>(name: T, args: Record<string, unknown>) {
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const { error } = await (requireSupabase() as any).rpc(name, args)
  if (error) throw error
}

export const approveMember = (userId: string) => call('approve_member', { p_user_id: userId })
export const rejectMember = (userId: string, reason: string) => call('reject_member', { p_user_id: userId, p_reason: reason })
export const suspendMember = (userId: string, reason: string) => call('suspend_member', { p_user_id: userId, p_reason: reason })
export const reactivateMember = (userId: string) => call('reactivate_member', { p_user_id: userId })
export const setMemberRole = (userId: string, role: Role) => call('set_member_role', { p_user_id: userId, p_role: role })
export const grantPermission = (userId: string, permission: Permission) => call('grant_permission', { p_user_id: userId, p_permission: permission })
export const revokePermission = (userId: string, permission: Permission) => call('revoke_permission', { p_user_id: userId, p_permission: permission })
export const transferOwnership = (userId: string, confirmation: string) => call('transfer_ownership', { p_new_owner: userId, p_confirmation: confirmation })

// --- Pedidos de exclusão de conta (LGPD) ------------------------------------------------
export type DeletionRequest = NonNullable<import('@/types/database.types').Functions<'list_deletion_requests'>['Returns']>[number]
export async function listDeletionRequests(status: 'open' | 'completed' | 'rejected'): Promise<DeletionRequest[]> {
  const { data, error } = await requireSupabase().rpc('list_deletion_requests', { p_status: status })
  if (error) throw error
  return data ?? []
}
export async function processDeletionRequest(id: string, action: 'complete' | 'reject', note?: string): Promise<void> {
  const { error } = await requireSupabase().rpc('process_deletion_request', { p_id: id, p_action: action, p_note: note })
  if (error) throw error
}
