import { useEffect, useState, type ReactNode } from 'react'
import { Modal } from './Modal'
import { Button } from './Button'
import { Input, Textarea } from './Field'

interface ConfirmDialogProps {
  open: boolean
  onClose: () => void
  title: string
  description?: ReactNode
  confirmLabel?: string
  tone?: 'primary' | 'danger'
  /** Exige motivo (rejeição, suspensão, cancelamento...). */
  reason?: { label: string; minLength?: number; maxLength?: number }
  /** Exige digitar um texto exato para confirmar (ex.: nome na transferência de owner). */
  confirmText?: string
  onConfirm: (reason: string) => Promise<void> | void
}

/** Confirmação para ações destrutivas ou irreversíveis (seção 22). */
export function ConfirmDialog({
  open, onClose, title, description, confirmLabel = 'Confirmar', tone = 'primary', reason, confirmText, onConfirm,
}: ConfirmDialogProps) {
  const [reasonText, setReasonText] = useState('')
  const [typed, setTyped] = useState('')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (open) { setReasonText(''); setTyped(''); setBusy(false) }
  }, [open])

  const minLength = reason?.minLength ?? 3
  const reasonOk = !reason || reasonText.trim().length >= minLength
  const typedOk = !confirmText || typed.trim() === confirmText.trim()

  async function handleConfirm() {
    setBusy(true)
    try {
      await onConfirm(reasonText.trim())
      onClose()
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      open={open}
      onClose={onClose}
      title={title}
      description={description}
      dismissible={!busy}
      size="sm"
      footer={
        <>
          <Button variant="ghost" onClick={onClose} disabled={busy}>Cancelar</Button>
          <Button variant={tone === 'danger' ? 'danger' : 'primary'} loading={busy} disabled={!reasonOk || !typedOk} onClick={handleConfirm}>
            {confirmLabel}
          </Button>
        </>
      }
    >
      {(reason || confirmText) && (
        <div className="space-y-4">
          {reason && (
            <Textarea
              label={reason.label}
              required
              rows={3}
              maxLength={reason.maxLength ?? 500}
              value={reasonText}
              onChange={(e) => setReasonText(e.target.value)}
              hint={`Mínimo de ${minLength} caracteres.`}
            />
          )}
          {confirmText && (
            <Input
              label={`Digite "${confirmText}" para confirmar`}
              required
              value={typed}
              onChange={(e) => setTyped(e.target.value)}
              autoComplete="off"
            />
          )}
        </div>
      )}
    </Modal>
  )
}
