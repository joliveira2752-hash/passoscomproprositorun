import { PageHeader } from '@/components/ui'
import { RankingView } from '@/components/RankingView'

export function MemberRankingPage() {
  return (
    <div className="max-w-3xl">
      <PageHeader title="Ranking" description="Só atividades aprovadas contam. Empates dividem a mesma posição." />
      <RankingView />
    </div>
  )
}
