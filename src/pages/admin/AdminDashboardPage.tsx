import { useQuery } from '@tanstack/react-query'
import { Bar, BarChart, CartesianGrid, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import { Card, CardHeader, EmptyState, ErrorState, PageHeader, Skeleton, Stat } from '@/components/ui'
import { translateError } from '@/lib/errors'
import { formatKm, formatNumber } from '@/lib/format'
import { getAdminDashboard } from '@/services/public'

const MONTHS = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez']
const mlabel = (m: string) => MONTHS[Number(m.slice(5, 7)) - 1] ?? m

function Chart({ title, empty, children }: { title: string; empty: boolean; children: React.ReactElement }) {
  return (
    <Card>
      <CardHeader title={title} />
      {empty ? <p className="py-8 text-center text-sm text-muted">Sem dados ainda.</p> : <div className="h-56" role="img" aria-label={title}><ResponsiveContainer width="100%" height="100%">{children}</ResponsiveContainer></div>}
    </Card>
  )
}

export function AdminDashboardPage() {
  const q = useQuery({ queryKey: ['admin-dashboard'], queryFn: getAdminDashboard, refetchOnWindowFocus: true })
  if (q.isLoading) return <Skeleton className="h-64" />
  if (q.error || !q.data) return <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />
  const d = q.data
  const km = d.km_by_month.map((x) => ({ ...x, label: mlabel(x.month) }))
  const growth = d.growth_by_month.map((x) => ({ ...x, label: mlabel(x.month) }))
  const part = d.participation.map((x) => ({ name: x.title.slice(0, 14), Confirmados: x.confirmed, Presentes: x.present }))
  const hasKm = km.some((x) => x.km > 0)
  return (
    <div className="space-y-6">
      <PageHeader eyebrow="Painel administrativo" title="Dashboard" description="Visão geral da comunidade." />
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <Stat label="Integrantes aprovados" value={formatNumber(d.approved_members)} />
        <Stat label="Solicitações pendentes" value={formatNumber(d.pending_requests)} />
        <Stat label="Atividades aguardando" value={formatNumber(d.pending_activities)} />
        <Stat label="Km no mês" value={formatKm(d.km_month)} />
        <Stat label="Eventos agendados" value={formatNumber(d.scheduled_events)} />
        <Stat label="Presenças no mês" value={formatNumber(d.attendances_month)} />
        <Stat label="Desafios ativos" value={formatNumber(d.active_challenges)} />
      </div>
      {d.approved_members === 0 && <EmptyState title="Ainda não há integrantes aprovados" />}
      <div className="grid gap-4 lg:grid-cols-2">
        <Chart title="Quilômetros por mês" empty={!hasKm}>
          <BarChart data={km}><CartesianGrid strokeDasharray="3 3" stroke="#333" /><XAxis dataKey="label" /><YAxis /><Tooltip /><Bar dataKey="km" name="Km" fill="#D4AF37" /></BarChart>
        </Chart>
        <Chart title="Atividades por mês" empty={!hasKm}>
          <BarChart data={km}><CartesianGrid strokeDasharray="3 3" stroke="#333" /><XAxis dataKey="label" /><YAxis allowDecimals={false} /><Tooltip /><Bar dataKey="activities" name="Atividades" fill="#8aa" /></BarChart>
        </Chart>
        <Chart title="Participação: confirmados × presentes" empty={part.length === 0}>
          <BarChart data={part}><CartesianGrid strokeDasharray="3 3" stroke="#333" /><XAxis dataKey="name" /><YAxis allowDecimals={false} /><Tooltip /><Bar dataKey="Confirmados" fill="#8aa" /><Bar dataKey="Presentes" fill="#D4AF37" /></BarChart>
        </Chart>
        <Chart title="Crescimento da comunidade" empty={d.approved_members === 0}>
          <LineChart data={growth}><CartesianGrid strokeDasharray="3 3" stroke="#333" /><XAxis dataKey="label" /><YAxis allowDecimals={false} /><Tooltip /><Line dataKey="members" name="Integrantes" stroke="#D4AF37" strokeWidth={2} /></LineChart>
        </Chart>
      </div>
    </div>
  )
}
