import { Avatar } from '@/components/ui'
import { useAvatarUrl } from '@/hooks/useAvatarUrl'

export function MemberAvatar({ name, path, size }: { name: string | null; path: string | null | undefined; size?: 'sm' | 'md' | 'lg' | 'xl' }) {
  const url = useAvatarUrl(path)
  return <Avatar name={name} src={url} size={size} />
}
