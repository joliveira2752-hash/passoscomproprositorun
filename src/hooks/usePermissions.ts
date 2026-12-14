import { useCallback, useMemo } from 'react'
import { useAuth } from './useAuth'
import { ROLE_RANK, type Permission, type Role } from '@/lib/constants'
import type { AdminAccess } from '@/app/navigation'

/**
 * Espelha na interface o que o banco decide (has_role/has_permission).
 * Serve só para exibir/ocultar elementos: a barreira real é o banco (RLS + funções).
 */
export function usePermissions() {
  const { profile, permissions } = useAuth()
  const approved = profile?.membership_status === 'approved'
  const role: Role | null = approved ? (profile?.role as Role) : null

  const hasRole = useCallback((min: Role) => role !== null && ROLE_RANK[role] >= ROLE_RANK[min], [role])
  const can = useCallback((permission: Permission) => approved && permissions.includes(permission), [approved, permissions])
  const canAccess = useCallback((access: AdminAccess) => {
    if (!approved) return false
    if (access.minRole && !hasRole(access.minRole)) return false
    if (access.anyPermission && !access.anyPermission.some((p) => permissions.includes(p))) return false
    return true
  }, [approved, hasRole, permissions])

  return useMemo(() => ({ role, hasRole, can, canAccess, isStaff: hasRole('organizer'), isOwner: role === 'owner' }),
    [role, hasRole, can, canAccess])
}
