import { describe, expect, it } from 'vitest'
import { newPasswordSchema, signInSchema, signUpSchema } from './schemas'

const valid = {
  fullName: 'Maria da Silva', email: ' MARIA@Exemplo.com ', password: 'senha1234', confirmPassword: 'senha1234',
  phone: '(66) 99999-0000', city: 'Sorriso', bio: '', message: '', acceptTerms: true,
}

describe('signUpSchema', () => {
  it('aceita um cadastro válido e normaliza o e-mail', () => {
    const r = signUpSchema.safeParse(valid)
    expect(r.success).toBe(true)
    if (r.success) expect(r.data.email).toBe('maria@exemplo.com')
  })
  it('exige nome e sobrenome, e-mail válido e senha de 8+', () => {
    expect(signUpSchema.safeParse({ ...valid, fullName: 'Maria' }).success).toBe(false)
    expect(signUpSchema.safeParse({ ...valid, email: 'x' }).success).toBe(false)
    expect(signUpSchema.safeParse({ ...valid, password: '1234567', confirmPassword: '1234567' }).success).toBe(false)
  })
  it('confere as senhas', () => {
    const r = signUpSchema.safeParse({ ...valid, confirmPassword: 'outra-senha' })
    expect(r.success).toBe(false)
    if (!r.success) expect(r.error.issues[0]?.path).toEqual(['confirmPassword'])
  })
  it('exige aceite dos termos', () => {
    expect(signUpSchema.safeParse({ ...valid, acceptTerms: false }).success).toBe(false)
  })
  it('limita bio a 280 e valida telefone (opcional)', () => {
    expect(signUpSchema.safeParse({ ...valid, bio: 'a'.repeat(281) }).success).toBe(false)
    expect(signUpSchema.safeParse({ ...valid, bio: 'a'.repeat(280) }).success).toBe(true)
    expect(signUpSchema.safeParse({ ...valid, phone: '' }).success).toBe(true)
    expect(signUpSchema.safeParse({ ...valid, phone: '123' }).success).toBe(false)
  })
})

describe('outros formulários', () => {
  it('login e nova senha', () => {
    expect(signInSchema.safeParse({ email: 'a@b.co', password: 'x' }).success).toBe(true)
    expect(signInSchema.safeParse({ email: 'a@b.co', password: '' }).success).toBe(false)
    expect(newPasswordSchema.safeParse({ password: 'curta', confirmPassword: 'curta' }).success).toBe(false)
    expect(newPasswordSchema.safeParse({ password: 'senha1234', confirmPassword: 'senha1234' }).success).toBe(true)
  })
})
