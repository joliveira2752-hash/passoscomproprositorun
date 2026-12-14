import { createContext, useCallback, useContext, useMemo, useRef, useState, type ReactNode } from 'react'
import { CheckCircle2, Info, X, XCircle } from 'lucide-react'
import { cn } from '@/lib/cn'

type ToastTone = 'success' | 'error' | 'info'
interface ToastItem { id: number; tone: ToastTone; message: string }
interface ToastApi {
  success: (message: string) => void
  error: (message: string) => void
  info: (message: string) => void
}

const ToastContext = createContext<ToastApi | null>(null)

export function ToastProvider({ children }: { children: ReactNode }) {
  const [items, setItems] = useState<ToastItem[]>([])
  const nextId = useRef(1)

  const dismiss = useCallback((id: number) => setItems((list) => list.filter((t) => t.id !== id)), [])
  const push = useCallback((tone: ToastTone, message: string) => {
    const id = nextId.current++
    setItems((list) => [...list.slice(-2), { id, tone, message }])
    window.setTimeout(() => dismiss(id), tone === 'error' ? 6000 : 4000)
  }, [dismiss])

  const api = useMemo<ToastApi>(() => ({
    success: (m) => push('success', m),
    error: (m) => push('error', m),
    info: (m) => push('info', m),
  }), [push])

  return (
    <ToastContext.Provider value={api}>
      {children}
      <div
        aria-live="polite"
        className="pointer-events-none fixed inset-x-0 bottom-20 z-[60] flex flex-col items-center gap-2 px-4 md:bottom-6 md:items-end md:pr-6"
      >
        {items.map((t) => {
          const Icon = t.tone === 'success' ? CheckCircle2 : t.tone === 'error' ? XCircle : Info
          return (
            <div
              key={t.id}
              role={t.tone === 'error' ? 'alert' : 'status'}
              className={cn(
                'pointer-events-auto flex w-full max-w-sm items-start gap-3 rounded-card border bg-surface p-3 text-sm shadow-card',
                t.tone === 'success' && 'border-success/40',
                t.tone === 'error' && 'border-danger/40',
                t.tone === 'info' && 'border-border',
              )}
            >
              <Icon className={cn('mt-0.5 h-5 w-5 shrink-0', {
                'text-success': t.tone === 'success', 'text-danger': t.tone === 'error', 'text-gold': t.tone === 'info',
              })} aria-hidden />
              <p className="flex-1 text-text">{t.message}</p>
              <button type="button" onClick={() => dismiss(t.id)} className="text-muted hover:text-text" aria-label="Fechar aviso">
                <X className="h-4 w-4" aria-hidden />
              </button>
            </div>
          )
        })}
      </div>
    </ToastContext.Provider>
  )
}

export function useToast(): ToastApi {
  const ctx = useContext(ToastContext)
  if (!ctx) throw new Error('useToast precisa estar dentro de <ToastProvider>')
  return ctx
}
