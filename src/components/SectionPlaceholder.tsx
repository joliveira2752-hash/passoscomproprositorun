import type { ReactNode } from 'react'
import { Hourglass } from 'lucide-react'
import { EmptyState, PageHeader } from '@/components/ui'

/**
 * Página cuja funcionalidade chega numa fase posterior. Mostra um estado
 * vazio honesto — sem dados fictícios e sem botões sem ação.
 */
export function SectionPlaceholder({ title, description, eyebrow, children }: {
  title: string
  description?: string
  eyebrow?: string
  children?: ReactNode
}) {
  return (
    <div>
      <PageHeader title={title} description={description} eyebrow={eyebrow} />
      {children ?? (
        <EmptyState
          icon={<Hourglass className="h-6 w-6" aria-hidden />}
          title="Em preparação"
          description="Esta seção está sendo preparada e ficará disponível em breve."
        />
      )}
    </div>
  )
}
