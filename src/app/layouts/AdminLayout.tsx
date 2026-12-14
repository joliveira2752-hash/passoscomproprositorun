import { useCallback, useState } from 'react'
import { Link, NavLink, Outlet } from 'react-router-dom'
import { ArrowLeft, Menu, PanelLeftClose, PanelLeftOpen, X } from 'lucide-react'
import { BrandLink } from '@/components/Brand'
import { ConnectionBanner } from '@/components/ConnectionBanner'
import { NotificationBell } from '@/components/NotificationBell'
import { SignOutButton } from '@/components/SignOutButton'
import { usePermissions } from '@/hooks/usePermissions'
import { adminNav } from '@/app/navigation'
import { useOverlay } from '@/hooks/useOverlay'
import { useUiPreference } from '@/hooks/useUiPreference'
import { cn } from '@/lib/cn'

function AdminNavList({ collapsed = false }: { collapsed?: boolean }) {
  const { canAccess } = usePermissions()
  return (
    <ul className="space-y-0.5">
      {adminNav.filter((item) => canAccess(item.access)).map(({ to, label, icon: Icon, end }) => (
        <li key={to}>
          <NavLink
            to={to}
            end={end}
            title={collapsed ? label : undefined}
            className={({ isActive }) => cn(
              'flex min-h-touch items-center gap-3 rounded-lg px-3 text-sm font-medium transition-colors duration-200',
              collapsed && 'justify-center px-0',
              isActive ? 'bg-gold/10 text-gold' : 'text-muted hover:bg-surface-2 hover:text-text',
            )}
          >
            {Icon && <Icon className="h-[18px] w-[18px] shrink-0" aria-hidden />}
            <span className={cn(collapsed && 'sr-only')}>{label}</span>
          </NavLink>
        </li>
      ))}
    </ul>
  )
}

export function AdminLayout() {
  const [collapsed, setCollapsed] = useUiPreference<boolean>('adminSidebarCollapsed', false)
  const [drawerOpen, setDrawerOpen] = useState(false)
  const closeDrawer = useCallback(() => setDrawerOpen(false), [])
  useOverlay(drawerOpen, closeDrawer)

  return (
    <div className={cn('min-h-dvh lg:grid', collapsed ? 'lg:grid-cols-[76px_1fr]' : 'lg:grid-cols-[272px_1fr]')}>
      {/* Menu lateral recolhível (desktop) */}
      <aside className="sticky top-0 hidden h-dvh flex-col border-r border-border bg-surface/50 lg:flex">
        <div className={cn('flex h-16 items-center border-b border-border', collapsed ? 'justify-center' : 'px-5')}>
          <BrandLink to="/admin" compact={collapsed} />
        </div>
        {!collapsed && <p className="eyebrow px-6 pb-1 pt-4">Painel administrativo</p>}
        <nav aria-label="Painel administrativo" className="flex-1 overflow-y-auto p-3">
          <AdminNavList collapsed={collapsed} />
        </nav>
        <div className="border-t border-border p-3">
          <button
            type="button"
            onClick={() => setCollapsed(!collapsed)}
            className={cn('flex min-h-touch w-full items-center gap-3 rounded-lg px-3 text-sm text-muted hover:text-text', collapsed && 'justify-center px-0')}
            aria-label={collapsed ? 'Expandir menu' : 'Recolher menu'}
          >
            {collapsed ? <PanelLeftOpen className="h-[18px] w-[18px]" aria-hidden /> : <PanelLeftClose className="h-[18px] w-[18px]" aria-hidden />}
            {!collapsed && 'Recolher menu'}
          </button>
        </div>
      </aside>

      <div className="flex min-h-dvh min-w-0 flex-col">
        <ConnectionBanner />
        <header className="sticky top-0 z-30 flex h-14 items-center justify-between gap-3 border-b border-border bg-bg/90 px-4 backdrop-blur lg:h-16 lg:px-8">
          <div className="flex items-center gap-2">
            <button
              type="button"
              className="-ml-2 grid min-h-touch min-w-touch place-items-center rounded-lg text-text lg:hidden"
              aria-label="Abrir menu"
              aria-expanded={drawerOpen}
              aria-controls="gaveta-admin"
              onClick={() => setDrawerOpen(true)}
            >
              <Menu className="h-6 w-6" aria-hidden />
            </button>
            <span className="font-display text-base font-semibold uppercase tracking-display lg:hidden">Painel</span>
          </div>
          <div className="flex items-center gap-1">
            <NotificationBell />
            <Link to="/app" className="flex min-h-touch items-center gap-1.5 px-2 text-sm text-muted hover:text-text">
              <ArrowLeft className="h-4 w-4" aria-hidden /> <span className="hidden sm:inline">Área do integrante</span><span className="sm:hidden">Área</span>
            </Link>
            <SignOutButton className="hidden sm:flex" />
          </div>
        </header>
        <main id="conteudo" className="container-page flex-1 py-6 lg:px-8 lg:py-10">
          <Outlet />
        </main>
      </div>

      {/* Gaveta (celular) */}
      {drawerOpen && (
        <div className="fixed inset-0 z-50 lg:hidden" role="dialog" aria-modal="true" aria-label="Menu do painel" id="gaveta-admin">
          <button type="button" aria-label="Fechar" className="absolute inset-0 bg-black/70" onClick={closeDrawer} />
          <div className="absolute inset-y-0 left-0 flex w-[85%] max-w-xs flex-col border-r border-border bg-surface">
            <div className="flex h-14 items-center justify-between border-b border-border px-4">
              <BrandLink to="/admin" />
              <button type="button" onClick={closeDrawer} aria-label="Fechar menu" className="grid min-h-touch min-w-touch place-items-center rounded-lg text-muted">
                <X className="h-5 w-5" aria-hidden />
              </button>
            </div>
            <nav aria-label="Painel administrativo" className="safe-bottom flex-1 overflow-y-auto p-3">
              <AdminNavList />
              <SignOutButton className="mt-2 w-full" />
            </nav>
          </div>
        </div>
      )}
    </div>
  )
}
