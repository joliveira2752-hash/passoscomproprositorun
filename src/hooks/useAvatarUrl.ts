import { useQuery } from '@tanstack/react-query'
import { getAvatarUrl } from '@/services/profiles'

/** URL assinada do avatar (cache de 50 min; a URL vale 60). */
export function useAvatarUrl(path: string | null | undefined) {
  const { data } = useQuery({
    queryKey: ['avatar', path],
    queryFn: () => getAvatarUrl(path),
    enabled: Boolean(path),
    staleTime: 50 * 60_000,
  })
  return data ?? null
}
