import { describe, expect, it } from 'vitest'
import { createActivitySchema, minActivityDate } from './schemas'

const base = { activityDate: '2026-03-10', distance: '5,2', hours: '', minutes: '30', seconds: '', activityType: 'run', eventId: '', notes: '', memberId: '', approveNow: false }
const schema = createActivitySchema(60, () => '2026-03-10')
const msg = (v: object) => { const r = schema.safeParse({ ...base, ...v }); return r.success ? null : r.error.issues[0]?.message }

describe('createActivitySchema', () => {
  it('aceita registro válido e converte o tempo', () => {
    const r = schema.safeParse(base)
    expect(r.success).toBe(true)
    if (r.success) expect([r.data.hours, r.data.minutes, r.data.seconds]).toEqual([0, 30, 0])
  })
  it('rejeita data futura e além do limite retroativo', () => {
    expect(msg({ activityDate: '2026-03-11' })).toMatch(/futura/)
    expect(msg({ activityDate: '2025-12-01' })).toMatch(/60 dias/)
    expect(msg({ activityDate: minActivityDate('2026-03-10', 60) })).toBeNull()
  })
  it('valida a distância (vírgula, > 0, ≤ 100, 2 casas)', () => {
    expect(msg({ distance: '0' })).toMatch(/maior que zero/)
    expect(msg({ distance: '100,01' })).toMatch(/Máximo/)
    expect(msg({ distance: '5,123' })).toMatch(/2 casas/)
    expect(msg({ distance: 'abc' })).toMatch(/número/)
    expect(msg({ distance: '100' })).toBeNull()
  })
  it('exige duração positiva e até 24 h', () => {
    expect(msg({ minutes: '' })).toMatch(/duração/i)
    expect(msg({ hours: '24', minutes: '1' })).toMatch(/24 horas/)
    expect(msg({ minutes: '60' })).toMatch(/máximo 59/i)
  })
  it('evento é obrigatório para o tipo "event"', () => {
    expect(msg({ activityType: 'event' })).toMatch(/evento/i)
    expect(msg({ activityType: 'event', eventId: 'x' })).toBeNull()
  })
})
