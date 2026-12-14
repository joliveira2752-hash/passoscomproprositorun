import { useEffect, useRef, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/cn'

interface ModalProps {
  open: boolean
  onClose: () => void
  title: string
  description?: ReactNode
  children?: ReactNode
  footer?: ReactNode
  /** Impede fechar por Esc/fundo enquanto uma ação está em andamento. */
  dismissible?: boolean
  size?: 'sm' | 'md' | 'lg'
}

/**
 * Modal baseado no <dialog> nativo: foco preso, Esc e fundo inerte já vêm do
 * navegador. No celular aparece como folha inferior.
 */
export function Modal({ open, onClose, title, description, children, footer, dismissible = true, size = 'md' }: ModalProps) {
  const ref = useRef<HTMLDialogElement>(null)

  useEffect(() => {
    const dialog = ref.current
    if (!dialog) return
    if (open && !dialog.open) dialog.showModal()
    if (!open && dialog.open) dialog.close()
  }, [open])

  return (
    <dialog
      ref={ref}
      aria-labelledby="modal-title"
      onCancel={(e) => {
        e.preventDefault()
        if (dismissible) onClose()
      }}
      onClick={(e) => {
        if (dismissible && e.target === ref.current) onClose()
      }}
      className={cn(
        'm-0 mt-auto w-full max-w-none rounded-t-2xl border border-border bg-surface p-0 text-text',
        'backdrop:bg-black/70 sm:m-auto sm:rounded-card',
        { sm: 'sm:max-w-sm', md: 'sm:max-w-lg', lg: 'sm:max-w-2xl' }[size],
      )}
    >
      {open && (
        <div className="safe-bottom flex max-h-[90dvh] flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-border p-4 sm:p-5">
            <div>
              <h2 id="modal-title" className="text-xl leading-tight">{title}</h2>
              {description && <div className="mt-1 text-sm text-muted">{description}</div>}
            </div>
            {dismissible && (
              <button
                type="button"
                onClick={onClose}
                className="-m-2 grid min-h-touch min-w-touch place-items-center rounded-lg text-muted hover:text-text"
                aria-label="Fechar"
              >
                <X className="h-5 w-5" aria-hidden />
              </button>
            )}
          </div>
          {children && <div className="overflow-y-auto p-4 sm:p-5">{children}</div>}
          {footer && <div className="flex flex-col-reverse gap-2 border-t border-border p-4 sm:flex-row sm:justify-end sm:p-5">{footer}</div>}
        </div>
      )}
    </dialog>
  )
}
