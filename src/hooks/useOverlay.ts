import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'

/** Para menus/gavetas: trava a rolagem, fecha com Esc e ao mudar de rota. */
export function useOverlay(open: boolean, close: () => void) {
  const { pathname } = useLocation()

  useEffect(() => { close() }, [pathname]) // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!open) return
    const previous = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') close() }
    window.addEventListener('keydown', onKey)
    return () => {
      document.body.style.overflow = previous
      window.removeEventListener('keydown', onKey)
    }
  }, [open, close])
}
