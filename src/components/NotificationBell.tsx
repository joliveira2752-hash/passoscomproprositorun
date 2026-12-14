import { Link } from 'react-router-dom'
import { Bell } from 'lucide-react'
import { useUnreadNotifications } from '@/hooks/useUnreadNotifications'

export function NotificationBell() {
  const unread = useUnreadNotifications()
  return (
    <Link to="/app/notificacoes" aria-label={unread > 0 ? `Notificações: ${unread} não lidas` : 'Notificações'}
      className="relative grid min-h-touch min-w-touch place-items-center rounded-lg text-muted hover:text-text">
      <Bell className="h-5 w-5" aria-hidden />
      {unread > 0 && (
        <span className="tabular absolute right-1 top-1.5 grid min-h-[18px] min-w-[18px] place-items-center rounded-full bg-gold px-1 text-[11px] font-bold leading-none text-bg">
          {unread > 99 ? '99+' : unread}
        </span>
      )}
    </Link>
  )
}
