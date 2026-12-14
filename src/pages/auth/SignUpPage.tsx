import { useState } from 'react'
import { Controller, useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Link } from 'react-router-dom'
import { MailCheck, Hourglass } from 'lucide-react'
import { AuthShell } from './AuthShell'
import { Button, Checkbox, Input, NotConfiguredState, Textarea } from '@/components/ui'
import { RedirectIfSignedIn } from '@/components/guards'
import { signUpSchema, type SignUpValues } from '@/lib/schemas'
import { signUp } from '@/services/auth'
import { translateError } from '@/lib/errors'
import { maskPhoneBR } from '@/lib/format'
import { isSupabaseConfigured } from '@/lib/supabase'
import { LIMITS } from '@/lib/constants'

export function SignUpPage() {
  const [formError, setFormError] = useState<string | null>(null)
  const [done, setDone] = useState<{ needsEmailConfirmation: boolean } | null>(null)
  const { register, control, handleSubmit, watch, formState: { errors, isSubmitting } } = useForm<SignUpValues>({
    resolver: zodResolver(signUpSchema),
    defaultValues: { fullName: '', email: '', password: '', confirmPassword: '', phone: '', city: 'Sorriso', bio: '', message: '', acceptTerms: false },
  })
  const bioLength = watch('bio')?.length ?? 0

  async function onSubmit(values: SignUpValues) {
    setFormError(null)
    try {
      setDone(await signUp(values))
    } catch (e) {
      setFormError(translateError(e))
    }
  }

  if (done?.needsEmailConfirmation) {
    return (
      <AuthShell title="Confirme seu e-mail" footer={<Link to="/entrar" className="text-gold">Ir para o login</Link>}>
        <div className="flex flex-col items-center text-center">
          <MailCheck className="h-10 w-10 text-gold" aria-hidden />
          <p className="mt-4 text-text">Enviamos um link de confirmação para o seu e-mail.</p>
          <p className="mt-2 text-sm text-muted">
            Depois de confirmar, entre com sua senha. Sua solicitação foi recebida e está aguardando aprovação.
          </p>
        </div>
      </AuthShell>
    )
  }
  if (done) {
    return (
      <AuthShell title="Solicitação recebida">
        <div className="flex flex-col items-center text-center">
          <Hourglass className="h-10 w-10 text-gold" aria-hidden />
          <p className="mt-4 text-text">Sua solicitação foi recebida e está aguardando aprovação.</p>
          <p className="mt-2 text-sm text-muted">Você será avisado quando a organização analisar seu pedido.</p>
          <Link to="/status" className="mt-5 font-medium text-gold">Acompanhar minha solicitação</Link>
        </div>
      </AuthShell>
    )
  }

  return (
    <RedirectIfSignedIn>
      <AuthShell
        title="Quero participar"
        subtitle="Preencha seus dados. A organização analisa cada solicitação."
        footer={<>Já tem conta? <Link to="/entrar" className="font-medium text-gold hover:text-gold-light">Entrar</Link></>}
      >
        {!isSupabaseConfigured && <div className="mb-4"><NotConfiguredState compact /></div>}
        <form onSubmit={handleSubmit(onSubmit)} noValidate className="space-y-4">
          <Input label="Nome completo" autoComplete="name" required error={errors.fullName?.message} {...register('fullName')} />
          <Input label="E-mail" type="email" autoComplete="email" inputMode="email" required error={errors.email?.message} {...register('email')} />
          <Input label="Senha" type="password" autoComplete="new-password" required hint={`Mínimo de ${LIMITS.passwordMin} caracteres.`} error={errors.password?.message} {...register('password')} />
          <Input label="Confirmar senha" type="password" autoComplete="new-password" required error={errors.confirmPassword?.message} {...register('confirmPassword')} />
          <Controller
            control={control}
            name="phone"
            render={({ field }) => (
              <Input label="Telefone (opcional)" type="tel" inputMode="tel" autoComplete="tel" placeholder="(66) 99999-0000"
                error={errors.phone?.message} value={field.value} onBlur={field.onBlur} ref={field.ref}
                onChange={(e) => field.onChange(maskPhoneBR(e.target.value))} />
            )}
          />
          <Input label="Cidade" autoComplete="address-level2" required error={errors.city?.message} {...register('city')} />
          <Textarea label="Apresentação curta (opcional)" rows={3} maxLength={LIMITS.bio} hint={`${bioLength}/${LIMITS.bio}`} error={errors.bio?.message} {...register('bio')} />
          <Textarea label="Mensagem para a organização (opcional)" rows={3} maxLength={1000} error={errors.message?.message} {...register('message')} />
          <Checkbox
            label={<>Li e aceito os <Link to="/termos" target="_blank" className="text-gold underline">termos de uso</Link> e a{' '}
              <Link to="/privacidade" target="_blank" className="text-gold underline">política de privacidade</Link>.</>}
            error={errors.acceptTerms?.message}
            {...register('acceptTerms')}
          />
          {formError && <p role="alert" className="rounded-lg border border-danger/30 bg-danger-soft p-3 text-sm">{formError}</p>}
          <Button type="submit" size="lg" className="w-full" loading={isSubmitting} disabled={!isSupabaseConfigured}>Enviar solicitação</Button>
          <p className="text-center text-xs text-muted">Você poderá adicionar sua foto de perfil depois, em “Meu perfil”.</p>
        </form>
      </AuthShell>
    </RedirectIfSignedIn>
  )
}
