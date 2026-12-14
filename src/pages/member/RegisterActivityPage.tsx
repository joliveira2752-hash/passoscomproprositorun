import { useEffect, useMemo, useRef, useState } from 'react'
import { useForm, type Resolver } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useNavigate } from 'react-router-dom'
import { Camera, Search, X } from 'lucide-react'
import { Button, Card, Checkbox, ConfirmDialog, PageHeader, useToast } from '@/components/ui'
import { ActivityFields } from '@/components/ActivityFields'
import { MemberAvatar } from '@/components/MemberAvatar'
import { useAuth } from '@/hooks/useAuth'
import { useDebounced } from '@/hooks/useDebounced'
import { usePermissions } from '@/hooks/usePermissions'
import { createActivitySchema, type ActivityFormInput, type ActivityFormValues } from '@/lib/schemas'
import { appTodayISO, formatDateOnly, formatDuration, formatKm, parseDecimal, toDurationSeconds } from '@/lib/format'
import { compressImage } from '@/lib/image'
import { translateError } from '@/lib/errors'
import { LIMITS } from '@/lib/constants'
import {
  createActivity, getBackdateLimit, listEventOptions, searchMembersForActivity, uploadActivityPhoto,
  type CreateActivityResult,
} from '@/services/activities'

type Similar = Extract<CreateActivityResult, { duplicate: true }>['similar']

export function RegisterActivityPage() {
  const { profile } = useAuth()
  const { can } = usePermissions()
  const toast = useToast()
  const qc = useQueryClient()
  const navigate = useNavigate()
  const fileRef = useRef<HTMLInputElement>(null)

  const { data: limitDays = 60 } = useQuery({ queryKey: ['backdate-limit'], queryFn: getBackdateLimit, staleTime: 5 * 60_000 })
  const { data: events = [] } = useQuery({ queryKey: ['event-options'], queryFn: listEventOptions, staleTime: 60_000 })
  const schema = useMemo(() => createActivitySchema(limitDays), [limitDays])

  // Um id por envio: impede duplo clique e reenvio (client_request_id UNIQUE no banco).
  const [requestId, setRequestId] = useState(() => crypto.randomUUID())
  const [photo, setPhoto] = useState<File | null>(null)
  const [pendingValues, setPendingValues] = useState<ActivityFormValues | null>(null)
  const [similar, setSimilar] = useState<Similar | null>(null)
  const [member, setMember] = useState<{ id: string; full_name: string; avatar_path: string | null } | null>(null)
  const [memberSearch, setMemberSearch] = useState('')
  const debouncedSearch = useDebounced(memberSearch)

  const canForOthers = can('activities.register_for_others')
  const canApprove = can('activities.review')

  const { register, handleSubmit, watch, reset, formState: { errors } } = useForm<ActivityFormInput, unknown, ActivityFormValues>({
    resolver: zodResolver(schema) as unknown as Resolver<ActivityFormInput, unknown, ActivityFormValues>,
    defaultValues: { activityDate: appTodayISO(), distance: '', hours: '', minutes: '', seconds: '', activityType: 'run', eventId: '', notes: '', memberId: '', approveNow: false },
  })

  const { data: found = [] } = useQuery({
    queryKey: ['member-search', debouncedSearch],
    queryFn: () => searchMembersForActivity(debouncedSearch),
    enabled: canForOthers && !member && debouncedSearch.length >= 2,
  })

  const submit = useMutation({
    mutationFn: async ({ v, confirmDuplicate }: { v: ActivityFormValues; confirmDuplicate: boolean }) => {
      const targetId = member?.id ?? profile!.id
      let imagePath: string | null = null
      if (photo) imagePath = await uploadActivityPhoto(targetId, await compressImage(photo))
      return createActivity({
        clientRequestId: requestId,
        activityDate: v.activityDate,
        distanceKm: parseDecimal(v.distance)!,
        durationSeconds: toDurationSeconds(v.hours, v.minutes, v.seconds),
        activityType: v.activityType,
        memberId: member?.id ?? null,
        eventId: v.eventId || null,
        notes: v.notes || null,
        imagePath,
        confirmDuplicate,
        approve: canApprove && v.approveNow,
      })
    },
    onSuccess: (res, vars) => {
      if (!res.ok) { setPendingValues(vars.v); setSimilar(res.similar); return }
      void qc.invalidateQueries({ queryKey: ['my-activities'] })
      void qc.invalidateQueries({ queryKey: ['member-dashboard'] })
      void qc.invalidateQueries({ queryKey: ['admin'] })
      void qc.invalidateQueries({ queryKey: ['ranking'] })
      toast.success(res.status === 'approved' ? 'Atividade registrada e aprovada.' : 'Atividade registrada! Ela aparece no ranking quando for aprovada.')
      setRequestId(crypto.randomUUID())
      setPhoto(null); setMember(null); setMemberSearch('')
      reset()
      navigate(member ? '/admin/atividades' : '/app/historico')
    },
    onError: (e) => toast.error(translateError(e)),
  })

  useEffect(() => { if (!photo && fileRef.current) fileRef.current.value = '' }, [photo])

  return (
    <div className="max-w-xl">
      <PageHeader title="Registrar corrida" description="Informe distância e tempo. A atividade passa por aprovação antes de entrar no ranking." />
      <form onSubmit={handleSubmit((v) => submit.mutate({ v, confirmDuplicate: false }))} noValidate className="space-y-4">
        {canForOthers && (
          <Card>
            <p className="mb-2 text-sm font-medium">Integrante</p>
            {member ? (
              <div className="flex items-center justify-between gap-3 rounded-lg border border-gold/40 bg-gold/5 p-3">
                <div className="flex items-center gap-3"><MemberAvatar name={member.full_name} path={member.avatar_path} size="sm" /><span>{member.full_name}</span></div>
                <button type="button" onClick={() => setMember(null)} aria-label="Voltar a registrar para mim" className="grid min-h-touch min-w-touch place-items-center text-muted hover:text-text"><X className="h-4 w-4" aria-hidden /></button>
              </div>
            ) : (
              <div>
                <div className="relative">
                  <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted" aria-hidden />
                  <input value={memberSearch} onChange={(e) => setMemberSearch(e.target.value)} placeholder="Registrar para outro integrante? Busque pelo nome"
                    aria-label="Buscar integrante" className="min-h-touch w-full rounded-lg border border-border bg-surface-2 pl-9 pr-3 text-[15px] focus:border-gold focus:outline-none focus:ring-1 focus:ring-gold" />
                </div>
                {found.length > 0 && (
                  <ul className="mt-2 divide-y divide-border rounded-lg border border-border">
                    {found.map((m) => (
                      <li key={m.id}><button type="button" onClick={() => setMember({ id: m.id!, full_name: m.full_name!, avatar_path: m.avatar_path })}
                        className="flex min-h-touch w-full items-center gap-3 px-3 text-left hover:bg-surface-2"><MemberAvatar name={m.full_name} path={m.avatar_path} size="sm" />{m.full_name}</button></li>
                    ))}
                  </ul>
                )}
                {!member && <p className="mt-2 text-xs text-muted">Sem seleção, a atividade é registrada para você.</p>}
              </div>
            )}
          </Card>
        )}

        <Card>
          <ActivityFields register={register} watch={watch} errors={errors} events={events} limitDays={limitDays} />
          <div className="mt-4">
            <input ref={fileRef} id="activity-photo" type="file" accept={LIMITS.imageMimeTypes.join(',')} className="sr-only"
              onChange={(e) => {
                const f = e.target.files?.[0]
                if (f && f.size > LIMITS.imageMaxBytes) { toast.error('A imagem deve ter no máximo 8 MB.'); e.target.value = ''; return }
                setPhoto(f ?? null)
              }} />
            <div className="flex flex-wrap items-center gap-3">
              <Button type="button" variant="secondary" size="sm" icon={<Camera className="h-4 w-4" aria-hidden />} onClick={() => fileRef.current?.click()}>
                {photo ? 'Trocar foto' : 'Adicionar foto (opcional)'}
              </Button>
              {photo && <span className="flex items-center gap-1 text-sm text-muted">{photo.name}<button type="button" onClick={() => setPhoto(null)} aria-label="Remover foto" className="grid min-h-touch min-w-touch place-items-center"><X className="h-4 w-4" aria-hidden /></button></span>}
            </div>
          </div>
          {canApprove && <Checkbox className="mt-3" label="Aprovar já ao registrar" {...register('approveNow')} />}
        </Card>

        <Button type="submit" size="lg" className="w-full" loading={submit.isPending}>Registrar atividade</Button>
      </form>

      <ConfirmDialog
        open={Boolean(similar)}
        onClose={() => { setSimilar(null); setPendingValues(null) }}
        title="Parece que esta atividade já foi registrada"
        description={
          <div className="space-y-2">
            <p>Já existe uma atividade parecida na mesma data:</p>
            <ul className="space-y-1">
              {similar?.map((s) => (
                <li key={s.id} className="tabular rounded-lg border border-border bg-surface-2 px-3 py-2 text-text">
                  {formatDateOnly(s.activity_date)} · {formatKm(s.distance_km)} · {formatDuration(s.duration_seconds)}
                </li>
              ))}
            </ul>
            <p>Deseja registrar mesmo assim?</p>
          </div>
        }
        confirmLabel="Registrar mesmo assim"
        onConfirm={async () => { if (pendingValues) await submit.mutateAsync({ v: pendingValues, confirmDuplicate: true }).catch(() => undefined) }}
      />
    </div>
  )
}
