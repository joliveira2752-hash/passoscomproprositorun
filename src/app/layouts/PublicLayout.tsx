import { useCallback, useState } from 'react'
import { Link, NavLink, Outlet } from 'react-router-dom'
import { Menu, X } from 'lucide-react'
import { BrandLink, BrandLogo } from '@/components/Brand'
import { ConnectionBanner } from '@/components/ConnectionBanner'
import { ButtonLink } from '@/components/ui'
import { publicNav } from '@/app/navigation'
import { COMMUNITY } from '@/lib/constants'
import { useOverlay } from '@/hooks/useOverlay'
import { useAuth } from '@/hooks/useAuth'
import { cn } from '@/lib/cn'

export function PublicLayout() {
  const [open, setOpen] = useState(false)
  const close = useCallback(() => setOpen(false), [])
  useOverlay(open, close)
  const { session, profile } = useAuth()
  const areaLink = !session ? null : profile?.membership_status === 'approved' ? '/app' : '/status'

  return (
    <div className="flex min-h-dvh flex-col">
      <a href="#conteudo" className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-[70] focus:rounded focus:bg-gold focus:px-3 focus:py-2 focus:text-bg">
        Pular para o conteúdo
      </a>
      <ConnectionBanner />
      <header className="sticky top-0 z-40 border-b border-border/70 bg-bg/85 backdrop-blur supports-[backdrop-filter]:bg-bg/70">
        <div className="container-page flex h-16 items-center justify-between gap-4">
          <BrandLink />
          <nav aria-label="Principal" className="hidden items-center gap-1 lg:flex">
            {publicNav.map((item) => (
              <NavLink
                key={item.to}
                to={item.to}
                end={item.end}
                className={({ isActive }) => cn(
                  'rounded-md px-3 py-2 text-sm font-medium transition-colors duration-200',
                  isActive ? 'text-gold' : 'text-muted hover:text-text',
                )}
              >
                {item.label}
              </NavLink>
            ))}
          </nav>
          <div className="hidden items-center gap-2 lg:flex">
            {areaLink ? <ButtonLink to={areaLink} size="sm">Minha área</ButtonLink> : (<>
              <ButtonLink to="/entrar" variant="ghost" size="sm">Entrar</ButtonLink>
              <ButtonLink to="/participar" size="sm">Quero participar</ButtonLink>
            </>)}
          </div>
          <button
            type="button"
            className="grid min-h-touch min-w-touch place-items-center rounded-lg text-text lg:hidden"
            aria-label="Abrir menu"
            aria-expanded={open}
            aria-controls="menu-publico"
            onClick={() => setOpen(true)}
          >
            <Menu className="h-6 w-6" aria-hidden />
          </button>
        </div>
      </header>

      {/* Menu em tela cheia (celular) */}
      {open && (
        <div id="menu-publico" role="dialog" aria-modal="true" aria-label="Menu" className="brand-backdrop fixed inset-0 z-50 flex flex-col lg:hidden">
          <div className="container-page flex h-16 items-center justify-between">
            <BrandLink />
            <button type="button" onClick={close} aria-label="Fechar menu" className="grid min-h-touch min-w-touch place-items-center rounded-lg text-text">
              <X className="h-6 w-6" aria-hidden />
            </button>
          </div>
          <nav aria-label="Principal" className="container-page flex flex-1 flex-col justify-center gap-1 overflow-y-auto py-6">
            {publicNav.map((item) => (
              <NavLink
                key={item.to}
                to={item.to}
                end={item.end}
                className={({ isActive }) => cn(
                  'font-display text-4xl font-semibold uppercase leading-tight tracking-display transition-colors duration-200 min-h-touch flex items-center',
                  isActive ? 'text-gold' : 'text-text hover:text-gold-light',
                )}
              >
                {item.label}
              </NavLink>
            ))}
          </nav>
          <div className="container-page safe-bottom grid grid-cols-2 gap-3 pb-6">
            {areaLink ? <ButtonLink to={areaLink} size="lg" className="col-span-2">Minha área</ButtonLink> : (<>
              <ButtonLink to="/entrar" variant="secondary" size="lg">Entrar</ButtonLink>
              <ButtonLink to="/participar" size="lg">Quero participar</ButtonLink>
            </>)}
          </div>
        </div>
      )}

      <main id="conteudo" className="flex-1">
        <Outlet />
      </main>

      <footer className="border-t border-border bg-surface/40">
        <div className="container-page grid gap-8 py-10 md:grid-cols-[1.4fr_1fr_1fr]">
          <div className="flex gap-4">
            <BrandLogo className="h-16 w-16 shrink-0" alt="" />
            <div>
              <p className="font-display text-lg font-semibold uppercase tracking-display">{COMMUNITY.name}</p>
              <p className="mt-1 max-w-xs text-sm text-muted">{COMMUNITY.signature}</p>
              <p className="mt-3 text-sm text-muted">{COMMUNITY.city}</p>
            </div>
          </div>
          <nav aria-label="Rodapé" className="grid grid-cols-2 gap-x-4 gap-y-1 text-sm md:grid-cols-1">
            {publicNav.slice(1).map((item) => (
              <Link key={item.to} to={item.to} className="flex min-h-touch items-center text-muted hover:text-text md:min-h-0 md:py-1">{item.label}</Link>
            ))}
          </nav>
          <nav aria-label="Informações legais" className="flex flex-col gap-1 text-sm">
            <Link to="/participar" className="flex min-h-touch items-center text-gold hover:text-gold-light md:min-h-0 md:py-1">Quero participar</Link>
            <Link to="/termos" className="flex min-h-touch items-center text-muted hover:text-text md:min-h-0 md:py-1">Termos de uso</Link>
            <Link to="/privacidade" className="flex min-h-touch items-center text-muted hover:text-text md:min-h-0 md:py-1">Política de privacidade</Link>
          </nav>
        </div>
        <div className="border-t border-border">
          <p className="container-page py-4 text-xs text-muted">
            “{COMMUNITY.tagline}” · © {new Date().getFullYear()} {COMMUNITY.name}
          </p>
        </div>
      </footer>
    </div>
  )
}
