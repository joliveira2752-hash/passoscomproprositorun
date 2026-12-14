import { useRef, useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Badge, Button, Card, Checkbox, ConfirmDialog, EmptyState, ErrorState, Input, Modal, PageHeader, Select, Skeleton, Textarea, useToast } from '@/components/ui'
import { PrivatePhoto } from '@/components/WallBits'
import { useAuth } from '@/hooks/useAuth'
import { translateError } from '@/lib/errors'
import { deletePhoto, listAlbums, listPhotos, saveAlbum, updatePhoto, uploadPhotos, type Album, type Photo } from '@/services/gallery'

function AlbumForm({ album, open, onClose, userId }: { album: Album | null; open: boolean; onClose: () => void; userId: string }) {
  const qc = useQueryClient()
  const toast = useToast()
  const [title, setTitle] = useState(album?.title ?? '')
  const [description, setDescription] = useState(album?.description ?? '')
  const [albumDate, setAlbumDate] = useState(album?.album_date ?? '')
  const [visibility, setVisibility] = useState(album?.visibility ?? 'members')
  const m = useMutation({
    mutationFn: () => saveAlbum({ id: album?.id, title: title.trim(), description, albumDate, visibility }, userId),
    onSuccess: () => { toast.success('Álbum salvo.'); qc.invalidateQueries({ queryKey: ['albums'] }); onClose() },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open={open} onClose={onClose} title={album ? 'Editar álbum' : 'Novo álbum'} dismissible={!m.isPending}
      footer={<><Button variant="ghost" onClick={onClose}>Cancelar</Button><Button loading={m.isPending} disabled={title.trim().length < 3} onClick={() => m.mutate()}>Salvar</Button></>}>
      <div className="space-y-3">
        <Input label="Título" required maxLength={120} value={title} onChange={(e) => setTitle(e.target.value)} />
        <Textarea label="Descrição" maxLength={500} value={description} onChange={(e) => setDescription(e.target.value)} />
        <Input label="Data" type="date" value={albumDate} onChange={(e) => setAlbumDate(e.target.value)} />
        <Select label="Visibilidade" value={visibility} onChange={(e) => setVisibility(e.target.value)}>
          <option value="members">Integrantes</option><option value="public">Pública</option>
        </Select>
      </div>
    </Modal>
  )
}

function PhotoEditor({ photo, onClose }: { photo: Photo; onClose: () => void }) {
  const qc = useQueryClient()
  const toast = useToast()
  const [title, setTitle] = useState(photo.title ?? '')
  const [published, setPublished] = useState(photo.published)
  const [visibility, setVisibility] = useState(photo.visibility)
  const [consent, setConsent] = useState(photo.consent_confirmed)
  const [removing, setRemoving] = useState(false)
  const isPublic = published && visibility === 'public'
  const refresh = () => qc.invalidateQueries({ queryKey: ['photos', photo.album_id] })
  const save = useMutation({
    mutationFn: () => updatePhoto(photo, { title, published, visibility, consent }),
    onSuccess: () => { toast.success('Foto atualizada.'); refresh(); onClose() }, onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open onClose={onClose} title="Foto" dismissible={!save.isPending}
      footer={<><Button variant="danger" onClick={() => setRemoving(true)}>Excluir</Button><Button variant="ghost" onClick={onClose}>Cancelar</Button>
        <Button loading={save.isPending} disabled={isPublic && !consent} onClick={() => save.mutate()}>Salvar</Button></>}>
      <div className="space-y-3">
        <PrivatePhoto path={photo.storage_path} alt={photo.title ?? 'Foto'} />
        <Input label="Legenda" maxLength={200} value={title} onChange={(e) => setTitle(e.target.value)} />
        <Checkbox label="Publicada" checked={published} onChange={(e) => setPublished(e.target.checked)} />
        <Select label="Quem vê" value={visibility} onChange={(e) => setVisibility(e.target.value)}>
          <option value="members">Integrantes</option><option value="public">Público (site aberto)</option>
        </Select>
        {isPublic && <Checkbox label="Confirmo que as pessoas na foto autorizaram a divulgação pública." checked={consent} onChange={(e) => setConsent(e.target.checked)} />}
      </div>
      <ConfirmDialog open={removing} onClose={() => setRemoving(false)} title="Excluir foto" description="A foto e a cópia pública serão apagadas." tone="danger" confirmLabel="Excluir"
        onConfirm={async () => { try { await deletePhoto(photo); toast.success('Foto excluída.'); refresh(); onClose() } catch (e) { toast.error(translateError(e)) } setRemoving(false) }} />
    </Modal>
  )
}

function AlbumPhotos({ album, userId }: { album: Album; userId: string }) {
  const qc = useQueryClient()
  const toast = useToast()
  const input = useRef<HTMLInputElement>(null)
  const [progress, setProgress] = useState<{ done: number; total: number } | null>(null)
  const [editing, setEditing] = useState<Photo | null>(null)
  const q = useQuery({ queryKey: ['photos', album.id], queryFn: () => listPhotos(album.id) })
  async function onFiles(files: FileList | null) {
    if (!files?.length) return
    setProgress({ done: 0, total: files.length })
    const r = await uploadPhotos(album.id, [...files], userId, (done, total) => setProgress({ done, total }))
    setProgress(null)
    if (input.current) input.current.value = ''
    qc.invalidateQueries({ queryKey: ['photos', album.id] })
    if (r.failed.length) toast.error(`${r.ok} enviada(s). Falharam: ${r.failed.join(', ')}`)
    else toast.success(`${r.ok} foto(s) enviada(s). Revise e publique cada uma.`)
  }
  return (
    <div className="space-y-3">
      <input ref={input} type="file" multiple accept="image/jpeg,image/png,image/webp" className="sr-only" id={`up-${album.id}`} onChange={(e) => onFiles(e.target.files)} />
      <Button variant="secondary" size="sm" loading={progress !== null} onClick={() => input.current?.click()}>
        {progress ? `Enviando ${progress.done}/${progress.total}` : 'Enviar fotos'}
      </Button>
      {q.isLoading && <Skeleton className="h-24" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.length === 0 && <p className="text-sm text-muted">Sem fotos neste álbum.</p>}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        {q.data?.map((p) => (
          <button key={p.id} type="button" onClick={() => setEditing(p)} className="relative text-left" aria-label={`Editar foto ${p.title ?? ''}`}>
            <PrivatePhoto path={p.storage_path} alt={p.title ?? 'Foto'} />
            <span className="absolute left-2 top-2">{p.published ? <Badge tone={p.visibility === 'public' ? 'gold' : 'success'}>{p.visibility === 'public' ? 'Pública' : 'Integrantes'}</Badge> : <Badge>Rascunho</Badge>}</span>
          </button>
        ))}
      </div>
      {editing && <PhotoEditor key={editing.id} photo={editing} onClose={() => setEditing(null)} />}
    </div>
  )
}

export function GalleryAdminPage() {
  const { profile } = useAuth()
  const [form, setForm] = useState<{ album: Album | null } | null>(null)
  const q = useQuery({ queryKey: ['albums'], queryFn: listAlbums })
  if (!profile) return null
  return (
    <div className="space-y-6">
      <PageHeader eyebrow="Painel administrativo" title="Galeria" description="Álbuns e fotos dos encontros. Fotos novas ficam como rascunho até serem publicadas."
        actions={<Button onClick={() => setForm({ album: null })}>Novo álbum</Button>} />
      {q.isLoading && <Skeleton className="h-32" />}
      {q.error && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.length === 0 && <EmptyState title="Nenhum álbum" description="Crie um álbum para começar a enviar fotos." />}
      {q.data?.map((a) => (
        <Card key={a.id}>
          <div className="mb-3 flex items-start justify-between gap-3">
            <div><h2 className="font-display text-lg">{a.title}</h2>{a.description && <p className="text-sm text-muted">{a.description}</p>}</div>
            <Button variant="ghost" size="sm" onClick={() => setForm({ album: a })}>Editar</Button>
          </div>
          <AlbumPhotos album={a} userId={profile.id} />
        </Card>
      ))}
      {form && <AlbumForm key={form.album?.id ?? 'new'} album={form.album} open onClose={() => setForm(null)} userId={profile.id} />}
    </div>
  )
}
