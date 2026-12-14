import { describe, expect, it } from 'vitest'
import {
  appTodayISO, firstName, isoToLocalInput, localInputToISO, formatDate, formatDateOnly, formatDateTime, formatDuration, formatKm,
  formatNumber, formatPace, formatTime, initials, isPaceUnusual, maskPhoneBR, paceSecondsPerKm,
  parseDecimal, toDurationSeconds,
} from './format'

describe('números pt-BR', () => {
  it('usa vírgula decimal e ponto de milhar', () => {
    expect(formatNumber(12.5)).toBe('12,5')
    expect(formatNumber(1234.56)).toBe('1.234,56')
    expect(formatKm(12.5)).toBe('12,5 km')
  })
  it('interpreta entrada com vírgula ou ponto', () => {
    expect(parseDecimal('12,5')).toBe(12.5)
    expect(parseDecimal('12.50')).toBe(12.5)
    expect(parseDecimal(' 5 ')).toBe(5)
    expect(parseDecimal('abc')).toBeNull()
    expect(parseDecimal('1,2,3')).toBeNull()
  })
})

describe('ritmo e duração', () => {
  it('calcula ritmo igual à coluna gerada do banco', () => {
    expect(paceSecondsPerKm(1800, 5)).toBe(360)
    expect(formatPace(360)).toBe('6:00 /km')
    expect(formatPace(paceSecondsPerKm(3125, 10))).toBe('5:13 /km')
    expect(paceSecondsPerKm(100, 0)).toBeNull()
    expect(formatPace(null)).toBe('—')
  })
  it('sinaliza ritmos fora de 2:30–20:00 /km', () => {
    expect(isPaceUnusual(149)).toBe(true)
    expect(isPaceUnusual(150)).toBe(false)
    expect(isPaceUnusual(1200)).toBe(false)
    expect(isPaceUnusual(1201)).toBe(true)
  })
  it('formata e converte durações', () => {
    expect(toDurationSeconds(1, 2, 5)).toBe(3725)
    expect(formatDuration(3725)).toBe('1:02:05')
    expect(formatDuration(2530)).toBe('42:10')
  })
})

describe('datas no fuso America/Cuiaba (UTC-4)', () => {
  it('formata dd/mm/aaaa e 24h', () => {
    expect(formatDate('2026-03-09T21:30:00Z')).toBe('09/03/2026')
    expect(formatTime('2026-03-09T21:30:00Z')).toBe('17:30')
    expect(formatDateTime('2026-03-09T21:30:00Z')).toBe('09/03/2026 às 17:30')
  })
  it('vira o dia pelo fuso da comunidade, não pelo UTC', () => {
    // 02:00 UTC do dia 10 = 22:00 do dia 09 em Cuiabá
    expect(formatDate('2026-03-10T02:00:00Z')).toBe('09/03/2026')
    expect(appTodayISO(new Date('2026-03-10T02:00:00Z'))).toBe('2026-03-09')
  })
  it('formata colunas DATE sem deslocamento', () => {
    expect(formatDateOnly('2026-01-01')).toBe('01/01/2026')
  })
})

describe('textos', () => {
  it('nomes e telefone', () => {
    expect(firstName('  Maria  da Silva ')).toBe('Maria')
    expect(initials('Maria da Silva')).toBe('MS')
    expect(maskPhoneBR('66999990000')).toBe('(66) 99999-0000')
    expect(maskPhoneBR('6635440000')).toBe('(66) 3544-0000')
  })
})

describe('fuso de Cuiabá (UTC−4)', () => {
  it('converte hora local do formulário para UTC e volta', () => {
    expect(localInputToISO('2026-03-09T18:30')).toBe('2026-03-09T22:30:00.000Z')
    expect(isoToLocalInput('2026-03-09T22:30:00.000Z')).toBe('2026-03-09T18:30')
    expect(localInputToISO('2026-03-09T23:30')).toBe('2026-03-10T03:30:00.000Z')
  })
})
