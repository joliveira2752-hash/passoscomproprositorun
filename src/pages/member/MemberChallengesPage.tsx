import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import { Badge, Button, Card, EmptyState, ErrorState, Modal, PageHeader, Skeleton, useToast } from '@/components/ui'
import { ChallengeStatusBadge, daysLeftLabel, formatAmount, period, unitOf } from '@/components/ChallengeBits'
import { MemberAvatar } from '@/components/MemberAvatar'
import { ProgressBar } from '@/components/ProgressBar'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { CHALLENGE_GOAL_LABELS, type ChallengeGoalType } from '@/lib/constants'
import { translateError } from '@/lib/errors'
import { formatDateOnly, formatNumber } from '@/lib/format'
import { getChallengeProgress, joinChallenge, leaveChallenge, listChallenges, type ChallengeRow } from '@/services/challenges'

function Details({ id, onClose }: { id: string | null; onClose: () => void }) {
  const q = useQuery({ queryKey: ['challenge', id], queryFn: () => getChallengeProgress(id!), enabled: Boolean(id) })
  const d = q.data
  const individual = d && d.goal_type !== 'collective_km'
  return (
    <Modal open={Boolean(id)} onClose={onClose} title={d?.title ?? 'Desafio'} size="lg" description={d ? period(d.start_date, d.end_date) : undefined}>
      {q.isLoading && <Skeleton className="h-48" />}
      {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
      {d && (
        <div className="space-y-4">
          {d.description && <p className="whitespace-pre-line text-muted">{d.description}</p>}
          <div>
            <div className="mb-1 flex justify-between text-sm"><span>{individual ? 'Meu progresso' : 'Progresso coletivo'}</span>
              <span className="tabular">{formatAmount(d.progress, d.goal_type)} de {formatAmount(d.goal_value, d.goal_type)} ({formatNumber(d.percent, 1)}%)</span></div>
            <ProgressBar percent={d.percent} label="Progresso do desafio" />
          </div>
          <div>
            <p className="mb-2 text-sm font-medium">Evolução acumulada por dia</p>
            <div className="h-48" role="img" aria-label="Gráfico da evolução acumulada por dia">
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={d.daily.map((p) => ({ label: formatDateOnly(p.day).slice(0, 5), value: Number(p.value) }))} margin={{ top: 8, right: 4, left: -16, bottom: 0 }}>
                  <CartesianGrid vertical={false} stroke="#2a2a2a" />
                  <XAxis dataKey="label" tick={{ fill: '#a3a3a3', fontSize: 11 }} axisLine={false} tickLine={false} />
                  <YAxis tick={{ fill: '#a3a3a3', fontSize: 11 }} axisLine={false} tickLine={false} allowDecimals={false} />
                  <Tooltip contentStyle={{ background: '#141414', border: '1px solid #2a2a2a', borderRadius: 8 }} formatter={(v) => [`${formatNumber(Number(v), 2)} ${unitOf(d.goal_type)}`, 'Acumulado']} />
                  <Area type="monotone" dataKey="value" stroke="#D4AF37" fill="#D4AF37" fillOpacity={0.18} />
                </AreaChart>
              </ResponsiveContainer>
            </div>
          </div>
          <div>
            <p className="mb-2 text-sm font-medium">Participantes ({d.participants_count})</p>
            {d.participants.length === 0 ? <p className="text-sm text-muted">Ninguém pontuou ainda.</p> : (
              <ul className="divide-y divide-border">
                {d.participants.map((p) => (
                  <li key={p.user_id} className="flex items-center gap-3 py-2">
                    <MemberAvatar name={p.full_name} path={p.avatar_path} size="sm" />
                    <div className="min-w-0 flex-1">
                      <p className="truncate">{p.full_name}{p.is_me && <Badge tone="gold" className="ml-2">Você</Badge>}{p.completed && <Badge tone="success" className="ml-2">Concluiu</Badge>}</p>
                      {individual && <ProgressBar percent={p.percent} label={`Progresso de ${p.full_name}`} />}
                    </div>
                    <span className="tabular text-sm">{formatAmount(p.value, d.goal_type)}</span>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </div>
      )}
    </Modal>
  )
}

export function MemberChallengesPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const [tab, setTab] = useState<'active' | 'finished'>('active')
  const [openId, setOpenId] = useState<string | null>(null)
  const q = useQuery({ queryKey: ['challenges', tab], queryFn: () => listChallenges(tab) })
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['challenges'] }); void qc.invalidateQueries({ queryKey: ['challenge'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] }) }
  const toggle = useMutation({
    mutationFn: ({ c, join }: { c: ChallengeRow; join: boolean }) => (join ? joinChallenge(c.id!) : leaveChallenge(c.id!)),
    onSuccess: (_d, v) => { toast.success(v.join ? 'Inscrição feita!' : 'Você saiu do desafio.'); refresh() },
    onError: (e) => toast.error(translateError(e)),
  })

  return (
    <div className="max-w-3xl">
      <PageHeader title="Desafios" description="Metas da comunidade. O progresso é calculado com atividades aprovadas e presenças efetivas." />
      <SegmentedTabs label="Situação" value={tab} onChange={setTab} options={[{ value: 'active', label: 'Ativos' }, { value: 'finished', label: 'Encerrados' }]} />
      <div className="mt-4 space-y-3">
        {q.isLoading && [0, 1].map((i) => <Skeleton key={i} className="h-36" />)}
        {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
        {q.data?.length === 0 && <EmptyState title={tab === 'active' ? 'Nenhum desafio ativo no momento' : 'Nenhum desafio encerrado'} description={tab === 'active' ? 'Quando a organização publicar um desafio, ele aparece aqui.' : undefined} />}
        {q.data?.map((c) => {
          const individual = c.goal_type !== 'collective_km'
          const enrolled = !c.requires_enrollment || c.joined
          return (
            <Card key={c.id}>
              <div className="mb-2 flex flex-wrap items-start justify-between gap-2">
                <div><h2 className="font-display text-xl font-semibold">{c.title}</h2>
                  <p className="text-sm text-muted">{CHALLENGE_GOAL_LABELS[c.goal_type as ChallengeGoalType].label} · {period(c.start_date!, c.end_date!)}</p></div>
                <div className="flex gap-1.5"><ChallengeStatusBadge status={c.status!} />{daysLeftLabel(c.status!, c.days_left!) && <Badge>{daysLeftLabel(c.status!, c.days_left!)}</Badge>}</div>
              </div>
              {c.description && <p className="mb-2 line-clamp-2 text-sm text-muted">{c.description}</p>}
              {enrolled ? (
                <div className="mb-3">
                  <div className="mb-1 flex justify-between text-sm"><span>{individual ? 'Meu progresso' : 'Progresso coletivo'}</span>
                    <span className="tabular">{formatAmount(c.progress!, c.goal_type!)} / {formatAmount(c.goal_value!, c.goal_type!)}</span></div>
                  <ProgressBar percent={c.percent!} label={`Progresso em ${c.title}`} />
                </div>
              ) : <p className="mb-3 text-sm text-muted">Inscreva-se para participar e acompanhar seu progresso.</p>}
              <div className="flex flex-wrap items-center gap-2">
                {c.status === 'active' && c.requires_enrollment && !c.joined && <Button loading={toggle.isPending} onClick={() => toggle.mutate({ c, join: true })}>Participar</Button>}
                {c.status === 'active' && c.requires_enrollment && c.joined && <Button variant="ghost" loading={toggle.isPending} onClick={() => toggle.mutate({ c, join: false })}>Sair do desafio</Button>}
                <Button variant="secondary" onClick={() => setOpenId(c.id!)}>Ver detalhes</Button>
                <span className="text-xs text-muted">{c.participants_count} participante(s)</span>
              </div>
            </Card>
          )
        })}
      </div>
      <Details id={openId} onClose={() => setOpenId(null)} />
    </div>
  )
}
