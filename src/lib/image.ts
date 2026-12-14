import { LIMITS } from './constants'

/**
 * Compressão no navegador antes do envio (seção 15): redimensiona para no máximo
 * `maxWidth` px e converte para WebP (JPEG se o navegador não suportar).
 */
export async function compressImage(file: File, maxWidth: number = LIMITS.imageMaxWidth, quality = 0.82): Promise<Blob> {
  if (!(LIMITS.imageMimeTypes as readonly string[]).includes(file.type)) {
    throw new Error('Use uma imagem JPEG, PNG ou WebP.')
  }
  if (file.size > LIMITS.imageMaxBytes) {
    throw new Error('A imagem deve ter no máximo 8 MB.')
  }
  const bitmap = await createImageBitmap(file)
  const scale = Math.min(1, maxWidth / bitmap.width)
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(bitmap.width * scale)
  canvas.height = Math.round(bitmap.height * scale)
  canvas.getContext('2d')!.drawImage(bitmap, 0, 0, canvas.width, canvas.height)
  bitmap.close()
  const blob = await new Promise<Blob | null>((resolve) => canvas.toBlob(resolve, 'image/webp', quality))
  if (!blob) throw new Error('Não foi possível processar a imagem.')
  return blob
}
