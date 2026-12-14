import { Database } from 'lucide-react'
import { isSupabaseConfigured } from '@/lib/supabase'

/** Faixa global quando o Supabase não está configurado (regra 0.3). */
export function ConnectionBanner() {
  if (isSupabaseConfigured) return null
  return (
    <div role="status" className="border-b border-warning/30 bg-warning-soft">
      <p className="container-page flex items-center gap-2 py-2 text-xs text-text sm:text-sm">
        <Database className="h-4 w-4 shrink-0 text-warning" aria-hidden />
        <span><strong className="font-semibold">Conexão com o banco não configurada.</strong>{' '}
          <span className="text-muted">Os dados aparecerão quando o Supabase for conectado.</span></span>
      </p>
    </div>
  )
}
