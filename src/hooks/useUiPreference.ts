import { useCallback, useState } from 'react'

/**
 * Preferência de interface persistida no navegador (uso permitido de
 * localStorage pela seção 3: apenas preferências de UI, nunca dados).
 */
export function useUiPreference<T extends string | boolean>(key: string, initial: T) {
  const storageKey = `ppr.ui.${key}`
  const [value, setValue] = useState<T>(() => {
    try {
      const raw = window.localStorage.getItem(storageKey)
      return raw === null ? initial : (JSON.parse(raw) as T)
    } catch {
      return initial
    }
  })
  const update = useCallback((next: T) => {
    setValue(next)
    try { window.localStorage.setItem(storageKey, JSON.stringify(next)) } catch { /* modo privado */ }
  }, [storageKey])
  return [value, update] as const
}
