import { ShieldAlert, SignpostBig } from 'lucide-react'
import { ButtonLink, EmptyState } from '@/components/ui'

export function NotFoundPage() {
  return (
    <div className="container-page grid min-h-[70dvh] place-items-center py-16">
      <EmptyState
        icon={<SignpostBig className="h-6 w-6" aria-hidden />}
        title="Página não encontrada"
        description="O endereço pode ter mudado ou não existe."
        action={<ButtonLink to="/">Voltar ao início</ButtonLink>}
      />
    </div>
  )
}

/** 403: sem permissão para a página (não basta esconder o link). */
export function ForbiddenPage() {
  return (
    <div className="grid min-h-[60dvh] place-items-center py-16">
      <EmptyState
        icon={<ShieldAlert className="h-6 w-6" aria-hidden />}
        title="Acesso não permitido"
        description="Você não tem permissão para acessar esta página. Se acha que isso é um engano, fale com a organização."
        action={<ButtonLink to="/app" variant="secondary">Ir para a área do integrante</ButtonLink>}
      />
    </div>
  )
}
