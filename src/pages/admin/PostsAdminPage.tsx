import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Badge, Button, Card, CardHeader, Checkbox, ConfirmDialog, EmptyState, ErrorState, Input, Modal, PageHeader, Select, Skeleton, Switch, Textarea, useToast } from '@/components/ui'
import { Pager } from '@/components/Pager'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { PostImage, PostMeta } from '@/components/WallBits'
import { useAuth } from '@/hooks/useAuth'
import { usePermissions } from '@/hooks/usePermissions'
import { translateError } from '@/lib/errors'
import { compressImage } from '@/lib/image'
import { formatDateTime } from '@/lib/format'
import {
  createPost, getFeatureFlags, listPosts, listReports, moderateComment, moderatePost, resolveReport, setCommunityFeatures, type PostRow,
} from '@/services/wall'

const PAGE_SIZE = 10
type Tab = 'posts' | 'reports' | 'settings'

function NewAnnouncement({ open, onClose, userId }: { open: boolean; onClose: () => void; userId: string }) {
  const qc = useQueryClient()
  const toast = useToast()
  const [title, setTitle] = useState('')
  const [content, setContent] = useState('')
  const [visibility, setVisibility] = useState('members')
  const [file, setFile] = useState<File | null>(null)
  const [consent, setConsent] = useState(false)
  const needsConsent = visibility === 'public' && !!file
  const m = useMutation({
    mutationFn: async () => createPost({ authorId: userId, title, content: content.trim(), postType: 'announcement', visibility, image: file ? await compressImage(file) : null, consent }),
    onSuccess: () => { toast.success('Comunicado publicado.'); setTitle(''); setContent(''); setFile(null); setConsent(false); qc.invalidateQueries({ queryKey: ['wall'] }); onClose() },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open={open} onClose={onClose} title="Novo comunicado" dismissible={!m.isPending}
      footer={<><Button variant="ghost" onClick={onClose}>Cancelar</Button>
        <Button loading={m.isPending} disabled={content.trim().length < 3 || (needsConsent && !consent)} onClick={() => m.mutate()}>Publicar</Button></>}>
      <div className="space-y-3">
        <Input label="Título" maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} />
        <Textarea label="Texto" required maxLength={2000} value={content} onChange={(e) => setContent(e.target.value)} />
        <Select label="Quem vê" value={visibility} onChange={(e) => setVisibility(e.target.value)}>
          <option value="members">Somente integrantes</option><option value="public">Público (site aberto)</option>
        </Select>
        <Input label="Imagem (opcional)" type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => setFile(e.target.files?.[0] ?? null)} />
        {needsConsent && <Checkbox label="Confirmo que as pessoas na foto autorizaram a divulgação pública." checked={consent} onChange={(e) => setConsent(e.target.checked)} />}
      </div>
    </Modal>
  )
}

function Posts({ canCreate, userId }: { canCreate: boolean; userId: string }) {
  const qc = useQueryClient()
  const toast = useToast()
  const [page, setPage] = useState(1)
  const [creating, setCreating] = useState(false)
  const [target, setTarget] = useState<{ post: PostRow; status: 'hidden' | 'removed' | 'published' } | null>(null)
  const q = useQuery({ queryKey: ['wall', 'moderation', page], queryFn: () => listPosts('moderation', page, PAGE_SIZE) })
  const refresh = () => { qc.invalidateQueries({ queryKey: ['wall'] }); qc.invalidateQueries({ queryKey: ['reports'] }) }
  return (
    <div className="space-y-4">
      {canCreate && <Button onClick={() => setCreating(true)}>Novo comunicado</Button>}
      {q.isLoading && <Skeleton className="h-32" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.rows.length === 0 && <EmptyState title="Nenhuma publicação" description="Comunicados e publicações aparecem aqui para moderação." />}
      {q.data?.rows.map((p) => (
        <Card key={p.id}>
          <div className="space-y-2">
            <div className="flex flex-wrap items-center gap-2"><strong>{p.author_name ?? 'Organização'}</strong><PostMeta post={p} />
              {p.status !== 'published' && <Badge tone="danger">{p.status === 'hidden' ? 'Oculta' : 'Removida'}</Badge>}
              {(p.open_reports ?? 0) > 0 && <Badge tone="warning">{p.open_reports} denúncia(s)</Badge>}</div>
            {p.title && <h3 className="font-display text-lg">{p.title}</h3>}
            <p className="whitespace-pre-wrap break-words text-sm">{p.content}</p>
            {p.image_path && <PostImage path={p.image_path} isPublic={p.visibility === 'public'} />}
            {p.moderation_reason && <p className="text-xs text-muted">Motivo da moderação: {p.moderation_reason}</p>}
            <div className="flex gap-2">
              {p.status === 'published'
                ? <><Button variant="secondary" size="sm" onClick={() => setTarget({ post: p, status: 'hidden' })}>Ocultar</Button>
                    <Button variant="danger" size="sm" onClick={() => setTarget({ post: p, status: 'removed' })}>Remover</Button></>
                : <Button variant="secondary" size="sm" onClick={() => setTarget({ post: p, status: 'published' })}>Republicar</Button>}
            </div>
          </div>
        </Card>
      ))}
      {q.data && <Pager page={page} pageSize={PAGE_SIZE} total={q.data.total} onChange={setPage} />}
      <NewAnnouncement open={creating} onClose={() => setCreating(false)} userId={userId} />
      <ConfirmDialog open={target !== null} onClose={() => setTarget(null)} title={target?.status === 'published' ? 'Republicar publicação' : target?.status === 'hidden' ? 'Ocultar publicação' : 'Remover publicação'}
        tone={target?.status === 'removed' ? 'danger' : 'primary'} confirmLabel="Confirmar" reason={{ label: 'Motivo (o autor será avisado)', minLength: 3 }}
        onConfirm={async (reason) => { try { await moderatePost(target!.post.id!, target!.status, reason); toast.success('Moderação registrada.'); refresh() } catch (e) { toast.error(translateError(e)) } setTarget(null) }} />
    </div>
  )
}

function Reports() {
  const qc = useQueryClient()
  const toast = useToast()
  const [status, setStatus] = useState<'open' | 'resolved'>('open')
  const [target, setTarget] = useState<{ id: string; type: string | null; targetId: string } | null>(null)
  const q = useQuery({ queryKey: ['reports', status], queryFn: () => listReports(status) })
  const refresh = () => { qc.invalidateQueries({ queryKey: ['reports'] }); qc.invalidateQueries({ queryKey: ['wall'] }) }
  const resolve = useMutation({ mutationFn: resolveReport, onSuccess: () => { toast.success('Denúncia encerrada.'); refresh() }, onError: (e) => toast.error(translateError(e)) })
  return (
    <div className="space-y-4">
      <SegmentedTabs label="Status" value={status} onChange={setStatus} options={[{ value: 'open', label: 'Abertas' }, { value: 'resolved', label: 'Encerradas' }]} />
      {q.isLoading && <Skeleton className="h-24" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.length === 0 && <EmptyState title="Nenhuma denúncia" />}
      {q.data?.map((r) => (
        <Card key={r.id}>
          <p className="text-xs text-muted">{r.target_type === 'comment' ? 'Comentário' : 'Publicação'} · denunciado por {r.reporter_name ?? 'integrante'} · {r.created_at && formatDateTime(r.created_at)}</p>
          <p className="mt-1 text-sm">“{r.excerpt}”</p>
          <p className="mt-1 text-sm"><strong>Motivo:</strong> {r.reason}</p>
          {status === 'open' && (
            <div className="mt-3 flex flex-wrap gap-2">
              <Button variant="secondary" size="sm" onClick={() => resolve.mutate(r.id!)}>Dispensar denúncia</Button>
              {r.target_type === 'comment' && r.comment_id && <Button variant="danger" size="sm" onClick={() => setTarget({ id: r.id!, type: 'comment', targetId: r.comment_id! })}>Ocultar comentário</Button>}
              {r.target_type !== 'comment' && r.post_id && <Button variant="danger" size="sm" onClick={() => setTarget({ id: r.id!, type: 'post', targetId: r.post_id! })}>Ocultar publicação</Button>}
            </div>
          )}
        </Card>
      ))}
      <ConfirmDialog open={target !== null} onClose={() => setTarget(null)} title="Ocultar conteúdo denunciado" tone="danger" confirmLabel="Ocultar" reason={{ label: 'Motivo (o autor será avisado)', minLength: 3 }}
        onConfirm={async (reason) => { try { if (target!.type === 'comment') await moderateComment(target!.targetId, 'hidden', reason); else await moderatePost(target!.targetId, 'hidden', reason); toast.success('Conteúdo ocultado.'); refresh() } catch (e) { toast.error(translateError(e)) } setTarget(null) }} />
    </div>
  )
}

function Features() {
  const qc = useQueryClient()
  const toast = useToast()
  const flags = useQuery({ queryKey: ['flags'], queryFn: getFeatureFlags })
  const m = useMutation({
    mutationFn: (v: { posts: boolean; comments: boolean }) => setCommunityFeatures(v.posts, v.comments),
    onSuccess: () => { toast.success('Configuração salva.'); qc.invalidateQueries({ queryKey: ['flags'] }) }, onError: (e) => toast.error(translateError(e)),
  })
  if (flags.isLoading) return <Skeleton className="h-24" />
  if (flags.error || !flags.data) return <ErrorState message={translateError(flags.error)} onRetry={() => flags.refetch()} />
  const f = flags.data
  return (
    <Card>
      <CardHeader title="Participação dos integrantes" subtitle="Só quem tem permissão de configurações altera. Desativados por padrão." />
      <Switch label="Integrantes podem publicar no mural" checked={f.member_posts_enabled} disabled={m.isPending} onChange={(v) => m.mutate({ posts: v, comments: f.comments_enabled })} />
      <Switch label="Integrantes podem comentar" checked={f.comments_enabled} disabled={m.isPending} onChange={(v) => m.mutate({ posts: f.member_posts_enabled, comments: v })} />
    </Card>
  )
}

export function PostsAdminPage() {
  const { profile } = useAuth()
  const { can } = usePermissions()
  const [tab, setTab] = useState<Tab>('posts')
  if (!profile) return null
  return (
    <div className="space-y-6">
      <PageHeader eyebrow="Painel administrativo" title="Publicações e comunicados" description="Publique comunicados e modere o mural." />
      <SegmentedTabs label="Seção" value={tab} onChange={setTab} options={[{ value: 'posts', label: 'Publicações' }, { value: 'reports', label: 'Denúncias' }, { value: 'settings', label: 'Participação' }]} />
      {tab === 'posts' && <Posts canCreate={can('posts.moderate')} userId={profile.id} />}
      {tab === 'reports' && <Reports />}
      {tab === 'settings' && <Features />}
    </div>
  )
}
