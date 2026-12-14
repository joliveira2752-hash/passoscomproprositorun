import { format as dfFormat } from 'date-fns'
import { ptBR } from 'date-fns/locale'

/**
 * Formatadores pt-BR (seção 0.7): datas dd/mm/aaaa, horário 24h,
 * decimais com vírgula e fuso America/Cuiaba.
 */
export const APP_TIMEZONE = 'America/Cuiaba'

const numberFormatters = new Map<string, Intl.NumberFormat>()
function nf(min: number, max: number): Intl.NumberFormat {
  const key = `${min}-${max}`
  let f = numberFormatters.get(key)
  if (!f) {
    f = new Intl.NumberFormat('pt-BR', { minimumFractionDigits: min, maximumFractionDigits: max })
    numberFormatters.set(key, f)
  }
  return f
}

/** 12.5 → "12,5"; 1234.5 → "1.234,5" */
export function formatNumber(value: number, maxDecimals = 2, minDecimals = 0): string {
  return nf(minDecimals, maxDecimals).format(value)
}

/** 12.5 → "12,5 km" */
export function formatKm(value: number, maxDecimals = 2): string {
  return `${formatNumber(value, maxDecimals)} km`
}

/** Aceita "12,5", "12.5", " 12,50 " → 12.5 ; inválido → null */
export function parseDecimal(input: string): number | null {
  const normalized = input.trim().replace(/\s/g, '').replace(/\.(?=\d{3}(\D|$))/g, '').replace(',', '.')
  if (!/^\d+(\.\d+)?$/.test(normalized)) return null
  const n = Number(normalized)
  return Number.isFinite(n) ? n : null
}

/** Coordenadas e valores com sinal: "-12,543" ou "-12.543" → -12.543 (sem tratar ponto como milhar). */
export function parseSignedDecimal(input: string): number | null {
  const normalized = input.trim().replace(/\s/g, '').replace(',', '.')
  if (!/^-?\d+(\.\d+)?$/.test(normalized)) return null
  const n = Number(normalized)
  return Number.isFinite(n) ? n : null
}

/** Segundos → "1:02:05" ou "42:10" */
export function formatDuration(totalSeconds: number): string {
  const s = Math.max(0, Math.round(totalSeconds))
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const sec = s % 60
  const mm = String(m).padStart(h > 0 ? 2 : 1, '0')
  const ss = String(sec).padStart(2, '0')
  return h > 0 ? `${h}:${mm}:${ss}` : `${mm}:${ss}`
}

export function toDurationSeconds(hours: number, minutes: number, seconds: number): number {
  return Math.round(hours) * 3600 + Math.round(minutes) * 60 + Math.round(seconds)
}

/** Ritmo em s/km (mesma fórmula da coluna gerada no banco). */
export function paceSecondsPerKm(durationSeconds: number, distanceKm: number): number | null {
  if (!(distanceKm > 0) || !(durationSeconds > 0)) return null
  return durationSeconds / distanceKm
}

/** 360 → "6:00 /km" */
export function formatPace(secondsPerKm: number | null | undefined): string {
  if (secondsPerKm == null || !Number.isFinite(secondsPerKm) || secondsPerKm <= 0) return '—'
  const total = Math.round(secondsPerKm)
  const m = Math.floor(total / 60)
  const s = total % 60
  return `${m}:${String(s).padStart(2, '0')} /km`
}

/** Faixa de ritmo plausível (2:30–20:00 /km). Fora dela: aviso, não bloqueio. */
export const PACE_WARNING_MIN = 150
export const PACE_WARNING_MAX = 1200
export function isPaceUnusual(secondsPerKm: number | null): boolean {
  return secondsPerKm != null && (secondsPerKm < PACE_WARNING_MIN || secondsPerKm > PACE_WARNING_MAX)
}

// --- Datas no fuso da comunidade ------------------------------------------------

const partsFormatter = new Intl.DateTimeFormat('en-CA', {
  timeZone: APP_TIMEZONE,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
  hourCycle: 'h23',
})

/** Converte um instante para um Date "de parede" no fuso America/Cuiaba (só para formatação). */
export function toAppZone(date: Date | string): Date {
  const d = typeof date === 'string' ? new Date(date) : date
  const p = Object.fromEntries(partsFormatter.formatToParts(d).map((x) => [x.type, x.value]))
  return new Date(Number(p.year), Number(p.month) - 1, Number(p.day), Number(p.hour), Number(p.minute), Number(p.second))
}

/** "AAAA-MM-DD" de hoje no fuso da comunidade (mesmo critério de app_today() no banco). */
export function appTodayISO(now: Date = new Date()): string {
  const z = toAppZone(now)
  return `${z.getFullYear()}-${String(z.getMonth() + 1).padStart(2, '0')}-${String(z.getDate()).padStart(2, '0')}`
}

/** Coluna DATE ("2026-03-09") → "09/03/2026" sem deslocamento de fuso. */
export function formatDateOnly(isoDate: string): string {
  const [y, m, d] = isoDate.split('-')
  return `${d}/${m}/${y}`
}

/** timestamptz → "09/03/2026" (no fuso da comunidade) */
export function formatDate(value: Date | string): string {
  return dfFormat(toAppZone(value), 'dd/MM/yyyy', { locale: ptBR })
}

/** timestamptz → "18:30" */
export function formatTime(value: Date | string): string {
  return dfFormat(toAppZone(value), 'HH:mm', { locale: ptBR })
}

/** timestamptz → "09/03/2026 às 18:30" */
export function formatDateTime(value: Date | string): string {
  return dfFormat(toAppZone(value), "dd/MM/yyyy 'às' HH:mm", { locale: ptBR })
}

/** timestamptz → "sábado, 9 de março" */
export function formatLongDate(value: Date | string): string {
  return dfFormat(toAppZone(value), "EEEE, d 'de' MMMM", { locale: ptBR })
}

/** Primeiro nome para saudações. */
export function firstName(fullName: string | null | undefined): string {
  return (fullName ?? '').trim().split(/\s+/)[0] ?? ''
}

/** Iniciais para avatar sem foto. */
export function initials(fullName: string | null | undefined): string {
  const parts = (fullName ?? '').trim().split(/\s+/).filter(Boolean)
  const first = parts[0]?.[0] ?? ''
  const last = parts.length > 1 ? (parts[parts.length - 1]?.[0] ?? '') : ''
  return (first + last).toUpperCase()
}

/** Máscara de telefone BR: (66) 99999-0000 / (66) 3544-0000 */
export function maskPhoneBR(input: string): string {
  const d = input.replace(/\D/g, '').slice(0, 11)
  if (d.length <= 2) return d.length ? `(${d}` : ''
  if (d.length <= 6) return `(${d.slice(0, 2)}) ${d.slice(2)}`
  if (d.length <= 10) return `(${d.slice(0, 2)}) ${d.slice(2, 6)}-${d.slice(6)}`
  return `(${d.slice(0, 2)}) ${d.slice(2, 7)}-${d.slice(7)}`
}

/** "2026-03-09T18:30" (campo datetime-local, hora de Cuiabá) → ISO UTC para o banco. */
export function localInputToISO(value: string): string {
  const [d = '', t = '00:00'] = value.split('T')
  const [y, m, da] = d.split('-').map(Number) as [number, number, number]
  const [h, mi] = t.split(':').map(Number) as [number, number]
  const asUtc = Date.UTC(y, m - 1, da, h, mi)
  const wall = toAppZone(new Date(asUtc))
  const wallUtc = Date.UTC(wall.getFullYear(), wall.getMonth(), wall.getDate(), wall.getHours(), wall.getMinutes())
  return new Date(asUtc - (wallUtc - asUtc)).toISOString()
}

/** timestamptz → valor para <input type="datetime-local"> na hora de Cuiabá. */
export function isoToLocalInput(value: string): string {
  return dfFormat(toAppZone(value), "yyyy-MM-dd'T'HH:mm")
}
