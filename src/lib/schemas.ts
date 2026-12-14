import { z } from 'zod'
import { LIMITS } from './constants'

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
