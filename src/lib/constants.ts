/** Rótulos em português para os valores de lista fechada do banco. */

export const COMMUNITY = {
  name: 'Passos com Propósito Run',
  city: 'Sorriso, MT',
  tagline: 'Não importa o ritmo. Importa caminhar juntos.',
  signature: 'Mais que quilômetros. Pessoas, histórias e conquistas compartilhadas.',
  heroTitle: 'Cada passo tem um propósito.',
  heroText: 'Somos uma comunidade de pessoas que acreditam que juntos podemos ir mais longe.',
} as const

export const ROLES = ['member', 'organizer', 'admin', 'owner'] as const
export type Role = (typeof ROLES)[number]
export const ROLE_LABELS: Record<Role, string> = {
  member: 'Integrante',
  organizer: 'Organizador',
  admin: 'Administrador',
  owner: 'Responsável (owner)',
}
export const ROLE_RANK: Record<Role, number> = { member: 1, organizer: 2, admin: 3, owner: 4 }

export const MEMBERSHIP_STATUSES = ['pending', 'approved', 'rejected', 'suspended'] as const
export type MembershipStatus = (typeof MEMBERSHIP_STATUSES)[number]
export const MEMBERSHIP_STATUS_LABELS: Record<MembershipStatus, string> = {
  pending: 'Em análise',
  approved: 'Aprovado',
  rejected: 'Recusado',
  suspended: 'Suspenso',
}

export const PERMISSIONS = [
  'members.approve',
  'members.manage',
  'events.manage',
  'attendance.manage',
  'activities.register_for_others',
  'activities.review',
  'challenges.manage',
  'posts.moderate',
  'gallery.manage',
  'settings.manage',
] as const
export type Permission = (typeof PERMISSIONS)[number]
export const PERMISSION_LABELS: Record<Permission, string> = {
  'members.approve': 'Aprovar/rejeitar cadastros',
  'members.manage': 'Editar, suspender e reativar integrantes',
  'events.manage': 'Criar, editar e cancelar eventos',
  'attendance.manage': 'Registrar presença efetiva',
  'activities.register_for_others': 'Registrar atividade para outro integrante',
  'activities.review': 'Aprovar, rejeitar e corrigir atividades',
  'challenges.manage': 'Gerenciar desafios e conquistas',
  'posts.moderate': 'Publicar comunicados e moderar o mural',
  'gallery.manage': 'Enviar e publicar fotos',
  'settings.manage': 'Alterar configurações gerais',
}

export const ACTIVITY_TYPES = ['run', 'walk', 'group_training', 'event'] as const
export type ActivityType = (typeof ACTIVITY_TYPES)[number]
export const ACTIVITY_TYPE_LABELS: Record<ActivityType, string> = {
  run: 'Corrida',
  walk: 'Caminhada',
  group_training: 'Treino coletivo',
  event: 'Participação em evento',
}

export const REVIEW_STATUSES = ['pending', 'approved', 'rejected'] as const
export type ReviewStatus = (typeof REVIEW_STATUSES)[number]
export const REVIEW_STATUS_LABELS: Record<ReviewStatus, string> = {
  pending: 'Em análise',
  approved: 'Aprovada',
  rejected: 'Rejeitada',
}

export const EVENT_TYPES = ['group_training', 'long_run', 'street_race', 'social', 'other'] as const
export type EventType = (typeof EVENT_TYPES)[number]
export const EVENT_TYPE_LABELS: Record<EventType, string> = {
  group_training: 'Treino coletivo',
  long_run: 'Longão',
  street_race: 'Corrida de rua',
  social: 'Encontro social',
  other: 'Outro',
}

export const EVENT_STATUS_LABELS = {
  scheduled: 'Agendado',
  completed: 'Realizado',
  canceled: 'Cancelado',
} as const

export const CHALLENGE_GOAL_TYPES = ['collective_km', 'individual_km', 'activity_count', 'attendance_count'] as const
export type ChallengeGoalType = (typeof CHALLENGE_GOAL_TYPES)[number]
export const CHALLENGE_GOAL_LABELS: Record<ChallengeGoalType, { label: string; unit: string }> = {
  collective_km: { label: 'Quilômetros coletivos', unit: 'km' },
  individual_km: { label: 'Quilômetros individuais', unit: 'km' },
  activity_count: { label: 'Número de atividades', unit: 'atividades' },
  attendance_count: { label: 'Presenças efetivas', unit: 'presenças' },
}

export const POST_TYPE_LABELS = {
  announcement: 'Comunicado',
  story: 'História',
  photo: 'Foto',
  event_result: 'Resultado de evento',
  achievement: 'Conquista',
  organizer_message: 'Mensagem da organização',
} as const

/** Limites compartilhados com o banco (CHECK) e com os formulários (Zod). */
export const LIMITS = {
  bio: 280,
  activityNotes: 500,
  commentContent: 500,
  distanceKmMax: 100,
  passwordMin: 8,
  imageMaxBytes: 8 * 1024 * 1024,
  imageMaxWidth: 1920,
  imageMimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
} as const
