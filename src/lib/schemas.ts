import { z } from 'zod'
import { LIMITS } from './constants'
import { appTodayISO, parseDecimal, parseSignedDecimal } from './format'

/** Limites idênticos aos do banco (CHECK) — seção 18. */
const phone = z
  .string()
  .trim()
  .max(20)
  .refine((v) => v === '' || /^\(\d{2}\) \d{4,5}-\d{4}$/.test(v), 'Informe um telefone válido, ex.: (66) 99999-0000')

export const signUpSchema = z
  .object({
    fullName: z.string().trim().min(2, 'Informe seu nome completo.').max(120, 'Máximo de 120 caracteres.')
      .refine((v) => v.split(/\s+/).length >= 2, 'Informe nome e sobrenome.'),
    email: z.string().trim().toLowerCase().email('Informe um e-mail válido.').max(254),
    password: z.string().min(LIMITS.passwordMin, `A senha deve ter pelo menos ${LIMITS.passwordMin} caracteres.`).max(72, 'Máximo de 72 caracteres.'),
    confirmPassword: z.string(),
    phone,
    city: z.string().trim().min(2, 'Informe sua cidade.').max(80),
    bio: z.string().trim().max(LIMITS.bio, `Máximo de ${LIMITS.bio} caracteres.`),
    message: z.string().trim().max(1000, 'Máximo de 1000 caracteres.'),
    acceptTerms: z.boolean().refine((v) => v, 'É necessário aceitar os termos e a política de privacidade.'),
  })
  .refine((d) => d.password === d.confirmPassword, { message: 'As senhas não conferem.', path: ['confirmPassword'] })
export type SignUpValues = z.infer<typeof signUpSchema>

export const signInSchema = z.object({
  email: z.string().trim().toLowerCase().email('Informe um e-mail válido.'),
  password: z.string().min(1, 'Informe sua senha.'),
})
export type SignInValues = z.infer<typeof signInSchema>

export const forgotPasswordSchema = z.object({ email: signInSchema.shape.email })
export type ForgotPasswordValues = z.infer<typeof forgotPasswordSchema>

export const newPasswordSchema = z
  .object({
    password: signUpSchema.innerType().shape.password,
    confirmPassword: z.string(),
  })
  .refine((d) => d.password === d.confirmPassword, { message: 'As senhas não conferem.', path: ['confirmPassword'] })
export type NewPasswordValues = z.infer<typeof newPasswordSchema>

export const profileSchema = z.object({
  fullName: signUpSchema.innerType().shape.fullName,
  phone,
  city: signUpSchema.innerType().shape.city,
  bio: signUpSchema.innerType().shape.bio,
  showPublicProfile: z.boolean(),
  showInRanking: z.boolean(),
  photoConsent: z.boolean(),
})
export type ProfileValues = z.infer<typeof profileSchema>

export const reasonSchema = z.string().trim().min(3, 'Informe o motivo (mínimo de 3 caracteres).').max(500)

// --- Atividades (seção 9) ----------------------------------------------------------
const isoDate = /^\d{4}-\d{2}-\d{2}$/
function addDaysISO(iso: string, days: number): string {
  const [y, m, d] = iso.split('-').map(Number) as [number, number, number]
  const dt = new Date(Date.UTC(y, m - 1, d + days))
  return dt.toISOString().slice(0, 10)
}
export const minActivityDate = (today: string, limitDays: number) => addDaysISO(today, -limitDays)

const intField = (max: number, label: string) =>
  z.string().trim().regex(/^\d{0,2}$/, `${label}: use apenas números.`).transform((v) => (v === '' ? 0 : Number(v)))
    .refine((n) => n <= max, `${label}: máximo ${max}.`)

/** Mesmos limites do banco: data ≤ hoje e ≥ hoje − limite; 0 < km ≤ 100 (2 casas); 0 < duração ≤ 24 h. */
export function createActivitySchema(limitDays: number, today: () => string = () => appTodayISO()) {
  return z
    .object({
      activityDate: z.string().regex(isoDate, 'Informe a data.'),
      distance: z.string().trim().min(1, 'Informe a distância.'),
      hours: intField(24, 'Horas'),
      minutes: intField(59, 'Minutos'),
      seconds: intField(59, 'Segundos'),
      activityType: z.enum(['run', 'walk', 'group_training', 'event']),
      eventId: z.string(),
      notes: z.string().trim().max(LIMITS.activityNotes, `Máximo de ${LIMITS.activityNotes} caracteres.`),
      memberId: z.string(),
      approveNow: z.boolean(),
    })
    .superRefine((v, ctx) => {
      const t = today()
      if (v.activityDate > t) ctx.addIssue({ code: 'custom', path: ['activityDate'], message: 'A data não pode ser futura.' })
      else if (v.activityDate < minActivityDate(t, limitDays))
        ctx.addIssue({ code: 'custom', path: ['activityDate'], message: `Só é possível registrar atividades dos últimos ${limitDays} dias.` })
      const km = parseDecimal(v.distance)
      if (km === null) ctx.addIssue({ code: 'custom', path: ['distance'], message: 'Informe um número, ex.: 5,2.' })
      else if (km <= 0) ctx.addIssue({ code: 'custom', path: ['distance'], message: 'A distância deve ser maior que zero.' })
      else if (km > LIMITS.distanceKmMax) ctx.addIssue({ code: 'custom', path: ['distance'], message: `Máximo de ${LIMITS.distanceKmMax} km.` })
      else if (Math.abs(km * 100 - Math.round(km * 100)) > 1e-6) ctx.addIssue({ code: 'custom', path: ['distance'], message: 'Use no máximo 2 casas decimais.' })
      const total = v.hours * 3600 + v.minutes * 60 + v.seconds
      if (total <= 0) ctx.addIssue({ code: 'custom', path: ['minutes'], message: 'Informe a duração.' })
      else if (total > 86400) ctx.addIssue({ code: 'custom', path: ['hours'], message: 'A duração máxima é de 24 horas.' })
      if (v.activityType === 'event' && !v.eventId)
        ctx.addIssue({ code: 'custom', path: ['eventId'], message: 'Escolha o evento.' })
    })
}
export type ActivityFormInput = z.input<ReturnType<typeof createActivitySchema>>
export type ActivityFormValues = z.output<ReturnType<typeof createActivitySchema>>

// ---- Eventos ---------------------------------------------------------------------
const optionalNumber = (label: string, min: number, max: number, decimals: number, signed = false) =>
  z.string().trim().superRefine((v, ctx) => {
    if (v === '') return
    const n = signed ? parseSignedDecimal(v) : parseDecimal(v)
    if (n === null) ctx.addIssue({ code: 'custom', message: `${label}: informe um número.` })
    else if (n < min || n > max) ctx.addIssue({ code: 'custom', message: `${label}: entre ${min} e ${max}.` })
    else if (Math.abs(n * 10 ** decimals - Math.round(n * 10 ** decimals)) > 1e-6)
      ctx.addIssue({ code: 'custom', message: `${label}: no máximo ${decimals} casas decimais.` })
  })

export const eventSchema = z
  .object({
    title: z.string().trim().min(3, 'Informe o nome (mínimo de 3 caracteres).').max(120),
    description: z.string().trim().max(4000, 'Máximo de 4000 caracteres.'),
    instructions: z.string().trim().max(2000, 'Máximo de 2000 caracteres.'),
    startsAt: z.string().min(1, 'Informe data e horário.'),
    endsAt: z.string(),
    location: z.string().trim().min(2, 'Informe o local.').max(160),
    address: z.string().trim().max(300),
    latitude: optionalNumber('Latitude', -90, 90, 6, true),
    longitude: optionalNumber('Longitude', -180, 180, 6, true),
    plannedDistance: optionalNumber('Distância', 0.01, 300, 2),
    eventType: z.enum(['group_training', 'long_run', 'street_race', 'social', 'other']),
    capacity: z.string().trim().regex(/^\d{0,5}$/, 'Use apenas números.'),
    visibility: z.enum(['public', 'members']),
  })
  .superRefine((v, ctx) => {
    if (v.endsAt && v.startsAt && v.endsAt <= v.startsAt)
      ctx.addIssue({ code: 'custom', path: ['endsAt'], message: 'O término deve ser depois do início.' })
    if (v.capacity !== '' && Number(v.capacity) < 1)
      ctx.addIssue({ code: 'custom', path: ['capacity'], message: 'O limite deve ser maior que zero (ou deixe em branco).' })
    if ((v.latitude === '') !== (v.longitude === ''))
      ctx.addIssue({ code: 'custom', path: ['latitude'], message: 'Informe latitude e longitude juntas.' })
  })
export type EventFormValues = z.infer<typeof eventSchema>

// ---- Desafios e conquistas ------------------------------------------------------------
export const challengeSchema = z
  .object({
    title: z.string().trim().min(3, 'Informe o título (mínimo de 3 caracteres).').max(120),
    description: z.string().trim().max(4000, 'Máximo de 4000 caracteres.'),
    goalType: z.enum(['collective_km', 'individual_km', 'activity_count', 'attendance_count']),
    goalValue: z.string().trim().min(1, 'Informe a meta.'),
    startDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Informe a data inicial.'),
    endDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Informe a data final.'),
    requiresEnrollment: z.boolean(),
  })
  .superRefine((v, ctx) => {
    const n = parseDecimal(v.goalValue)
    if (n === null || n <= 0) ctx.addIssue({ code: 'custom', path: ['goalValue'], message: 'A meta deve ser um número maior que zero.' })
    else if (n > 1_000_000) ctx.addIssue({ code: 'custom', path: ['goalValue'], message: 'Meta muito alta.' })
    else if (v.goalType !== 'collective_km' && v.goalType !== 'individual_km' && !Number.isInteger(n))
      ctx.addIssue({ code: 'custom', path: ['goalValue'], message: 'Use um número inteiro para esta meta.' })
    if (v.startDate && v.endDate && v.endDate < v.startDate)
      ctx.addIssue({ code: 'custom', path: ['endDate'], message: 'A data final deve ser igual ou posterior à inicial.' })
  })
export type ChallengeFormValues = z.infer<typeof challengeSchema>

export const achievementSchema = z.object({
  title: z.string().trim().min(2, 'Informe o título.').max(80),
  description: z.string().trim().max(300, 'Máximo de 300 caracteres.'),
  achievementType: z.enum(['total_km', 'activity_count', 'attendance_count', 'challenge_completed']),
  threshold: z.string().trim().min(1, 'Informe o valor.').refine((v) => { const n = parseDecimal(v); return n !== null && n > 0 }, 'Informe um número maior que zero.'),
  sortOrder: z.string().trim().regex(/^-?\d{1,4}$/, 'Use um número inteiro.'),
  isActive: z.boolean(),
})
export type AchievementFormValues = z.infer<typeof achievementSchema>
