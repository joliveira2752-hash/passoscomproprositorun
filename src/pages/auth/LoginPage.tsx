import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Link } from 'react-router-dom'
import { AuthShell } from './AuthShell'
import { Button, Input, NotConfiguredState, useToast } from '@/components/ui'
import { RedirectIfSignedIn } from '@/components/guards'
import { signInSchema, type SignInValues } from '@/lib/schemas'
import { signIn, resendConfirmation } from '@/services/auth'
import { translateError } from '@/lib/errors'
import { isSupabaseConfigured } from '@/lib/supabase'

export function LoginPage() {
  const toast = useToast()
  const [formError, setFormError] = useState<string | null>(null)
  const [unconfirmed, setUnconfirmed] = useState(false)
  const { register, handleSubmit, getValues, formState: { errors, isSubmitting } } = useForm<SignInValues>({
    resolver: zodResolver(signInSchema),
  })

  async function onSubmit(values: SignInValues) {
    setFormError(null)
    setUnconfirmed(false)
    try {
      await signIn(values.email, values.password)
      // O redirecionamento acontece em <RedirectIfSignedIn> quando o perfil carrega.
    } catch (e) {
      setUnconfirmed(/not confirmed/i.test((e as Error).message))
      setFormError(translateError(e))
    }
  }

  async function resend() {
    try {
      await resendConfirmation(getValues('email'))
      toast.success('Enviamos um novo e-mail de confirmação.')
    } catch (e) {
      toast.error(translateError(e))
    }
  }

  return (
    <RedirectIfSignedIn>
      <AuthShell
        title="Entrar"
        subtitle="Acesse a área exclusiva dos integrantes."
        footer={<>Ainda não faz parte? <Link to="/participar" className="font-medium text-gold hover:text-gold-light">Quero participar</Link></>}
      >
        {!isSupabaseConfigured && <div className="mb-4"><NotConfiguredState compact /></div>}
        <form onSubmit={handleSubmit(onSubmit)} noValidate className="space-y-4">
          <Input label="E-mail" type="email" autoComplete="email" inputMode="email" required error={errors.email?.message} {...register('email')} />
          <Input label="Senha" type="password" autoComplete="current-password" required error={errors.password?.message} {...register('password')} />
          {formError && (
            <div role="alert" className="rounded-lg border border-danger/30 bg-danger-soft p-3 text-sm text-text">
              {formError}
              {unconfirmed && (
                <button type="button" onClick={resend} className="mt-2 block font-medium text-gold underline">Reenviar e-mail de confirmação</button>
              )}
            </div>
          )}
          <Button type="submit" size="lg" className="w-full" loading={isSubmitting} disabled={!isSupabaseConfigured}>Entrar</Button>
          <p className="text-center text-sm"><Link to="/recuperar-senha" className="text-muted hover:text-text">Esqueci minha senha</Link></p>
        </form>
      </AuthShell>
    </RedirectIfSignedIn>
  )
}
