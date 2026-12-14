import { ChevronLeft, ChevronRight } from 'lucide-react'
import { Button } from '@/components/ui'

export function Pager({ page, pageSize, total, onChange }: { page: number; pageSize: number; total: number; onChange: (p: number) => void }) {
  const pages = Math.max(1, Math.ceil(total / pageSize))
  if (pages <= 1) return null
  return (
    <nav aria-label="Paginação" className="flex items-center justify-between gap-3 pt-2">
      <Button variant="secondary" size="sm" disabled={page <= 1} onClick={() => onChange(page - 1)} icon={<ChevronLeft className="h-4 w-4" aria-hidden />}>Anterior</Button>
      <span className="tabular text-sm text-muted">Página {page} de {pages}</span>
      <Button variant="secondary" size="sm" disabled={page >= pages} onClick={() => onChange(page + 1)}>Próxima<ChevronRight className="ml-1 h-4 w-4" aria-hidden /></Button>
    </nav>
  )
}
