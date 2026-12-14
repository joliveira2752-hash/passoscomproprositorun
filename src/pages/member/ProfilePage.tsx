import { useRef, useState } from 'react'
import { Controller, useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useQueryClient } from '@tanstack/react-query'
import { Camera } from 'lucide-react'
import { Button, Card, Checkbox, Input, PageHeader, Textarea, useToast } from '@/components/ui'
import { PrivacyCard } from '@/components/PrivacyCard'
import { MemberAvatar } from '@/components/MemberAvatar'
import { RoleBadge } from '@/components/StatusBadges'
import { useAuth } from '@/hooks/useAuth'
import { profileSchema, type ProfileValues } from '@/lib/schemas'
import { updateMyProfile, uploadAvatar } from '@/services/profiles'
import { compressImage } from '@/lib/image'
import { maskPhoneBR } from '@/lib/format'
import { translateError } from '@/lib/errors'
import { LIMITS } from '@/lib/constants'

export function ProfilePage() {
  const { profile, refresh } = useAuth()
  const toast = useToast()
  const qc = useQueryClient()
  const fileRef = useRef<HTMLInputElement>(null)
  const [uploading, setUploading] = useState(false)
  const { register, control, handleSubmit, watch, formState: { errors, isSubmitting, isDirty } } = useForm<ProfileValues>({
    resolver: zodResolver(profileSchema),
    values: profile ? {
      fullName: profile.full_name, phone: maskPhoneBR(profile.phone ?? ''), city: profile.city ?? '', bio: profile.bio ?? '',
      showPublicProfile: profile.show_public_profile, showInRanking: profile.show_in_ranking, photoConsent: profile.photo_consent,
    } : undefined,
  })
  if (!profile) return null
  const bioLength = watch('bio')?.length ?? 0

  async function onSubmit(v: ProfileValues) {
    try {
      await updateMyProfile(profile!.id, {
        full_name: v.fullName, phone: v.phone || null, city: v.city, bio: v.bio || null,
        show_public_profile: v.showPublicProfile, show_in_ranking: v.showInRanking, photo_consent: v.photoConsent,
      })
      await refresh()
      toast.success('Perfil atualizado.')
    } catch (e) { toast.error(translateError(e)) }
  }

  async function onPickFile(file: File | undefined) {
    if (!file) return
    setUploading(true)
    try {
      const blob = await compressImage(file, 512)
      await uploadAvatar(profile!.id, blob)
      await refresh()
      void qc.invalidateQueries({ queryKey: ['avatar'] })
      toast.success('Foto atualizada.')
    } catch (e) { toast.error(translateError(e)) } finally { setUploading(false); if (fileRef.current) fileRef.current.value = '' }
  }

  return (
    <div className="max-w-2xl">
      <PageHeader title="Meu perfil" description="Seus dados e suas preferências de privacidade." />
      <Card className="mb-4 flex items-center gap-4">
        <MemberAvatar name={profile.full_name} path={profile.avatar_path} size="xl" />
        <div>
          <p className="text-lg font-medium">{profile.full_name}</p>
          <div className="mt-1"><RoleBadge role={profile.role} /></div>
          <input ref={fileRef} type="file" accept={LIMITS.imageMimeTypes.join(',')} className="sr-only" id="avatar-file" onChange={(e) => void onPickFile(e.target.files?.[0])} />
          <Button variant="secondary" size="sm" className="mt-3" loading={uploading} icon={<Camera className="h-4 w-4" aria-hidden />} onClick={() => fileRef.current?.click()}>Trocar foto</Button>
        </div>
      </Card>

      <form onSubmit={handleSubmit(onSubmit)} noValidate className="space-y-4">
        <Card className="space-y-4">
          <Input label="Nome completo" required error={errors.fullName?.message} {...register('fullName')} />
          <Controller control={control} name="phone" render={({ field }) => (
            <Input label="Telefone" type="tel" inputMode="tel" placeholder="(66) 99999-0000" error={errors.phone?.message}
              value={field.value} onChange={(e) => field.onChange(maskPhoneBR(e.target.value))} onBlur={field.onBlur} ref={field.ref} />
          )} />
          <Input label="Cidade" required error={errors.city?.message} {...register('city')} />
          <Textarea label="Apresentação" rows={3} maxLength={LIMITS.bio} hint={`${bioLength}/${LIMITS.bio}`} error={errors.bio?.message} {...register('bio')} />
        </Card>
        <Card>
          <h2 className="mb-1 text-lg">Privacidade</h2>
          <Checkbox label="Mostrar meu perfil publicamente (nome, cidade, foto, apresentação e medalhas)" {...register('showPublicProfile')} />
          <Checkbox label="Aparecer nos rankings para os outros integrantes" {...register('showInRanking')} />
          <Checkbox label="Autorizo aparecer em fotos publicadas no site" {...register('photoConsent')} />
        </Card>
        <Button type="submit" size="lg" loading={isSubmitting} disabled={!isDirty}>Salvar alterações</Button>
      </form>
      <PrivacyCard />
    </div>
  )
}
