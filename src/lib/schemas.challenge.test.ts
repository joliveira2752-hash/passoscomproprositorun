import { describe, expect, it } from 'vitest'
import { challengeSchema, eventSchema } from './schemas'

const ch = { title: 'Rumo aos 100 km', description: '', goalType: 'collective_km', goalValue: '100,5', startDate: '2026-03-01', endDate: '2026-03-31', requiresEnrollment: false }
const msg = (s: { safeParse: (v: unknown) => { success: boolean; error?: { issues: { message: string }[] } } }, v: object) => { const r = s.safeParse(v); return r.success ? null : r.error?.issues[0]?.message }

describe('challengeSchema', () => {
  it('aceita desafio válido', () => expect(msg(challengeSchema, ch)).toBeNull())
  it('recusa meta inválida e data final anterior', () => {
    expect(msg(challengeSchema, { ...ch, goalValue: '0' })).toMatch(/maior que zero/)
    expect(msg(challengeSchema, { ...ch, goalValue: 'abc' })).toMatch(/maior que zero/)
    expect(msg(challengeSchema, { ...ch, endDate: '2026-02-01' })).toMatch(/posterior/)
  })
  it('metas de contagem exigem inteiro', () => {
    expect(msg(challengeSchema, { ...ch, goalType: 'activity_count', goalValue: '2,5' })).toMatch(/inteiro/)
    expect(msg(challengeSchema, { ...ch, goalType: 'activity_count', goalValue: '10' })).toBeNull()
  })
})

describe('eventSchema', () => {
  const ev = { title: 'Treino de sábado', description: '', instructions: '', startsAt: '2026-03-07T06:00', endsAt: '', location: 'Praça', address: '', latitude: '', longitude: '', plannedDistance: '', eventType: 'group_training', capacity: '', visibility: 'members' }
  it('aceita evento mínimo', () => expect(msg(eventSchema, ev)).toBeNull())
  it('término depois do início e coordenadas em par', () => {
    expect(msg(eventSchema, { ...ev, endsAt: '2026-03-07T05:00' })).toMatch(/depois do início/)
    expect(msg(eventSchema, { ...ev, latitude: '-12,5' })).toMatch(/juntas/)
    expect(msg(eventSchema, { ...ev, latitude: '-12,5', longitude: '-55,7' })).toBeNull()
  })
  it('limite de vagas deve ser positivo', () => expect(msg(eventSchema, { ...ev, capacity: '0' })).toMatch(/maior que zero/))
})
