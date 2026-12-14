import { useQuery } from '@tanstack/react-query'
import { postImageUrl, type PostRow } from '@/services/wall'
import { photoUrl } from '@/services/gallery'
import { formatDateTime } from '@/lib/format'
import { Badge } from '@/components/ui'

export const POST_TYPE_LABELS: Record<string, string> = {
  announcement: 'Comunicado', story: 'História', photo: 'Foto', event_result: 'Resultado de evento',
  achievement: 'Conquista', organizer_message: 'Recado da organização',
}

export function PostImage({ path, isPublic }: { path: string; isPublic: boolean }) {
  const { data } = useQuery({ queryKey: ['post-img', path], queryFn: () => postImageUrl(path, isPublic), staleTime: 4 * 60_000 })
  if (!data) return <div className="h-48 animate-pulse rounded-xl bg-surface-2" aria-hidden />
  return <img src={data} alt="Imagem da publicação" loading="lazy" className="max-h-96 w-full rounded-xl object-cover" />
}

export function PrivatePhoto({ path, alt }: { path: string; alt: string }) {
  const { data } = useQuery({ queryKey: ['photo-img', path], queryFn: () => photoUrl(path), staleTime: 4 * 60_000 })
  if (!data) return <div className="aspect-square animate-pulse rounded-xl bg-surface-2" aria-hidden />
  return <img src={data} alt={alt} loading="lazy" className="aspect-square w-full rounded-xl object-cover" />
}

export function PostMeta({ post }: { post: PostRow }) {
  return (
    <div className="flex flex-wrap items-center gap-2 text-xs text-muted">
      <Badge tone="gold">{POST_TYPE_LABELS[post.post_type ?? ''] ?? 'Publicação'}</Badge>
      {post.visibility === 'public' && <Badge>Pública</Badge>}
      {post.created_at && <span>{formatDateTime(post.created_at)}</span>}
    </div>
  )
}
