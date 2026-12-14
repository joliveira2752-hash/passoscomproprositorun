import { useQuery } from '@tanstack/react-query'
import { Bar, BarChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import { CalendarDays, EyeOff, Trophy } from 'lucide-react'
import { ButtonLink, Card, CardHeader, EmptyState, ErrorState, PageHeader, Skeleton, Stat } from '@/components/ui'
import { Link } from 'react-router-dom'
import { ProgressBar } from '@/components/ProgressBar'
import { MemberAvatar } from '@/components/MemberAvatar'
import { useAuth } from '@/hooks/useAuth'
import { translateError } from '@/lib/errors'
import { firstName, formatDateOnly, formatDateTime, formatDuration, formatKm, formatNumber } from '@/lib/format'
import { getMemberDashboard } from '@/services/dashboard'

const MONTH_ABBR = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez']

export function MemberDashboardPage() {
  const { profile } = useAuth()
  const q = useQuery({ queryKey: ['member-dashboard'], queryFn: getMemberDashboard, staleTime: 30_000 })
  const d = q.data

  const chart = (d?.monthly_km ?? []).map((m) => ({ label: MONTH_ABBR[Number(m.month.slice(5, 7)) - 1] ?? m.month, km: Number(m.km) }))

  return (
    <div className="max-w-5xl space-y-6">
      <div className="flex items-center gap-4">
        <MemberAvatar name={profile?.full_name ?? null} path={profile?.avatar_path} size="lg" />
        <PageHeader title={`Olá, ${firstName(profile?.full_name)}!`} description="Seu resumo na Passos com Propósito." />
      </div>

      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <ButtonLink to="/app/registrar" size="lg" className="w-full">Registrar corrida</ButtonLink>
        <ButtonLink to="/app/agenda" size="lg" variant="outline" className="w-full">Confirmar presença</ButtonLink>
        <ButtonLink to="/app/ranking" size="lg" variant="outline" className="w-full">Ver ranking</ButtonLink>
        <ButtonLink to="/app/desafios" size="lg" variant="outline" className="w-full">Ver desafios</ButtonLink>
      </div>

      {q.isLoading && <Skeleton className="h-48" />}
      {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}

      {d && (
        <>
          <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <Stat label="Km no mês" value={formatKm(d.km_month)} />
            <Stat label="Km no ano" value={formatKm(d.km_year)} />
            <Stat label="Atividades" value={formatNumber(d.activities_total, 0)} />
            <Stat label="Presenças" value={formatNumber(d.attendances_total, 0)} />
          </div>

          <div className="grid gap-4 md:grid-cols-2">
            <Card>
              <CardHeader title="Minha posição" />
              {d.ranking.hidden ? (
                <p className="flex items-center gap-2 text-muted"><EyeOff className="h-4 w-4" aria-hidden /> Fora do ranking público</p>
              ) : d.ranking.position ? (
                <p className="flex items-center gap-2"><Trophy className="h-5 w-5 text-gold" aria-hidden />
                  <span className="tabular font-display text-3xl font-semibold">{d.ranking.position}º</span>
                  <span className="text-sm text-muted">em km neste mês</span></p>
              ) : (
                <p className="text-muted">Sem posição ainda neste mês. Registre uma atividade!</p>
              )}
            </Card>
            <Card>
              <CardHeader title="Próximo encontro" />
              {d.next_event ? (
                <div className="flex items-start gap-3"><CalendarDays className="mt-1 h-5 w-5 shrink-0 text-gold" aria-hidden />
                  <div><p className="font-medium">{d.next_event.title}</p>
                    <p className="text-sm text-muted">{formatDateTime(d.next_event.starts_at)} · {d.next_event.location}</p>
                    <p className="text-sm text-gold">{d.next_event.my_confirmation === 'confirmed' ? 'Você confirmou presença' : 'Presença ainda não confirmada'}</p></div></div>
              ) : <p className="text-muted">Novo encontro em breve.</p>}
            </Card>
          </div>

          <Card>
            <CardHeader title="Quilômetros por mês" subtitle="Últimos 12 meses (atividades aprovadas)" />
            <div className="h-56" role="img" aria-label="Gráfico de barras com os quilômetros dos últimos 12 meses">
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={chart} margin={{ top: 8, right: 4, left: -16, bottom: 0 }}>
                  <CartesianGrid vertical={false} stroke="#2a2a2a" />
                  <XAxis dataKey="label" tick={{ fill: '#a3a3a3', fontSize: 12 }} axisLine={false} tickLine={false} />
                  <YAxis tick={{ fill: '#a3a3a3', fontSize: 12 }} axisLine={false} tickLine={false} allowDecimals={false} />
                  <Tooltip cursor={{ fill: 'rgba(212,175,55,0.08)' }} contentStyle={{ background: '#141414', border: '1px solid #2a2a2a', borderRadius: 8 }}
                    formatter={(v) => [formatKm(Number(v)), 'Distância']} />
                  <Bar dataKey="km" fill="#D4AF37" radius={[4, 4, 0, 0]} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          </Card>

          <div className="grid gap-4 md:grid-cols-2">
            <Card>
              <CardHeader title="Aguardando aprovação" />
              {d.pending_activities.length === 0 ? <p className="text-muted">Nenhuma atividade pendente.</p> : (
                <ul className="divide-y divide-border">
                  {d.pending_activities.map((a) => (
                    <li key={a.id} className="tabular flex items-center justify-between py-2 text-sm">
                      <span>{formatDateOnly(a.activity_date)}</span><span>{formatKm(a.distance_km)} · {formatDuration(a.duration_seconds)}</span>
                    </li>
                  ))}
                </ul>
              )}
            </Card>
            <Card>
              <CardHeader title="Rejeitadas recentemente" />
              {d.rejected_recent.length === 0 ? <p className="text-muted">Nada por aqui.</p> : (
                <ul className="space-y-2">
                  {d.rejected_recent.map((a) => (
                    <li key={a.id} className="rounded-lg border border-danger/30 bg-danger-soft px-3 py-2 text-sm">
                      <p className="tabular text-text">{formatDateOnly(a.activity_date)} · {formatKm(a.distance_km)}</p>
                      <p className="text-danger">Motivo: {a.rejection_reason}</p>
                    </li>
                  ))}
                </ul>
              )}
            </Card>
          </div>

          <Card>
            <CardHeader title="Desafios ativos" action={<Link to="/app/desafios" className="text-sm text-gold underline">Ver todos</Link>} />
            {d.challenges.length === 0 ? <p className="text-muted">Nenhum desafio ativo no momento.</p> : (
              <ul className="space-y-3">{d.challenges.map((c) => (
                <li key={c.id}><div className="mb-1 flex justify-between text-sm"><span>{c.title}</span>
                  <span className="tabular text-muted">{formatNumber(c.progress, 1)} / {formatNumber(c.goal, 0)} {c.unit}</span></div>
                  <ProgressBar percent={(c.progress / c.goal) * 100} label={`Progresso em ${c.title}`} /></li>
              ))}</ul>
            )}
          </Card>

          <Card>
            <CardHeader title="Conquistas" action={<Link to="/app/conquistas" className="text-sm text-gold underline">Ver todas ({d.achievements_total})</Link>} />
            {d.achievements_recent.length === 0 ? (
              <EmptyState title="Nenhuma conquista ainda" description="Elas aparecem aqui assim que forem desbloqueadas." />
            ) : (
              <ul className="space-y-1">{d.achievements_recent.map((a) => (
                <li key={a.id} className="flex justify-between text-sm"><span>{a.title}</span><span className="text-muted">{formatDateOnly(a.unlocked_at.slice(0, 10))}</span></li>
              ))}</ul>
            )}
          </Card>
        </>
      )}
    </div>
  )
}
