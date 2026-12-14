import { useEffect, useState } from 'react'
import { useForm, type Resolver } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { Badge, Button, Card, Checkbox, ConfirmDialog, EmptyState, ErrorState, Input, Modal, PageHeader, Select, Skeleton, Textarea, useToast } from '@/components/ui'
import { MemberAvatar } from '@/components/MemberAvatar'
import { translateError } from '@/lib/errors'
import { formatDate, formatNumber } from '@/lib/format'
import { achievementSchema, type AchievementFormValues } from '@/lib/schemas'
import { createAchievement, listAchievementsAdmin, listHolders, revokeAchievement, updateAchievement, type AchievementRow, type Holder } from '@/services/achievements'

const TYPE_LABEL = { total_km: 'Quilômetros acumulados', activity_count: 'Atividades aprovadas', attendance_count: 'Presenças efetivas', challenge_completed: 'Desafios concluídos' } as const
const TYPES = Object.keys(TYPE_LABEL) as Array<keyof typeof TYPE_LABEL>
const blank: AchievementFormValues = { title: '', description: '', achievementType: 'total_km', threshold: '', sortOrder: '0', isActive: true }

function Form({ open, editing, onClose, onDone }: { open: boolean; editing: AchievementRow | null; onClose: () => void; onDone: () => void }) {
  const toast = useToast()
  const { register, handleSubmit, reset, formState: { errors } } = useForm<AchievementFormValues>({ resolver: zodResolver(achievementSchema) as unknown as Resolver<AchievementFormValues>, defaultValues: blank })
  useEffect(() => {
    if (open) reset(editing ? { title: editing.title, description: editing.description ?? '', achievementType: editing.achievement_type as AchievementFormValues['achievementType'],
      threshold: String(editing.threshold).replace('.', ','), sortOrder: String(editing.sort_order), isActive: editing.is_active } : blank)
  }, [open, editing, reset])
  const save = useMutation({
    mutationFn: (v: AchievementFormValues) => (editing ? updateAchievement(editing.id, v) : createAchievement(v)),
    onSuccess: () => { toast.success('Conquista salva.'); onDone(); onClose() },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open={open} onClose={onClose} title={editing ? 'Editar conquista' : 'Nova conquista'}
      description="Novas regras valem para o futuro: ninguém recebe conquista sem dados reais."
      footer={<><Button variant="ghost" onClick={onClose}>Fechar</Button><Button type="submit" form="ach-form" loading={save.isPending}>Salvar</Button></>}>
      <form id="ach-form" onSubmit={handleSubmit((v) => save.mutate(v))} noValidate className="space-y-3">
        <Input label="Título" required error={errors.title?.message} {...register('title')} />
        <Textarea label="Descrição" rows={2} error={errors.description?.message} {...register('description')} />
        <div className="grid gap-3 sm:grid-cols-2">
          <Select label="Regra" {...register('achievementType')}>{TYPES.map((t) => <option key={t} value={t}>{TYPE_LABEL[t]}</option>)}</Select>
          <Input label="Valor para desbloquear" required inputMode="decimal" error={errors.threshold?.message} {...register('threshold')} />
          <Input label="Ordem" inputMode="numeric" error={errors.sortOrder?.message} {...register('sortOrder')} />
        </div>
        <Checkbox label="Ativa" {...register('isActive')} />
      </form>
    </Modal>
  )
}

function Holders({ achievement, onClose }: { achievement: AchievementRow | null; onClose: () => void }) {
  const toast = useToast()
  const qc = useQueryClient()
  const [target, setTarget] = useState<Holder | null>(null)
  const q = useQuery({ queryKey: ['admin', 'holders', achievement?.id], queryFn: () => listHolders(achievement!.id), enabled: Boolean(achievement) })
  return (
    <Modal open={Boolean(achievement)} onClose={onClose} title="Quem desbloqueou" description={achievement?.title} size="lg">
      {q.isLoading && <Skeleton className="h-24" />}
      {q.data?.length === 0 && <p className="text-muted">Ninguém desbloqueou ainda.</p>}
      <ul className="divide-y divide-border">
        {q.data?.map((h) => (
          <li key={h.member_id} className="flex items-center gap-3 py-2">
            <MemberAvatar name={h.full_name} path={h.avatar_path} size="sm" />
            <div className="min-w-0 flex-1"><p className="truncate">{h.full_name}</p>
              <p className="text-xs text-muted">{formatDate(h.unlocked_at!)}{h.revoked_at ? ` · revogada: ${h.revoked_reason}` : ''}</p></div>
            {h.revoked_at ? <Badge tone="danger">Revogada</Badge> : <Button size="sm" variant="ghost" onClick={() => setTarget(h)}>Revogar</Button>}
          </li>
        ))}
      </ul>
      <ConfirmDialog open={Boolean(target)} onClose={() => setTarget(null)} tone="danger" title="Revogar conquista?"
        description={`${target?.full_name} perde esta conquista. A ação fica registrada e ela não será concedida de novo automaticamente.`}
        confirmLabel="Revogar" reason={{ label: 'Motivo da revogação', minLength: 3, maxLength: 500 }}
        onConfirm={async (reason) => {
          try { await revokeAchievement(target!.member_id!, achievement!.id, reason); toast.success('Conquista revogada.'); void qc.invalidateQueries({ queryKey: ['admin', 'holders'] }) }
          catch (e) { toast.error(translateError(e)); throw e }
        }} />
    </Modal>
  )
}

export function AchievementsAdminPage() {
  const qc = useQueryClient()
  const [formOpen, setFormOpen] = useState(false)
  const [editing, setEditing] = useState<AchievementRow | null>(null)
  const [holders, setHolders] = useState<AchievementRow | null>(null)
  const q = useQuery({ queryKey: ['admin', 'achievements'], queryFn: listAchievementsAdmin })
  return (
    <div className="max-w-3xl">
      <PageHeader title="Conquistas" description="Regras de desbloqueio automático. Uma conquista já recebida não some se uma atividade for corrigida; só a revogação manual a retira."
        actions={<Button icon={<Plus className="h-4 w-4" aria-hidden />} onClick={() => { setEditing(null); setFormOpen(true) }}>Nova conquista</Button>} />
      <div className="space-y-3">
        {q.isLoading && <Skeleton className="h-32" />}
        {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
        {q.data?.length === 0 && <EmptyState title="Nenhuma conquista cadastrada" />}
        {q.data?.map((a) => (
          <Card key={a.id}>
            <div className="flex flex-wrap items-start justify-between gap-2">
              <div><h2 className="font-display text-lg font-semibold">{a.title}</h2>
                <p className="text-sm text-muted">{TYPE_LABEL[a.achievement_type as keyof typeof TYPE_LABEL]}: {formatNumber(a.threshold, 2)}</p></div>
              {!a.is_active && <Badge>Inativa</Badge>}
            </div>
            <div className="mt-3 flex gap-2">
              <Button variant="secondary" size="sm" onClick={() => { setEditing(a); setFormOpen(true) }}>Editar</Button>
              <Button variant="ghost" size="sm" onClick={() => setHolders(a)}>Quem desbloqueou</Button>
            </div>
          </Card>
        ))}
      </div>
      <Form open={formOpen} editing={editing} onClose={() => setFormOpen(false)} onDone={() => void qc.invalidateQueries({ queryKey: ['admin', 'achievements'] })} />
      <Holders achievement={holders} onClose={() => setHolders(null)} />
    </div>
  )
}
