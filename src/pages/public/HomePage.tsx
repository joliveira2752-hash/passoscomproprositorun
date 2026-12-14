import { ArrowDown, HeartHandshake, HeartPulse, Mountain, Users } from 'lucide-react'
import { useQuery } from '@tanstack/react-query'
import { BrandLogo } from '@/components/Brand'
import { ButtonLink, buttonClasses } from '@/components/ui'
import { COMMUNITY } from '@/lib/constants'
import { isSupabaseConfigured } from '@/lib/supabase'
import { formatLongDate, formatTime } from '@/lib/format'
import { getPublicOverview } from '@/services/public'

function NextEvent() {
  const q = useQuery({ queryKey: ['public-overview'], queryFn: getPublicOverview, enabled: isSupabaseConfigured })
  const e = q.data?.next_event
  return (
    <section className="border-t border-border py-12">
      <div className="container-page">
        <p className="eyebrow">Próximo encontro</p>
        {e ? (
          <div className="mt-3"><h2 className="text-3xl">{e.title}</h2><p className="text-muted">{formatLongDate(e.starts_at)} · {formatTime(e.starts_at)} · {e.location}</p></div>
        ) : <h2 className="mt-3 text-3xl">Novo encontro em breve</h2>}
        <ButtonLink to="/agenda" variant="outline" className="mt-4">Ver agenda</ButtonLink>
      </div>
    </section>
  )
}

const VALUES = [
  { icon: HeartHandshake, title: 'Amizade', text: 'Laços que começam no treino e seguem para a vida.' },
  { icon: HeartPulse, title: 'Saúde', text: 'Movimento como hábito, no ritmo de cada um.' },
  { icon: Users, title: 'União', text: 'Ninguém fica para trás: a gente chega junto.' },
  { icon: Mountain, title: 'Superação', text: 'Cada quilômetro conta uma história de coragem.' },
]

/**
 * Página inicial. Nesta fase: identidade, apresentação e convite.
 * As seções com dados (próximo encontro, indicadores, fotos, desafios e
 * conquistas) entram com os dados reais do banco — sem dados, ficam ocultas.
 */
export function HomePage() {
  return (
    <>
      {/* Seção principal */}
      <section className="brand-backdrop relative overflow-hidden border-b border-border">
        <div className="container-page grid min-h-[calc(100dvh-4rem)] items-center gap-8 py-10 lg:grid-cols-[1.1fr_0.9fr] lg:py-16">
          <div className="order-2 text-center lg:order-1 lg:text-left">
            <p className="eyebrow">Comunidade de corrida · {COMMUNITY.city}</p>
            <h1 className="mt-4 text-[clamp(2.75rem,11vw,5.5rem)] font-bold leading-[0.92] text-text">
              Cada passo tem um <span className="text-gold">propósito.</span>
            </h1>
            <p className="mx-auto mt-5 max-w-xl text-lg text-muted lg:mx-0">{COMMUNITY.heroText}</p>
            <div className="mt-8 flex flex-col gap-3 sm:flex-row sm:justify-center lg:justify-start">
              <ButtonLink to="/participar" size="lg">Quero fazer parte</ButtonLink>
              <a href="#comunidade" className={buttonClasses('outline', 'lg')}>
                Conheça nossa comunidade
                <ArrowDown className="h-4 w-4" aria-hidden />
              </a>
            </div>
            <p className="mt-8 font-display text-sm font-medium uppercase tracking-[0.2em] text-muted">
              “{COMMUNITY.tagline}”
            </p>
          </div>
          <div className="order-1 flex justify-center lg:order-2 lg:justify-end">
            <BrandLogo className="h-auto w-[min(68vw,300px)] lg:w-[min(100%,460px)]" />
          </div>
        </div>
      </section>

      {/* Apresentação da comunidade */}
      <section id="comunidade" className="scroll-mt-20 py-16 sm:py-24">
        <div className="container-page">
          <div className="max-w-3xl">
            <p className="eyebrow">Nossa comunidade</p>
            <h2 className="mt-3 text-4xl leading-none sm:text-5xl">Mais que quilômetros</h2>
            <p className="mt-5 text-lg text-muted">
              Somos uma comunidade de pessoas que compartilham o gosto pela corrida, a amizade, a saúde,
              a união e a superação. Aqui ninguém corre sozinho: cada passo tem um propósito.
            </p>
          </div>
          <ul className="mt-10 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            {VALUES.map(({ icon: Icon, title, text }) => (
              <li key={title} className="rounded-card border border-border bg-surface p-5">
                <Icon className="h-6 w-6 text-gold" aria-hidden />
                <h3 className="mt-4 text-xl">{title}</h3>
                <p className="mt-1 text-sm text-muted">{text}</p>
              </li>
            ))}
          </ul>
        </div>
      </section>

      <NextEvent />

      {/* Convite */}
      <section className="border-t border-border">
        <div className="container-page flex flex-col items-center py-16 text-center sm:py-24">
          <p className="eyebrow">Venha com a gente</p>
          <h2 className="mt-3 max-w-2xl text-4xl leading-none sm:text-5xl">Não importa o ritmo. Importa caminhar juntos.</h2>
          <p className="mt-4 max-w-xl text-muted">{COMMUNITY.signature}</p>
          <ButtonLink to="/participar" size="lg" className="mt-8">Quero fazer parte</ButtonLink>
        </div>
      </section>
    </>
  )
}
