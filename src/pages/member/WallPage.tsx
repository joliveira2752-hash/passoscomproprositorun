import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Flag, MessageCircle, Trash2 } from 'lucide-react'
import { Button, Card, ConfirmDialog, EmptyState, ErrorState, Modal, PageHeader, Select, Skeleton, Textarea, Input, useToast } from '@/components/ui'
import { MemberAvatar } from '@/components/MemberAvatar'
import { Pager } from '@/components/Pager'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { PostImage, PostMeta, PrivatePhoto } from '@/components/WallBits'
import { useAuth } from '@/hooks/useAuth'
import { translateError } from '@/lib/errors'
import { compressImage } from '@/lib/image'
import { formatDateTime } from '@/lib/format'
import { addComment, createPost, deleteComment, getFeatureFlags, listComments, listPosts, reportContent, type PostRow } from '@/services/wall'
import { listAlbums, listPhotos } from '@/services/gallery'

const PAGE_SIZE = 10

function Comments({ post, enabled, userId }: { post: PostRow; enabled: boolean; userId: string }) {
  const qc = useQueryClient()
  const toast = useToast()
  const [text, setText] = useState('')
  const [reporting, setReporting] = useState<string | null>(null)
  const q = useQuery({ queryKey: ['comments', post.id], queryFn: () => listComments(post.id!) })
  const refresh = () => { qc.invalidateQueries({ queryKey: ['comments', post.id] }); qc.invalidateQueries({ queryKey: ['wall'] }) }
  const add = useMutation({ mutationFn: () => addComment(post.id!, userId, text.trim()), onSuccess: () => { setText(''); refresh() }, onError: (e) => toast.error(translateError(e)) })
  const del = useMutation({ mutationFn: (id: string) => deleteComment(id), onSuccess: refresh, onError: (e) => toast.error(translateError(e)) })
  return (
    <div className="mt-3 space-y-3 border-t border-border pt-3">
      {q.isLoading && <Skeleton className="h-10" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.length === 0 && <p className="text-sm text-muted">Nenhum comentário ainda.</p>}
      {q.data?.map((c) => (
        <div key={c.id} className="flex gap-3">
          <MemberAvatar name={c.author_name} path={c.author_avatar} size="sm" />
          <div className="min-w-0 flex-1">
            <p className="text-sm"><strong>{c.author_name ?? 'Integrante'}</strong> <span className="text-xs text-muted">{c.created_at && formatDateTime(c.created_at)}</span></p>
            <p className="whitespace-pre-wrap break-words text-sm">{c.content}</p>
          </div>
          {c.mine
            ? <Button variant="ghost" size="sm" aria-label="Excluir meu comentário" onClick={() => del.mutate(c.id!)}><Trash2 size={16} /></Button>
            : <Button variant="ghost" size="sm" aria-label="Denunciar comentário" onClick={() => setReporting(c.id!)}><Flag size={16} /></Button>}
        </div>
      ))}
      {enabled && (
        <form className="flex gap-2" onSubmit={(e) => { e.preventDefault(); if (text.trim()) add.mutate() }}>
          <Input label="Comentário" maxLength={500} value={text} onChange={(e) => setText(e.target.value)} containerClassName="flex-1" />
          <Button type="submit" loading={add.isPending} disabled={!text.trim()}>Enviar</Button>
        </form>
      )}
      <ConfirmDialog open={reporting !== null} onClose={() => setReporting(null)} title="Denunciar comentário" confirmLabel="Denunciar" reason={{ label: 'Motivo da denúncia', minLength: 3 }}
        onConfirm={async (reason) => { try { await reportContent({ commentId: reporting! }, reason); toast.success('Denúncia enviada à moderação.') } catch (e) { toast.error(translateError(e)) } setReporting(null) }} />
    </div>
  )
}

function PostCard({ post, commentsEnabled, userId }: { post: PostRow; commentsEnabled: boolean; userId: string }) {
  const toast = useToast()
  const [open, setOpen] = useState(false)
  const [reporting, setReporting] = useState(false)
  return (
    <Card>
      <div className="flex gap-3">
        <MemberAvatar name={post.author_name} path={post.author_avatar} />
        <div className="min-w-0 flex-1 space-y-2">
          <p className="font-semibold">{post.author_name ?? 'Organização'}</p>
          <PostMeta post={post} />
          {post.title && <h3 className="font-display text-lg">{post.title}</h3>}
          <p className="whitespace-pre-wrap break-words text-sm">{post.content}</p>
          {post.image_path && <PostImage path={post.image_path} isPublic={post.visibility === 'public'} />}
          <div className="flex flex-wrap gap-2">
            <Button variant="ghost" size="sm" onClick={() => setOpen((o) => !o)}><MessageCircle size={16} /> {post.comments_count ?? 0} comentários</Button>
            {post.author_id !== userId && <Button variant="ghost" size="sm" onClick={() => setReporting(true)}><Flag size={16} /> Denunciar</Button>}
          </div>
          {open && <Comments post={post} enabled={commentsEnabled} userId={userId} />}
        </div>
      </div>
      <ConfirmDialog open={reporting} onClose={() => setReporting(false)} title="Denunciar publicação" confirmLabel="Denunciar" reason={{ label: 'Motivo da denúncia', minLength: 3 }}
        onConfirm={async (reason) => { try { await reportContent({ postId: post.id! }, reason); toast.success('Denúncia enviada à moderação.') } catch (e) { toast.error(translateError(e)) } setReporting(false) }} />
    </Card>
  )
}

function Composer({ userId, open, onClose }: { userId: string; open: boolean; onClose: () => void }) {
  const qc = useQueryClient()
  const toast = useToast()
  const [content, setContent] = useState('')
  const [title, setTitle] = useState('')
  const [type, setType] = useState('story')
  const [file, setFile] = useState<File | null>(null)
  const m = useMutation({
    mutationFn: async () => createPost({ authorId: userId, title, content: content.trim(), postType: file ? 'photo' : type, visibility: 'members', image: file ? await compressImage(file) : null, consent: false }),
    onSuccess: () => { toast.success('Publicado no mural.'); setContent(''); setTitle(''); setFile(null); qc.invalidateQueries({ queryKey: ['wall'] }); onClose() },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open={open} onClose={onClose} title="Nova publicação" dismissible={!m.isPending}
      footer={<><Button variant="ghost" onClick={onClose}>Cancelar</Button><Button loading={m.isPending} disabled={content.trim().length < 3} onClick={() => m.mutate()}>Publicar</Button></>}>
      <div className="space-y-3">
        <Select label="Tipo" value={type} onChange={(e) => setType(e.target.value)}>
          <option value="story">História</option><option value="photo">Foto</option>
        </Select>
        <Input label="Título (opcional)" maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} />
        <Textarea label="Texto" required maxLength={1000} value={content} onChange={(e) => setContent(e.target.value)} />
        <Input label="Foto (opcional)" type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => setFile(e.target.files?.[0] ?? null)} hint="Visível só para integrantes aprovados." />
      </div>
    </Modal>
  )
}

function Feed() {
  const { profile } = useAuth()
  const [page, setPage] = useState(1)
  const [composing, setComposing] = useState(false)
  const flags = useQuery({ queryKey: ['flags'], queryFn: getFeatureFlags })
  const q = useQuery({ queryKey: ['wall', 'feed', page], queryFn: () => listPosts('feed', page, PAGE_SIZE) })
  if (!profile) return null
  return (
    <div className="space-y-4">
      {flags.data?.member_posts_enabled
        ? <Button onClick={() => setComposing(true)}>Nova publicação</Button>
        : <p className="text-sm text-muted">A organização publica os comunicados. Publicações de integrantes estão desativadas no momento.</p>}
      {q.isLoading && <Skeleton className="h-32" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.rows.length === 0 && <EmptyState title="O mural ainda está vazio" description="Quando houver comunicados e publicações, eles aparecem aqui." />}
      {q.data?.rows.map((p) => <PostCard key={p.id} post={p} commentsEnabled={flags.data?.comments_enabled === true} userId={profile.id} />)}
      {q.data && <Pager page={page} pageSize={PAGE_SIZE} total={q.data.total} onChange={setPage} />}
      <Composer userId={profile.id} open={composing} onClose={() => setComposing(false)} />
    </div>
  )
}

function Photos({ albumId }: { albumId: string }) {
  const q = useQuery({ queryKey: ['photos', albumId], queryFn: () => listPhotos(albumId) })
  if (q.isLoading) return <Skeleton className="h-32" />
  if (q.error) return <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />
  const rows = (q.data ?? []).filter((p) => p.published)
  if (!rows.length) return <p className="text-sm text-muted">Nenhuma foto publicada neste álbum.</p>
  return <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">{rows.map((p) => <PrivatePhoto key={p.id} path={p.storage_path} alt={p.title ?? 'Foto do álbum'} />)}</div>
}

function Gallery() {
  const q = useQuery({ queryKey: ['albums'], queryFn: listAlbums })
  if (q.isLoading) return <Skeleton className="h-32" />
  if (q.error) return <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />
  if (!q.data?.length) return <EmptyState title="Nenhum álbum ainda" description="As fotos dos encontros aparecem aqui depois de publicadas pela organização." />
  return (
    <div className="space-y-6">
      {q.data.map((a) => (
        <Card key={a.id}>
          <h3 className="font-display text-lg">{a.title}</h3>
          {a.description && <p className="mb-3 text-sm text-muted">{a.description}</p>}
          <Photos albumId={a.id} />
        </Card>
      ))}
    </div>
  )
}

export function WallPage() {
  const [tab, setTab] = useState<'mural' | 'galeria'>('mural')
  return (
    <div className="space-y-6">
      <PageHeader eyebrow="Comunidade" title="Mural e galeria" description="Comunicados, histórias e fotos dos encontros." />
      <SegmentedTabs label="Seção" value={tab} onChange={setTab} options={[{ value: 'mural', label: 'Mural' }, { value: 'galeria', label: 'Galeria' }]} />
      {tab === 'mural' ? <Feed /> : <Gallery />}
    </div>
  )
}
