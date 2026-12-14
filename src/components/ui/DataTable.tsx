import type { ReactNode } from 'react'
import { ArrowDown, ArrowUp, ChevronLeft, ChevronRight } from 'lucide-react'
import { Button } from './Button'
import { Skeleton } from './Skeleton'
import { EmptyState, ErrorState } from './States'
import { cn } from '@/lib/cn'

export interface Column<T> {
  key: string
  header: ReactNode
  cell: (row: T) => ReactNode
  sortable?: boolean
  className?: string
}

export interface SortState { key: string; direction: 'asc' | 'desc' }

interface DataTableProps<T> {
  columns: Column<T>[]
  rows: T[] | undefined
  rowKey: (row: T) => string
  /** Como a linha aparece no celular (lista de cartões). */
  mobileCard: (row: T) => ReactNode
  loading?: boolean
  error?: string | null
  onRetry?: () => void
  empty: { title: string; description?: ReactNode; action?: ReactNode }
  sort?: SortState
  onSortChange?: (sort: SortState) => void
  /** Paginação no servidor (seção 16). */
  pagination?: { page: number; pageSize: number; total: number; onPageChange: (page: number) => void }
  caption?: string
}

/**
 * Tabela com ordenação e paginação controladas pelo chamador (servidor).
 * No celular vira lista de cartões.
 */
export function DataTable<T>({
  columns, rows, rowKey, mobileCard, loading, error, onRetry, empty, sort, onSortChange, pagination, caption,
}: DataTableProps<T>) {
  if (error) return <ErrorState message={error} onRetry={onRetry} />
  if (loading || !rows) {
    return (
      <div className="space-y-2" role="status" aria-label="Carregando">
        {Array.from({ length: 5 }).map((_, i) => <Skeleton key={i} className="h-14" />)}
      </div>
    )
  }
  if (rows.length === 0) return <EmptyState title={empty.title} description={empty.description} action={empty.action} />

  const totalPages = pagination ? Math.max(1, Math.ceil(pagination.total / pagination.pageSize)) : 1

  return (
    <div>
      {/* Celular: cartões */}
      <ul className="space-y-2 md:hidden">
        {rows.map((row) => (
          <li key={rowKey(row)} className="rounded-card border border-border bg-surface p-4">{mobileCard(row)}</li>
        ))}
      </ul>

      {/* Tablet/desktop: tabela */}
      <div className="hidden overflow-x-auto rounded-card border border-border md:block">
        <table className="w-full text-left text-sm">
          {caption && <caption className="sr-only">{caption}</caption>}
          <thead className="bg-surface-2 text-xs uppercase tracking-wider text-muted">
            <tr>
              {columns.map((col) => {
                const active = sort?.key === col.key
                return (
                  <th
                    key={col.key}
                    scope="col"
                    className={cn('px-4 py-3 font-medium', col.className)}
                    aria-sort={active ? (sort.direction === 'asc' ? 'ascending' : 'descending') : undefined}
                  >
                    {col.sortable && onSortChange ? (
                      <button
                        type="button"
                        className="inline-flex items-center gap-1 hover:text-text"
                        onClick={() => onSortChange({
                          key: col.key,
                          direction: active && sort.direction === 'asc' ? 'desc' : 'asc',
                        })}
                      >
                        {col.header}
                        {active && (sort.direction === 'asc'
                          ? <ArrowUp className="h-3.5 w-3.5" aria-hidden />
                          : <ArrowDown className="h-3.5 w-3.5" aria-hidden />)}
                      </button>
                    ) : col.header}
                  </th>
                )
              })}
            </tr>
          </thead>
          <tbody className="divide-y divide-border bg-surface">
            {rows.map((row) => (
              <tr key={rowKey(row)} className="hover:bg-surface-2/60">
                {columns.map((col) => (
                  <td key={col.key} className={cn('px-4 py-3 align-middle', col.className)}>{col.cell(row)}</td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      {pagination && totalPages > 1 && (
        <nav className="mt-4 flex items-center justify-between gap-2 text-sm text-muted" aria-label="Paginação">
          <span className="tabular">Página {pagination.page} de {totalPages} · {pagination.total} registros</span>
          <div className="flex gap-2">
            <Button variant="secondary" size="sm" aria-label="Página anterior" disabled={pagination.page <= 1}
              onClick={() => pagination.onPageChange(pagination.page - 1)}>
              <ChevronLeft className="h-4 w-4" aria-hidden />
            </Button>
            <Button variant="secondary" size="sm" aria-label="Próxima página" disabled={pagination.page >= totalPages}
              onClick={() => pagination.onPageChange(pagination.page + 1)}>
              <ChevronRight className="h-4 w-4" aria-hidden />
            </Button>
          </div>
        </nav>
      )}
    </div>
  )
}
