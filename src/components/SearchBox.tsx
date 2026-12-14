import { Search } from 'lucide-react'

export function SearchBox({ value, onChange, placeholder = 'Buscar por nome, e-mail ou cidade' }: { value: string; onChange: (v: string) => void; placeholder?: string }) {
  return (
    <div className="relative">
      <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted" aria-hidden />
      <input
        type="search"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        placeholder={placeholder}
        aria-label={placeholder}
        className="min-h-touch w-full rounded-lg border border-border bg-surface-2 pl-9 pr-3 text-[15px] placeholder:text-muted/70 focus:border-gold focus:outline-none focus:ring-1 focus:ring-gold"
      />
    </div>
  )
}
