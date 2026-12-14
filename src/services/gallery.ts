import { requireSupabase } from '@/lib/supabase'
import { compressImage } from '@/lib/image'
import type { Tables } from '@/types/database.types'

export type Album = Tables<'gallery_albums'>
export type Photo = Tables<'gallery_photos'>

export async function listAlbums(): Promise<Album[]> {
  const { data, error } = await requireSupabase().from('gallery_albums').select('*').order('album_date', { ascending: false, nullsFirst: false }).order('created_at', { ascending: false })
  if (error) throw error
  return data ?? []
}

export async function saveAlbum(v: { id?: string; title: string; description: string; albumDate: string; visibility: string }, userId: string): Promise<void> {
  const sb = requireSupabase()
  const row = { title: v.title, description: v.description || null, album_date: v.albumDate || null, visibility: v.visibility }
  const { error } = v.id
    ? await sb.from('gallery_albums').update(row).eq('id', v.id)
    : await sb.from('gallery_albums').insert({ ...row, created_by: userId })
  if (error) throw error
}

export async function listPhotos(albumId: string): Promise<Photo[]> {
  const { data, error } = await requireSupabase().from('gallery_photos').select('*').eq('album_id', albumId).order('created_at', { ascending: false })
  if (error) throw error
  return data ?? []
}

/** Envia várias fotos (comprimidas) para o bucket privado, informando o progresso. */
export async function uploadPhotos(albumId: string, files: File[], userId: string, onProgress: (done: number, total: number) => void): Promise<{ ok: number; failed: string[] }> {
  const sb = requireSupabase()
  let ok = 0
  const failed: string[] = []
  for (let i = 0; i < files.length; i++) {
    const file = files[i]!
    try {
      const blob = await compressImage(file)
      const path = `gallery/${albumId}/${crypto.randomUUID()}.webp`
      const { error: upErr } = await sb.storage.from('private-media').upload(path, blob, { contentType: 'image/webp' })
      if (upErr) throw upErr
      const { error } = await sb.from('gallery_photos').insert({ album_id: albumId, storage_path: path, uploaded_by: userId, visibility: 'members', published: false })
      if (error) { await sb.storage.from('private-media').remove([path]); throw error }
      ok++
    } catch {
      failed.push(file.name)
    }
    onProgress(i + 1, files.length)
  }
  return { ok, failed }
}

export async function photoUrl(path: string): Promise<string> {
  const { data, error } = await requireSupabase().storage.from('private-media').createSignedUrl(path, 300)
  if (error) throw error
  return data.signedUrl
}

/**
 * Publica/ajusta uma foto. Para visibilidade pública, copia o arquivo para o bucket público
 * (exige consentimento); ao despublicar ou sair de "pública", remove a cópia.
 */
export async function updatePhoto(photo: Photo, v: { title: string; published: boolean; visibility: string; consent: boolean }): Promise<void> {
  const sb = requireSupabase()
  const wantPublic = v.published && v.visibility === 'public' && v.consent
  let publicPath: string | null = null
  if (wantPublic) {
    publicPath = photo.public_path ?? `gallery/${crypto.randomUUID()}.webp`
    if (!photo.public_path) {
      const { data, error } = await sb.storage.from('private-media').download(photo.storage_path)
      if (error) throw error
      const { error: upErr } = await sb.storage.from('public-media').upload(publicPath, data, { contentType: 'image/webp' })
      if (upErr) throw upErr
    }
  }
  const { error } = await sb.from('gallery_photos').update({
    title: v.title || null, published: v.published, visibility: v.visibility, consent_confirmed: v.consent, public_path: publicPath,
  }).eq('id', photo.id)
  if (error) throw error
  if (!wantPublic && photo.public_path) await sb.storage.from('public-media').remove([photo.public_path])
}

export async function deletePhoto(photo: Photo): Promise<void> {
  const sb = requireSupabase()
  const { error } = await sb.from('gallery_photos').delete().eq('id', photo.id)
  if (error) throw error
  await sb.storage.from('private-media').remove([photo.storage_path])
  if (photo.public_path) await sb.storage.from('public-media').remove([photo.public_path])
}
