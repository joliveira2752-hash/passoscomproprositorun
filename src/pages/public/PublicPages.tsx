import { useState, type ReactNode } from 'react'
import { useQuery } from '@tanstack/react-query'
import { MapPin } from 'lucide-react'
import { Avatar, Badge, ButtonLink, Card, EmptyState, ErrorState, Skeleton, Stat } from '@/components/ui'
import { SegmentedTabs } from '@/components/SegmentedTabs'
import { EVENT_TYPE_LABELS, type EventType } from '@/lib/constants'
import { translateError } from '@/lib/errors'
import { formatKm, formatLongDate, formatNumber, formatTime } from '@/lib/format'
import { getPublicSettings } from '@/services/profiles'
import {
  getPublicAchievements, getPublicEvents, getPublicGallery, getPublicMembers, getPublicOverview, getPublicRanking, publicMediaUrl,
} from '@/services/public'

function Shell({ eyebrow, title, description, children }: { eyebrow: string; title: string; description?: string; children: ReactNode }) {
  return (
    <div className="container-page py-10 sm:py-16">
      <p className="eyebrow">{eyebrow}</p>
      <h1 className="mt-2 text-4xl sm:text-5xl">{title}</h1>
      {description && <p className="mt-3 max-w-2xl text-muted">{description}</p>}
      <div className="mt-8 space-y-6">{children}</div>
    </div>
  )
}

function Load<T>({ q, empty, children }: { q: { isLoading: boolean; error: unknown; data: T | undefined; refetch: () => void }; empty?: ReactNode; children: (d: T) => ReactNode }) {
  if (q.isLoading) return <Skeleton className="h-32" />
  if (q.error) return <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />
  if (q.data === undefined || (Array.isArray(q.data) && q.data.length === 0)) return <>{empty}</>
  return <>{children(q.data)}</>
}

export function CommunityPage() {
  const settings = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings })
  const overview = useQuery({ queryKey: ['public-overview'], queryFn: getPublicOverview })
  const [period, setPeriod] = useState<'monthly' | 'yearly' | 'all'>('monthly')
  const ranking = useQuery({ queryKey: ['public-ranking', period], queryFn: () => getPublicRanking(period), enabled: settings.data?.public_ranking_enabled === true })
  return (
    <Shell eyebrow="Quem somos" title="Nossa comunidade" description={settings.data?.tagline}>
      {settings.data?.about_text && <p className="max-w-3xl whitespace-pre-line text-lg text-muted">{settings.data.about_text}</p>}
      <Load q={overview}>{(o) => (
        <div className="grid gap-3 sm:grid-cols-3">
          <Stat label="Integrantes" value={formatNumber(o.members)} />
          <Stat label="Quilômetros percorridos" value={formatKm(o.km_total)} />
          <Stat label="Encontros realizados" value={formatNumber(o.events_held)} />
        </div>
      )}</Load>
      {settings.data?.public_ranking_enabled && (
        <Card>
          <h2 className="mb-3 text-xl">Ranking de quilômetros</h2>
          <SegmentedTabs label="Período" value={period} onChange={setPeriod} options={[{ value: 'monthly', label: 'Mês' }, { value: 'yearly', label: 'Ano' }, { value: 'all', label: 'Geral' }]} className="mb-3" />
          <Load q={ranking} empty={<p className="text-sm text-muted">Ainda não há quilômetros aprovados neste período.</p>}>{(rows) => (
            <ol className="divide-y divide-border">
              {rows.map((r) => <li key={r.rank_position} className="flex items-center justify-between py-2"><span>{r.rank_position}º {r.full_name}</span><strong className="tabular">{formatKm(r.metric_value ?? 0)}</strong></li>)}
            </ol>
          )}</Load>
        </Card>
      )}
      <ButtonLink to="/participar" size="lg">Quero fazer parte</ButtonLink>
    </Shell>
  )
}

export function PublicAgendaPage() {
  const [scope, setScope] = useState<'upcoming' | 'past'>('upcoming')
  const q = useQuery({ queryKey: ['public-events', scope], queryFn: () => getPublicEvents(scope) })
  return (
    <Shell eyebrow="Encontros" title="Agenda" description="Treinos coletivos, longões e corridas de rua abertos ao público.">
      <SegmentedTabs label="Período" value={scope} onChange={setScope} options={[{ value: 'upcoming', label: 'Próximos' }, { value: 'past', label: 'Realizados' }]} />
      <Load q={q} empty={<EmptyState title={scope === 'upcoming' ? 'Novo encontro em breve' : 'Nenhum encontro realizado ainda'} description="Acompanhe por aqui." />}>{(rows) => (
        <div className="grid gap-4 md:grid-cols-2">
          {rows.map((e) => (
            <Card key={e.id}>
              <Badge tone="gold">{EVENT_TYPE_LABELS[e.event_type as EventType]}</Badge>
              <h2 className="mt-2 text-xl">{e.title}</h2>
              <p className="text-sm text-muted">{formatLongDate(e.starts_at!)} · {formatTime(e.starts_at!)}</p>
              <p className="mt-1 flex items-center gap-1 text-sm"><MapPin className="h-4 w-4" aria-hidden /> {e.location}</p>
              {e.planned_distance_km != null && <p className="text-sm text-muted">Distância prevista: {formatKm(e.planned_distance_km)}</p>}
              {e.description && <p className="mt-2 whitespace-pre-line text-sm">{e.description}</p>}
            </Card>
          ))}
        </div>
      )}</Load>
    </Shell>
  )
}

export function PublicGalleryPage() {
  const q = useQuery({ queryKey: ['public-gallery'], queryFn: getPublicGallery })
  return (
    <Shell eyebrow="Momentos" title="Galeria" description="Só aparecem fotos com autorização das pessoas retratadas.">
      <Load q={q} empty={<EmptyState title="Nenhuma foto publicada ainda" description="As fotos dos encontros aparecem aqui após aprovação da organização." />}>{(rows) => (
        <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">
          {rows.map((p) => <figure key={p.id}><img src={publicMediaUrl(p.public_path!)} alt={p.title ?? p.album_title ?? 'Foto da comunidade'} loading="lazy" className="aspect-square w-full rounded-xl object-cover" /></figure>)}
        </div>
      )}</Load>
    </Shell>
  )
}

const ACH_UNIT: Record<string, string> = { total_km: 'km acumulados', activity_count: 'atividades', attendance_count: 'presenças', challenge_completed: 'desafios concluídos' }

export function PublicAchievementsPage() {
  const q = useQuery({ queryKey: ['public-achievements'], queryFn: getPublicAchievements })
  return (
    <Shell eyebrow="Superação" title="Conquistas" description="Marcos que os integrantes podem alcançar.">
      <Load q={q} empty={<EmptyState title="Nenhuma conquista cadastrada" />}>{(rows) => (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {rows.map((a) => (
            <Card key={a.id}>
              <h2 className="text-lg">{a.title}</h2>
              <p className="text-sm text-muted">{formatNumber(a.threshold ?? 0)} {ACH_UNIT[a.achievement_type ?? ''] ?? ''}</p>
              {a.description && <p className="mt-1 text-sm">{a.description}</p>}
              <p className="mt-2 text-xs text-gold">{formatNumber(Number(a.holders ?? 0))} integrante(s) já conquistaram</p>
            </Card>
          ))}
        </div>
      )}</Load>
    </Shell>
  )
}

export function PublicMembersPage() {
  const settings = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings })
  const q = useQuery({ queryKey: ['public-members'], queryFn: getPublicMembers, enabled: settings.data?.public_members_enabled === true })
  return (
    <Shell eyebrow="Pessoas" title="Integrantes" description="Mostramos apenas quem escolheu ter perfil público.">
      {settings.data && !settings.data.public_members_enabled
        ? <EmptyState title="Lista de integrantes não divulgada" description="A organização mantém esta lista privada." />
        : <Load q={q} empty={<EmptyState title="Nenhum perfil público ainda" />}>{(rows) => (
            <ul className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
              {rows.map((m, i) => (
                <li key={i} className="flex items-center gap-3 rounded-card border border-border bg-surface p-4">
                  <Avatar name={m.full_name} /><div><p className="font-medium">{m.full_name}</p>{m.joined_year && <p className="text-xs text-muted">Desde {m.joined_year}</p>}</div>
                </li>
              ))}
            </ul>
          )}</Load>}
    </Shell>
  )
}
