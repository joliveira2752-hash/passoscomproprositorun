import { useQuery } from '@tanstack/react-query'
import { countUnread } from '@/services/notifications'
import { useAuth } from './useAuth'

export function useUnreadNotifications() {
  const { profile } = useAuth()
  const { data } = useQuery({
    queryKey: ['notifications', 'unread'],
    queryFn: countUnread,
    enabled: profile?.membership_status === 'approved',
    refetchInterval: 60_000,
    staleTime: 30_000,
  })
  return data ?? 0
}
