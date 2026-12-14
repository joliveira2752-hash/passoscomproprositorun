import { cn as clsx } from '@/lib/cn'

export interface TabOption<T extends string> { value: T; label: string }

/** Abas em formato de botões (filtro de status/categoria). Acessível: role=tablist + aria-selected. */
export function SegmentedTabs<T extends string>({ options, value, onChange, label, className }: {
  options: TabOption<T>[]; value: T; onChange: (v: T) => void; label: string; className?: string
}) {
  return (
    <div role="tablist" aria-label={label} className={clsx('flex gap-1 overflow-x-auto rounded-xl border border-border bg-surface p-1', className)}>
      {options.map((o) => (
        <button key={o.value} type="button" role="tab" aria-selected={o.value === value} onClick={() => onChange(o.value)}
          className={clsx('min-h-touch shrink-0 rounded-lg px-4 text-sm font-medium transition-colors',
            o.value === value ? 'bg-gold text-bg' : 'text-muted hover:text-text')}>
          {o.label}
        </button>
      ))}
    </div>
  )
}
