import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Link, useNavigate } from 'react-router-dom'
import { MailCheck } from 'lucide-react'
import { AuthShell } from './AuthShell'
import { Button, Input, NotConfiguredState, Spinner, useToast } from '@/components/ui'
import { forgotPasswordSchema, newPasswordSchema, type ForgotPasswordValues, type NewPasswordValues } from '@/lib/schemas'
import { requestPasswordReset, updatePassword } from '@/services/auth'
import { translateError } from '@/lib/errors'
import { isSupabaseConfigured } from '@/lib/supabase'
import { useAuth } from '@/hooks/useAuth'

export function ForgotPasswordPage() {
  const [sent, setSent] = useState(false)
  const [formError, setFormError] = useState<string | null>(null)
  const { register, handleSubmit, formState: { errors, isSubmitting } } = useForm<ForgotPasswordValues>({ resolver: zodResolver(forgotPasswordSchema) })

  async function onSubmit(v: ForgotPasswordValues) {
    setFormError(null)
    try { await requestPasswordReset(v.email); setSent(true) } catch (e) { setFormError(translateError(e)) }
  }

  if (sent) {
    return (
      <AuthShell title="Verifique seu e-mail" footer={<Link to="/entrar" className="text-gold">Voltar ao login</Link>}>
        <div className="flex flex-col items-center text-center">
          <MailCheck className="h-10 w-10 text-gold" aria-hidden />
          <p className="mt-4 text-text">Se houver uma conta com este e-mail, enviamos o link para criar uma nova senha.</p>
        </div>
      </AuthShell>
    )
  }
  return (
    <AuthShell title="Recuperar senha" subtitle="Informe seu e-mail para receber o link." footer={<Link to="/entrar" className="text-gold">Voltar ao login</Link>}>
      {!isSupabaseConfigured && <div className="mb-4"><NotConfiguredState compact /></div>}
      <form onSubmit={handleSubmit(onSubmit)} noValidate className="space-y-4">
        <Input label="E-mail" type="email" autoComplete="email" inputMode="email" required error={errors.email?.message} {...register('email')} />
        {formError && <p role="alert" className="rounded-lg border border-danger/30 bg-danger-soft p-3 text-sm">{formError}</p>}
        <Button type="submit" size="lg" className="w-full" loading={isSubmitting} disabled={!isSupabaseConfigured}>Enviar link</Button>
      </form>
    </AuthShell>
  )
}

/** Destino do link do e-mail: o Supabase abre uma sessão de recuperação. */
export function ResetPasswordPage() {
  const { loading, session, recovering, signOut } = useAuth()
  const navigate = useNavigate()
  const toast = useToast()
  const [formError, setFormError] = useState<string | null>(null)
  const { register, handleSubmit, formState: { errors, isSubmitting } } = useForm<NewPasswordValues>({ resolver: zodResolver(newPasswordSchema) })

  async function onSubmit(v: NewPasswordValues) {
    setFormError(null)
    try {
      await updatePassword(v.password)
      await signOut()
      toast.success('Senha alterada. Entre com a nova senha.')
      navigate('/entrar', { replace: true })
    } catch (e) { setFormError(translateError(e)) }
  }

  if (loading) return <AuthShell title="Nova senha"><div className="grid place-items-center py-6"><Spinner /></div></AuthShell>
  if (!session || !recovering) {
    return (
      <AuthShell title="Link inválido" footer={<Link to="/recuperar-senha" className="text-gold">Pedir um novo link</Link>}>
        <p className="text-center text-sm text-muted">Este link expirou ou já foi usado. Peça um novo link de recuperação.</p>
      </AuthShell>
    )
  }
  return (
    <AuthShell title="Nova senha" subtitle="Escolha uma senha com pelo menos 8 caracteres.">
      <form onSubmit={handleSubmit(onSubmit)} noValidate className="space-y-4">
        <Input label="Nova senha" type="password" autoComplete="new-password" required error={errors.password?.message} {...register('password')} />
        <Input label="Confirmar nova senha" type="password" autoComplete="new-password" required error={errors.confirmPassword?.message} {...register('confirmPassword')} />
        {formError && <p role="alert" className="rounded-lg border border-danger/30 bg-danger-soft p-3 text-sm">{formError}</p>}
        <Button type="submit" size="lg" className="w-full" loading={isSubmitting}>Salvar nova senha</Button>
      </form>
    </AuthShell>
  )
}
