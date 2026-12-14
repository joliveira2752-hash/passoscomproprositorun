import { useQuery } from '@tanstack/react-query'
import { EmptyState, ErrorState, NotConfiguredState, PageHeader, PageSkeleton } from '@/components/ui'
import { getPublicSettings } from '@/services/profiles'
import { isSupabaseConfigured } from '@/lib/supabase'
import { translateError } from '@/lib/errors'

function LegalPage({ title, field }: { title: string; field: 'terms_text' | 'privacy_policy' }) {
  const { data, error, isLoading, refetch } = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings, enabled: isSupabaseConfigured, staleTime: 5 * 60_000 })
  const text = data?.[field]
  return (
    <div className="container-page max-w-3xl py-10 sm:py-16">
      <PageHeader title={title} description={data ? `Versão ${data.terms_version}` : undefined} />
      {!isSupabaseConfigured ? <NotConfiguredState /> :
        isLoading ? <PageSkeleton /> :
        error ? <ErrorState message={translateError(error)} onRetry={() => void refetch()} /> :
        text ? <div className="whitespace-pre-line leading-relaxed text-muted">{text}</div> :
        <EmptyState title="Texto ainda não publicado" description="A organização ainda não publicou este documento." />}
    </div>
  )
}

export const TermsPage = () => <LegalPage title="Termos de uso" field="terms_text" />
export const PrivacyPage = () => <LegalPage title="Política de privacidade" field="privacy_policy" />
