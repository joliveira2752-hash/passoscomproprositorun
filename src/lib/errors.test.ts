import { describe, expect, it } from 'vitest'
import { translateError } from './errors'

describe('translateError', () => {
  it('traduz violação de permissão', () => {
    expect(translateError({ code: '42501', message: 'permission denied for table profiles' }))
      .toBe('Você não tem permissão para esta ação.')
    expect(translateError({ code: '42501', message: 'new row violates row-level security policy' }))
      .toBe('Você não tem permissão para esta ação.')
  })
  it('repassa mensagens em português do banco', () => {
    expect(translateError({ code: '23514', message: 'A data da atividade não pode ser futura.' }))
      .toBe('A data da atividade não pode ser futura.')
  })
  it('esconde mensagens técnicas em inglês', () => {
    expect(translateError({ code: '23514', message: 'new row violates check constraint "x"' }))
      .toBe('Algum dado informado é inválido. Confira os campos.')
    expect(translateError(new Error('boom'))).toBe('Algo deu errado. Tente novamente em instantes.')
  })
  it('traduz erros de autenticação', () => {
    expect(translateError({ message: 'Invalid login credentials' })).toBe('E-mail ou senha incorretos.')
  })
})
