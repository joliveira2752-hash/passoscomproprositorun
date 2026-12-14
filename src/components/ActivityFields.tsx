import type { FieldErrors, UseFormRegister, UseFormWatch } from 'react-hook-form'
import { AlertTriangle } from 'lucide-react'
import { Input, Select, Textarea } from '@/components/ui'
import { ACTIVITY_TYPES, ACTIVITY_TYPE_LABELS, LIMITS, type ActivityType } from '@/lib/constants'
import { appTodayISO, formatDateTime, formatPace, isPaceUnusual, paceSecondsPerKm, parseDecimal, toDurationSeconds } from '@/lib/format'
import { minActivityDate, type ActivityFormInput } from '@/lib/schemas'
import type { EventOption } from '@/services/activities'

interface Props {
  register: UseFormRegister<ActivityFormInput>
  watch: UseFormWatch<ActivityFormInput>
  errors: FieldErrors<ActivityFormInput>
  events: EventOption[]
  limitDays: number
}

const num = (v: unknown) => {
  const n = Number(String(v ?? '').trim())
  return Number.isFinite(n) ? n : 0
}

/** Ritmo calculado em tempo real (mesma fórmula da coluna gerada no banco). */
export function useLivePace(distance: string | undefined, h: unknown, m: unknown, s: unknown) {
  const km = parseDecimal(distance ?? '')
  const total = toDurationSeconds(num(h), num(m), num(s))
  const pace = km && km > 0 ? paceSecondsPerKm(total, km) : null
  return { pace, unusual: isPaceUnusual(pace) }
}

/** Campos comuns do registro/edição. Teclado numérico nos campos de distância e tempo. */
export function ActivityFields({ register, watch, errors, events, limitDays }: Props) {
  const today = appTodayISO()
  const type = watch('activityType') as ActivityType
  const { pace, unusual } = useLivePace(watch('distance'), watch('hours'), watch('minutes'), watch('seconds'))
  const notesLen = (watch('notes') ?? '').length

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-2 gap-3">
        <Input label="Distância (km)" required inputMode="decimal" autoComplete="off" placeholder="5,2" autoFocus
          error={errors.distance?.message} {...register('distance')} />
        <Input label="Data" type="date" required min={minActivityDate(today, limitDays)} max={today}
          error={errors.activityDate?.message} {...register('activityDate')} />
      </div>

      <fieldset>
        <legend className="mb-1.5 text-sm font-medium">Duração<span className="ml-0.5 text-gold" aria-hidden>*</span></legend>
        <div className="grid grid-cols-3 gap-3">
          <Input label="Horas" inputMode="numeric" maxLength={2} placeholder="0" error={errors.hours?.message} {...register('hours')} />
          <Input label="Minutos" inputMode="numeric" maxLength={2} placeholder="30" error={errors.minutes?.message} {...register('minutes')} />
          <Input label="Segundos" inputMode="numeric" maxLength={2} placeholder="0" error={errors.seconds?.message} {...register('seconds')} />
        </div>
      </fieldset>

      <div className="rounded-lg border border-border bg-surface-2 px-4 py-3" aria-live="polite">
        <p className="text-xs uppercase tracking-wider text-muted">Ritmo calculado</p>
        <p className="tabular font-display text-2xl font-semibold text-text">{formatPace(pace)}</p>
        {unusual && (
          <p className="mt-1 flex items-center gap-1.5 text-sm text-warning">
            <AlertTriangle className="h-4 w-4" aria-hidden /> Confira distância e tempo.
          </p>
        )}
      </div>

      <Select label="Tipo" required error={errors.activityType?.message} {...register('activityType')}>
        {ACTIVITY_TYPES.map((t) => <option key={t} value={t}>{ACTIVITY_TYPE_LABELS[t]}</option>)}
      </Select>

      {(type === 'event' || watch('eventId')) && (
        <Select label="Evento relacionado" required={type === 'event'} error={errors.eventId?.message}
          hint={events.length === 0 ? 'Nenhum evento recente cadastrado.' : undefined} {...register('eventId')}>
          <option value="">{type === 'event' ? 'Escolha o evento…' : 'Nenhum'}</option>
          {events.map((e) => <option key={e.id} value={e.id}>{e.title} — {formatDateTime(e.starts_at)}</option>)}
        </Select>
      )}

      <Textarea label="Observações (opcional)" rows={2} maxLength={LIMITS.activityNotes}
        hint={`${notesLen}/${LIMITS.activityNotes}`} error={errors.notes?.message} {...register('notes')} />
    </div>
  )
}
