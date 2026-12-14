import { Link } from 'react-router-dom'
import { cn } from '@/lib/cn'

/** Logo oficial (fundo preto fundido ao fundo da página) + nome. */
export function BrandLogo({ className, alt = 'Passos com Propósito Run' }: { className?: string; alt?: string }) {
  return (
    <img
      src="/brand/logo-256.webp"
      srcSet="/brand/logo-256.webp 256w, /brand/logo.webp 640w"
      sizes="(min-width: 768px) 96px, 64px"
      alt={alt}
      width={256}
      height={256}
      decoding="async"
      className={cn('logo-blend select-none', className)}
    />
  )
}

export function BrandLink({ to = '/', compact = false, className }: { to?: string; compact?: boolean; className?: string }) {
  return (
    <Link to={to} className={cn('flex min-h-touch items-center gap-2.5', className)} aria-label="Passos com Propósito Run — início">
      <BrandLogo className="h-10 w-10 shrink-0 sm:h-11 sm:w-11" alt="" />
      {!compact && (
        <span className="font-display text-[15px] font-semibold uppercase leading-[1.05] tracking-display text-text">
          Passos com Propósito
          <span className="block text-[11px] tracking-[0.35em] text-gold">Run</span>
        </span>
      )}
    </Link>
  )
}
