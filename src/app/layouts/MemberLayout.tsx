import { useCallback, useState } from 'react'
import { Link, NavLink, Outlet } from 'react-router-dom'
import { MoreHorizontal, ShieldCheck, X } from 'lucide-react'
import { BrandLink } from '@/components/Brand'
import { ConnectionBanner } from '@/components/ConnectionBanner'
import { NotificationBell } from '@/components/NotificationBell'
import { SignOutButton } from '@/components/SignOutButton'
import { usePermissions } from '@/hooks/usePermissions'
import { useUnreadNotifications } from '@/hooks/useUnreadNotifications'
import { memberBottomNav, memberNav } from '@/app/navigation'
import { useOverlay } from '@/hooks/useOverlay'
import { cn } from '@/lib/cn'

const bottomPaths = new Set(memberBottomNav.map((i) => i.to))
const moreItems = memberNav.filter((i) => !bottomPaths.has(i.to))

export function MemberLayout() {
  const [moreOpen, setMoreOpen] = useState(false)
  const closeMore = useCallback(() => setMoreOpen(false), [])
  useOverlay(moreOpen, closeMore)
  const { isStaff } = usePermissions()
  const unread = useUnreadNotifications()

  return (
    <div className="min-h-dvh lg:grid lg:grid-cols-[260px_1fr]">
      {/* Barra lateral (desktop) */}
      <aside className="sticky top-0 hidden h-dvh flex-col border-r border-border bg-surface/50 lg:flex">
        <div className="flex h-16 items-center border-b border-border px-5"><BrandLink to="/app" /></div>
        <nav aria-label="Área do integrante" className="flex-1 space-y-0.5 overflow-y-auto p-3">
          {memberNav.map(({ to, label, icon: Icon, end }) => (
            <NavLink
              key={to}
              to={to}
              end={end}
              className={({ isActive }) => cn(
                'flex min-h-touch items-center gap-3 rounded-lg px-3 text-sm font-medium transition-colors duration-200',
                isActive ? 'bg-gold/10 text-gold' : 'text-muted hover:bg-surface-2 hover:text-text',
              )}
            >
              {Icon && <Icon className="h-[18px] w-[18px]" aria-hidden />}
              {label}
              {to === '/app/notificacoes' && unread > 0 && (
                <span className="tabular ml-auto rounded-full bg-gold px-2 text-xs font-bold text-bg">{unread > 99 ? '99+' : unread}</span>
              )}
            </NavLink>
          ))}
        </nav>
        <div className="border-t border-border p-3">
          {isStaff && (
            <Link to="/admin" className="flex min-h-touch items-center gap-3 rounded-lg px-3 text-sm font-medium text-gold hover:bg-surface-2">
              <ShieldCheck className="h-[18px] w-[18px]" aria-hidden />Painel administrativo
            </Link>
          )}
          <Link to="/" className="flex min-h-touch items-center rounded-lg px-3 text-sm text-muted hover:text-text">Ver site público</Link>
          <SignOutButton className="w-full" />
        </div>
      </aside>

      <div className="flex min-h-dvh min-w-0 flex-col">
        <ConnectionBanner />
        {/* Topo (celular) */}
        <header className="sticky top-0 z-30 flex h-14 items-center justify-between border-b border-border bg-bg/90 px-4 backdrop-blur lg:hidden">
          <BrandLink to="/app" compact />
          <span className="font-display text-base font-semibold uppercase tracking-display">Passos com Propósito</span>
          <NotificationBell />
        </header>

        <main id="conteudo" className="container-page flex-1 py-6 pb-28 lg:py-10 lg:pb-10">
          <Outlet />
        </main>
      </div>

      {/* Barra inferior fixa (celular): 5 itens */}
      <nav aria-label="Atalhos" className="safe-bottom fixed inset-x-0 bottom-0 z-40 border-t border-border bg-surface/95 backdrop-blur lg:hidden">
        <ul className="grid grid-cols-5">
          {memberBottomNav.map(({ to, label, icon: Icon, end }) => (
            <li key={to}>
              <NavLink
                to={to}
                end={end}
                className={({ isActive }) => cn(
                  'flex min-h-[60px] flex-col items-center justify-center gap-1 text-[11px] font-medium transition-colors duration-200',
                  isActive ? 'text-gold' : 'text-muted hover:text-text',
                )}
              >
                {Icon && <Icon className="h-[22px] w-[22px]" aria-hidden />}
                {label}
              </NavLink>
            </li>
          ))}
          <li>
            <button
              type="button"
              onClick={() => setMoreOpen(true)}
              aria-expanded={moreOpen}
              aria-controls="menu-mais"
              className={cn('flex min-h-[60px] w-full flex-col items-center justify-center gap-1 text-[11px] font-medium',
                moreOpen ? 'text-gold' : 'text-muted hover:text-text')}
            >
              <MoreHorizontal className="h-[22px] w-[22px]" aria-hidden />
              Mais
            </button>
          </li>
        </ul>
      </nav>

      {/* Folha "Mais" (celular) */}
      {moreOpen && (
        <div className="fixed inset-0 z-50 lg:hidden" role="dialog" aria-modal="true" aria-label="Mais opções" id="menu-mais">
          <button type="button" aria-label="Fechar" className="absolute inset-0 bg-black/70" onClick={closeMore} />
          <div className="safe-bottom absolute inset-x-0 bottom-0 rounded-t-2xl border-t border-border bg-surface p-4">
            <div className="mb-2 flex items-center justify-between">
              <p className="font-display text-lg font-semibold uppercase tracking-display">Mais</p>
              <button type="button" onClick={closeMore} aria-label="Fechar" className="grid min-h-touch min-w-touch place-items-center rounded-lg text-muted">
                <X className="h-5 w-5" aria-hidden />
              </button>
            </div>
            <ul className="grid grid-cols-3 gap-2">
              {moreItems.map(({ to, label, icon: Icon }) => (
                <li key={to}>
                  <NavLink
                    to={to}
                    className={({ isActive }) => cn(
                      'flex min-h-[84px] flex-col items-center justify-center gap-2 rounded-card border p-2 text-center text-xs font-medium',
                      isActive ? 'border-gold/50 bg-gold/10 text-gold' : 'border-border bg-surface-2 text-text',
                    )}
                  >
                    {Icon && <Icon className="h-5 w-5" aria-hidden />}
                    {label}
                  </NavLink>
                </li>
              ))}
            </ul>
            <div className="mt-3 flex flex-col items-center">
              {isStaff && <Link to="/admin" className="flex min-h-touch items-center gap-2 text-sm font-medium text-gold"><ShieldCheck className="h-4 w-4" aria-hidden />Painel administrativo</Link>}
              <Link to="/" className="flex min-h-touch items-center text-sm text-muted">Ver site público</Link>
              <SignOutButton />
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
