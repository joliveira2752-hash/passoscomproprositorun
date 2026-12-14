import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { EyeOff, Trophy } from 'lucide-react'
import { Badge, Card, EmptyState, ErrorState, Select, Skeleton } from '@/components/ui'
import { MemberAvatar } from '@/components/MemberAvatar'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { translateError } from '@/lib/errors'
import { appTodayISO, formatKm, formatNumber } from '@/lib/format'
import { cn } from '@/lib/cn'
import { getRanking, type RankingCategory, type RankingPeriod } from '@/services/ranking'

const MONTHS = ['Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho', 'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro']
const CATEGORY_LABEL: Record<RankingCategory, string> = { km: 'Quilômetros', activities: 'Atividades', attendance: 'Presenças' }

function formatMetric(category: RankingCategory, v: number) {
  return category === 'km' ? formatKm(v) : formatNumber(v, 0)
}

/** Ranking calculado no banco (nada é zerado: cada mês é só um filtro de data). */
export function RankingView() {
  const today = appTodayISO()
  const [category, setCategory] = useState<RankingCategory>('km')
  const [period, setPeriod] = useState<RankingPeriod>('monthly')
  const [year, setYear] = useState(Number(today.slice(0, 4)))
  const [month, setMonth] = useState(Number(today.slice(5, 7)))
  const currentYear = Number(today.slice(0, 4))
  const years = Array.from({ length: 6 }, (_, i) => currentYear - i)

  const q = useQuery({
    queryKey: ['ranking', category, period, year, month],
    queryFn: () => getRanking(category, period, period === 'all' ? null : year, period === 'monthly' ? month : null),
    placeholderData: (p) => p,
  })
  const rows = q.data ?? []
  const hiddenSelf = rows.find((r) => r.hidden_self)

  return (
    <div className="space-y-4">
      <SegmentedTabs label="Categoria" value={category} onChange={setCategory}
        options={(Object.keys(CATEGORY_LABEL) as RankingCategory[]).map((c) => ({ value: c, label: CATEGORY_LABEL[c] }))} />
      <SegmentedTabs label="Período" value={period} onChange={setPeriod}
        options={[{ value: 'monthly', label: 'Mensal' }, { value: 'yearly', label: 'Anual' }, { value: 'all', label: 'Geral' }]} />
      {period !== 'all' && (
        <div className="grid max-w-sm grid-cols-2 gap-3">
          {period === 'monthly' && (
            <Select label="Mês" value={month} onChange={(e) => setMonth(Number(e.target.value))}>
              {MONTHS.map((m, i) => <option key={m} value={i + 1}>{m}</option>)}
            </Select>
          )}
          <Select label="Ano" value={year} onChange={(e) => setYear(Number(e.target.value))}>
            {years.map((y) => <option key={y} value={y}>{y}</option>)}
          </Select>
        </div>
      )}

      {hiddenSelf && (
        <p className="flex items-center gap-2 rounded-lg border border-warning/30 bg-warning-soft px-3 py-2 text-sm text-warning">
          <EyeOff className="h-4 w-4 shrink-0" aria-hidden /> Você está oculto no ranking: só você vê esta posição. Ajuste em “Meu perfil”.
        </p>
      )}

      {q.isLoading && <Skeleton className="h-64" />}
      {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {q.data && rows.length === 0 && (
        <EmptyState icon={<Trophy className="h-6 w-6" aria-hidden />} title="Ainda não há resultados neste período"
          description="Só atividades aprovadas entram no ranking." />
      )}
      {rows.length > 0 && (
        <Card className="p-0">
          <ol>
            {rows.map((r) => (
              <li key={`${r.user_id}-${r.rank_position}`}
                className={cn('flex min-h-[64px] items-center gap-3 border-b border-border px-4 py-2 last:border-0', r.is_me && 'bg-gold/5')}>
                <span className={cn('tabular w-8 shrink-0 text-center font-display text-xl font-semibold', (r.rank_position ?? 99) <= 3 ? 'text-gold' : 'text-muted')}>
                  {r.rank_position}º
                </span>
                <MemberAvatar name={r.full_name} path={r.avatar_path} size="sm" />
                <span className="min-w-0 flex-1 truncate">{r.full_name}{r.is_me && <Badge tone="gold" className="ml-2">Você</Badge>}</span>
                <span className="tabular font-semibold">{formatMetric(category, r.metric_value ?? 0)}</span>
              </li>
            ))}
          </ol>
        </Card>
      )}
    </div>
  )
}
