import { useQuery } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { BrandLogo } from '@/components/Brand'
import { ButtonLink } from '@/components/ui'
import { COMMUNITY } from '@/lib/constants'
import { isSupabaseConfigured } from '@/lib/supabase'
import { formatKm, formatLongDate, formatNumber, formatTime } from '@/lib/format'
import { getPublicSettings } from '@/services/profiles'
import { getPublicGallery, getPublicOverview, publicMediaUrl } from '@/services/public'

const STEPS = [
  ['Peça para entrar', 'Faça o cadastro com seu nome e WhatsApp. A organização conhece cada pessoa que entra.'],
  ['Espere a confirmação', 'Alguém da equipe analisa o pedido e avisa você pelo próprio site.'],
  ['Corra com a gente', 'Confirme presença nos encontros, registre seus treinos e acompanhe sua evolução.'],
]

function Numbers() {
  const q = useQuery({ queryKey: ['public-overview'], queryFn: getPublicOverview, enabled: isSupabaseConfigured })
  const o = q.data
  const items = o ? [
    [formatNumber(o.members), 'pessoas na comunidade'],
    [formatKm(o.km_total), 'percorridos juntos'],
    [formatNumber(o.events_held), 'encontros realizados'],
  ].filter(([v]) => v !== '0' && !/^0(,0+)? km$/.test(String(v))) : []
  if (!items.length) return null
  return (
    <dl className="mt-10 flex flex-wrap gap-x-10 gap-y-4 border-t border-border pt-6">
      {items.map(([v, l]) => (
        <div key={l}><dd className="font-display text-4xl font-bold text-gold">{v}</dd><dt className="text-sm text-muted">{l}</dt></div>
      ))}
    </dl>
  )
}

function NextEvent() {
  const q = useQuery({ queryKey: ['public-overview'], queryFn: getPublicOverview, enabled: isSupabaseConfigured })
  const e = q.data?.next_event
  return (
    <section className="border-y border-border bg-surface">
      <div className="container-page flex flex-col gap-4 py-10 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <p className="text-sm text-muted">Próximo encontro</p>
          {e ? (
            <>
              <h2 className="mt-1 text-3xl font-semibold">{e.title}</h2>
              <p className="mt-1 text-muted">{formatLongDate(e.starts_at)}, às {formatTime(e.starts_at)} · {e.location}</p>
            </>
          ) : <h2 className="mt-1 text-3xl font-semibold">Novo encontro em breve.</h2>}
        </div>
        <ButtonLink to="/agenda" variant="outline">Ver agenda</ButtonLink>
      </div>
    </section>
  )
}

function Photos() {
  const q = useQuery({ queryKey: ['public-gallery'], queryFn: getPublicGallery, enabled: isSupabaseConfigured })
  const rows = (q.data ?? []).slice(0, 6)
  if (!rows.length) return null
  return (
    <section className="py-14">
      <div className="container-page">
        <div className="mb-5 flex items-end justify-between"><h2 className="text-3xl font-semibold">Nos encontros</h2><Link to="/galeria" className="text-gold underline-offset-4 hover:underline">Ver todas</Link></div>
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
          {rows.map((p, i) => (
            <img key={p.id} src={publicMediaUrl(p.public_path!)} alt={p.title ?? 'Foto de um encontro'} loading="lazy"
              className={`w-full rounded-lg object-cover ${i === 0 ? 'col-span-2 row-span-2 aspect-[4/3] sm:col-span-1 sm:row-span-1 sm:aspect-square' : 'aspect-square'}`} />
          ))}
        </div>
      </div>
    </section>
  )
}

export function HomePage() {
  const settings = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings, enabled: isSupabaseConfigured })
  const hero = settings.data?.hero_image_path
  return (
    <>
      <section className="relative overflow-hidden bg-bg">
        {hero && <img src={publicMediaUrl(hero)} alt="" className="absolute inset-0 h-full w-full object-cover opacity-30" />}
        <div className="container-page relative grid items-center gap-10 py-14 sm:py-20 lg:grid-cols-[1.3fr_0.7fr]">
          <div>
            <p className="text-sm text-muted">{COMMUNITY.city} · grupo de corrida e caminhada</p>
            <h1 className="mt-3 text-[clamp(2.75rem,10vw,5.25rem)] font-bold leading-[0.95]">
              Aqui ninguém corre sozinho.
            </h1>
            <p className="mt-5 max-w-xl text-lg text-muted">
              Treinamos juntos em {COMMUNITY.city}, cada um no seu ritmo. Tem gente que corre 10 km e gente que caminha 2. Todo mundo chega, e todo mundo é esperado.
            </p>
            <div className="mt-7 flex flex-wrap gap-3">
              <ButtonLink to="/participar" size="lg">Quero participar</ButtonLink>
              <ButtonLink to="/entrar" variant="ghost" size="lg">Já sou da comunidade</ButtonLink>
            </div>
            <Numbers />
          </div>
          <div className="hidden justify-center lg:flex"><BrandLogo className="h-auto w-[min(100%,320px)]" /></div>
        </div>
      </section>

      <NextEvent />

      <section className="py-14">
        <div className="container-page grid gap-10 lg:grid-cols-[0.8fr_1.2fr]">
          <h2 className="text-3xl font-semibold">Como entrar</h2>
          <ol className="space-y-6">
            {STEPS.map(([t, d], i) => (
              <li key={t} className="flex gap-4">
                <span className="font-display text-3xl font-bold text-gold">{i + 1}</span>
                <div><h3 className="text-lg font-semibold">{t}</h3><p className="text-muted">{d}</p></div>
              </li>
            ))}
          </ol>
        </div>
      </section>

      <Photos />

      <section className="border-t border-border py-14">
        <div className="container-page">
          <p className="max-w-2xl text-2xl leading-snug">{COMMUNITY.tagline}</p>
          <p className="mt-2 text-muted">{COMMUNITY.signature}</p>
        </div>
      </section>
    </>
  )
}
