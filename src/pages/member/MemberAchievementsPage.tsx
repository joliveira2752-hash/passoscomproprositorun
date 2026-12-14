import { useQuery } from '@tanstack/react-query'
import { Award, Lock } from 'lucide-react'
import { Card, EmptyState, ErrorState, PageHeader, Skeleton } from '@/components/ui'
import { ProgressBar } from '@/components/ProgressBar'
import { translateError } from '@/lib/errors'
import { formatDate, formatNumber } from '@/lib/format'
import { cn } from '@/lib/cn'
import { getMyAchievements } from '@/services/achievements'

const UNIT: Record<string, string> = { total_km: 'km', activity_count: 'atividades', attendance_count: 'presenças', challenge_completed: 'desafios' }

export function MemberAchievementsPage() {
  const q = useQuery({ queryKey: ['my-achievements'], queryFn: getMyAchievements })
  const unlocked = q.data?.filter((a) => a.unlocked_at).length ?? 0
  return (
    <div className="max-w-3xl">
      <PageHeader title="Conquistas" description={q.data ? `${unlocked} de ${q.data.length} desbloqueadas. Elas são liberadas automaticamente e não somem se uma atividade for corrigida.` : undefined} />
      {q.isLoading && <Skeleton className="h-48" />}
      {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data?.length === 0 && <EmptyState title="Nenhuma conquista cadastrada" />}
      <div className="grid gap-3 sm:grid-cols-2">
        {q.data?.map((a) => {
          const done = Boolean(a.unlocked_at)
          const pct = Math.min(100, ((a.current_value ?? 0) / (a.threshold ?? 1)) * 100)
          return (
            <Card key={a.id} className={cn(!done && 'opacity-80')}>
              <div className="flex items-start gap-3">
                <span className={cn('grid h-12 w-12 shrink-0 place-items-center rounded-full border', done ? 'border-gold bg-gold/10 text-gold' : 'border-border text-muted')}>
                  {done ? <Award className="h-6 w-6" aria-hidden /> : <Lock className="h-5 w-5" aria-hidden />}
                </span>
                <div className="min-w-0 flex-1">
                  <h2 className="font-display text-lg font-semibold">{a.title}</h2>
                  {a.description && <p className="text-sm text-muted">{a.description}</p>}
                  {done
                    ? <p className="mt-2 text-sm text-gold">Desbloqueada em {formatDate(a.unlocked_at!)}</p>
                    : <div className="mt-2"><ProgressBar percent={pct} label={`Progresso em ${a.title}`} />
                        <p className="tabular mt-1 text-xs text-muted">{formatNumber(a.current_value ?? 0, 2)} de {formatNumber(a.threshold ?? 0, 0)} {UNIT[a.achievement_type!]}</p></div>}
                </div>
              </div>
            </Card>
          )
        })}
      </div>
    </div>
  )
}
