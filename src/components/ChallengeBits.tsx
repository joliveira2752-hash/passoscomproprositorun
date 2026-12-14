import { Badge } from '@/components/ui'
import { CHALLENGE_GOAL_LABELS, type ChallengeGoalType } from '@/lib/constants'
import { formatDateOnly, formatNumber } from '@/lib/format'

export const CHALLENGE_STATUS = {
  draft: { label: 'Rascunho', tone: 'neutral' },
  active: { label: 'Ativo', tone: 'success' },
  finished: { label: 'Encerrado', tone: 'gold' },
  canceled: { label: 'Cancelado', tone: 'danger' },
} as const

export const unitOf = (t: string) => CHALLENGE_GOAL_LABELS[t as ChallengeGoalType]?.unit ?? ''
export const formatAmount = (v: number, t: string) => `${formatNumber(v, t.endsWith('km') ? 2 : 0)} ${unitOf(t)}`
export const period = (start: string, end: string) => `${formatDateOnly(start)} a ${formatDateOnly(end)}`

export function ChallengeStatusBadge({ status }: { status: string }) {
  const s = CHALLENGE_STATUS[status as keyof typeof CHALLENGE_STATUS]
  return <Badge tone={s.tone}>{s.label}</Badge>
}

export function daysLeftLabel(status: string, days: number) {
  if (status !== 'active') return null
  return days === 0 ? 'Último dia' : `${days} dia(s) restantes`
}
