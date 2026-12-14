import { initials } from '@/lib/format'
import { cn } from '@/lib/cn'

const sizes = { sm: 'h-8 w-8 text-xs', md: 'h-10 w-10 text-sm', lg: 'h-16 w-16 text-lg', xl: 'h-24 w-24 text-2xl' }

/** Foto (URL já assinada/pública) ou iniciais. */
export function Avatar({ name, src, size = 'md', className }: {
  name: string | null | undefined
  src?: string | null
  size?: keyof typeof sizes
  className?: string
}) {
  const label = name ?? 'Integrante'
  return src ? (
    <img src={src} alt={label} loading="lazy" className={cn('shrink-0 rounded-full border border-border object-cover', sizes[size], className)} />
  ) : (
    <span
      role="img"
      aria-label={label}
      className={cn('grid shrink-0 place-items-center rounded-full border border-gold/30 bg-surface-2 font-display font-semibold text-gold', sizes[size], className)}
    >
      {initials(name) || '•'}
    </span>
  )
}
