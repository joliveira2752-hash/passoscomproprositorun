import { useEffect, useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Button, Card, CardHeader, ErrorState, Input, PageHeader, Skeleton, Switch, Textarea, useToast } from '@/components/ui'
import { translateError } from '@/lib/errors'
import { getPublicSettings } from '@/services/profiles'
import { updateSettings } from '@/services/public'

export function SettingsPage() {
  const qc = useQueryClient()
  const toast = useToast()
  const q = useQuery({ queryKey: ['public-settings'], queryFn: getPublicSettings })
  const [f, setF] = useState<Record<string, string>>({})
  const [sw, setSw] = useState({ allow_reapply: true, public_ranking_enabled: false, public_members_enabled: false })
  useEffect(() => {
    const s = q.data
    if (!s) return
    setF({ community_name: s.community_name, tagline: s.tagline, city: s.city, about_text: s.about_text ?? '', whatsapp: s.whatsapp ?? '',
      participation_rules: s.participation_rules ?? '', terms_version: s.terms_version, terms_text: s.terms_text ?? '', privacy_policy: s.privacy_policy ?? '' })
    setSw({ allow_reapply: s.allow_reapply, public_ranking_enabled: s.public_ranking_enabled, public_members_enabled: s.public_members_enabled })
  }, [q.data])
  const save = useMutation({
    mutationFn: () => updateSettings({ ...f, ...sw }),
    onSuccess: () => { toast.success('Configurações salvas.'); qc.invalidateQueries({ queryKey: ['public-settings'] }) },
    onError: (e) => toast.error(translateError(e)),
  })
  if (q.isLoading) return <Skeleton className="h-64" />
  if (q.error) return <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />
  const bind = (k: string) => ({ value: f[k] ?? '', onChange: (e: { target: { value: string } }) => setF((p) => ({ ...p, [k]: e.target.value })) })
  return (
    <form className="space-y-6" onSubmit={(e) => { e.preventDefault(); save.mutate() }}>
      <PageHeader eyebrow="Painel administrativo" title="Configurações" actions={<Button type="submit" loading={save.isPending}>Salvar</Button>} />
      <Card>
        <CardHeader title="Comunidade" />
        <div className="space-y-3">
          <Input label="Nome" required maxLength={80} {...bind('community_name')} />
          <Input label="Frase de efeito" maxLength={160} {...bind('tagline')} />
          <Input label="Cidade" maxLength={80} {...bind('city')} />
          <Input label="WhatsApp de contato" maxLength={30} {...bind('whatsapp')} />
          <Textarea label="Sobre a comunidade" maxLength={4000} {...bind('about_text')} />
          <Textarea label="Regras de participação" maxLength={10000} {...bind('participation_rules')} />
        </div>
      </Card>
      <Card>
        <CardHeader title="Privacidade e termos" subtitle="Aparecem no cadastro. Ao mudar o texto, altere a versão para exigir novo aceite." />
        <div className="space-y-3">
          <Input label="Versão dos termos" maxLength={20} {...bind('terms_version')} />
          <Textarea label="Termos de uso" maxLength={50000} {...bind('terms_text')} />
          <Textarea label="Política de privacidade" maxLength={50000} {...bind('privacy_policy')} />
        </div>
      </Card>
      <Card>
        <CardHeader title="Site público" subtitle="Nada pessoal é exibido; só quem optou por perfil público." />
        <Switch label="Mostrar ranking no site público" checked={sw.public_ranking_enabled} onChange={(v) => setSw((p) => ({ ...p, public_ranking_enabled: v }))} />
        <Switch label="Mostrar integrantes no site público" checked={sw.public_members_enabled} onChange={(v) => setSw((p) => ({ ...p, public_members_enabled: v }))} />
        <Switch label="Permitir nova solicitação após recusa" checked={sw.allow_reapply} onChange={(v) => setSw((p) => ({ ...p, allow_reapply: v }))} />
      </Card>
    </form>
  )
}
