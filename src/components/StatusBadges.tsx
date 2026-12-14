import { Badge } from '@/components/ui'
import { MEMBERSHIP_STATUS_LABELS, ROLE_LABELS, type MembershipStatus, type Role } from '@/lib/constants'

const tone = { pending: 'warning', approved: 'success', rejected: 'danger', suspended: 'danger' } as const

export const MembershipBadge = ({ status }: { status: string }) => (
  <Badge tone={tone[status as MembershipStatus] ?? 'neutral'}>{MEMBERSHIP_STATUS_LABELS[status as MembershipStatus] ?? status}</Badge>
)
export const RoleBadge = ({ role }: { role: string }) => (
  <Badge tone={role === 'member' ? 'neutral' : 'gold'}>{ROLE_LABELS[role as Role] ?? role}</Badge>
)
