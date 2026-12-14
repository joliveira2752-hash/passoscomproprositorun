import { useState } from 'react'
import { Image as ImageIcon } from 'lucide-react'
import { Button, Modal, useToast } from '@/components/ui'
import { getActivityPhotoUrl } from '@/services/activities'
import { translateError } from '@/lib/errors'

/** Foto da atividade (bucket privado): a URL assinada só é pedida ao clicar. */
export function ActivityPhotoButton({ path }: { path: string }) {
  const [url, setUrl] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const toast = useToast()
  async function open() {
    setBusy(true)
    try { setUrl(await getActivityPhotoUrl(path)) } catch (e) { toast.error(translateError(e)) } finally { setBusy(false) }
  }
  return (
    <>
      <Button variant="ghost" size="sm" loading={busy} onClick={open} icon={<ImageIcon className="h-4 w-4" aria-hidden />}>Ver foto</Button>
      <Modal open={Boolean(url)} onClose={() => setUrl(null)} title="Foto da atividade" size="lg">
        {url && <img src={url} alt="Foto enviada com a atividade" className="max-h-[70vh] w-full rounded-lg object-contain" />}
      </Modal>
    </>
  )
}
