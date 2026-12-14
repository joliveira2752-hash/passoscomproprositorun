import { PageHeader } from '@/components/ui'
import { RankingView } from '@/components/RankingView'

export function RankingAdminPage() {
  return (
    <div className="max-w-3xl">
      <PageHeader title="Ranking" description="Mesma visão dos integrantes. Quem oculta a participação não aparece para os outros." />
      <RankingView />
    </div>
  )
}
