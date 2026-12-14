import { useEffect, useState } from 'react'
import { useForm, type Resolver } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { Button, Card, Checkbox, ConfirmDialog, EmptyState, ErrorState, Input, Modal, PageHeader, Select, Skeleton, Textarea, useToast } from '@/components/ui'
import { ChallengeStatusBadge, daysLeftLabel, formatAmount, period } from '@/components/ChallengeBits'
import { ProgressBar } from '@/components/ProgressBar'
import { CHALLENGE_GOAL_LABELS, CHALLENGE_GOAL_TYPES } from '@/lib/constants'
import { translateError } from '@/lib/errors'
import { appTodayISO } from '@/lib/format'
import { challengeSchema, type ChallengeFormValues } from '@/lib/schemas'
import { createChallenge, deleteDraftChallenge, finishChallenge, listChallenges, setChallengeStatus, updateChallenge, type ChallengeRow } from '@/services/challenges'

const blank = (): ChallengeFormValues => ({ title: '', description: '', goalType: 'collective_km', goalValue: '', startDate: appTodayISO(), endDate: '', requiresEnrollment: false })

function Form({ open, editing, onClose, onDone }: { open: boolean; editing: ChallengeRow | null; onClose: () => void; onDone: () => void }) {
  const toast = useToast()
  const locked = Boolean(editing && editing.status !== 'draft')
  const { register, handleSubmit, reset, formState: { errors } } = useForm<ChallengeFormValues>({ resolver: zodResolver(challengeSchema) as unknown as Resolver<ChallengeFormValues>, defaultValues: blank() })
  useEffect(() => {
    if (!open) return
    reset(editing ? {
      title: editing.title!, description: editing.description ?? '', goalType: editing.goal_type as ChallengeFormValues['goalType'],
      goalValue: String(editing.goal_value).replace('.', ','), startDate: editing.start_date!, endDate: editing.end_date!, requiresEnrollment: Boolean(editing.requires_enrollment),
    } : blank())
  }, [open, editing, reset])
  const save = useMutation({
    mutationFn: (v: ChallengeFormValues) => (editing ? updateChallenge(editing.id!, v, locked) : createChallenge(v)),
    onSuccess: () => { toast.success(editing ? 'Desafio atualizado.' : 'Desafio criado como rascunho. Publique quando estiver pronto.'); onDone(); onClose() },
    onError: (e) => toast.error(translateError(e)),
  })
  return (
    <Modal open={open} onClose={onClose} title={editing ? 'Editar desafio' : 'Novo desafio'} size="lg"
      description={locked ? 'Desafio já publicado: tipo de meta, data inicial e inscrição não podem mudar.' : undefined}
      footer={<><Button variant="ghost" onClick={onClose}>Fechar</Button><Button type="submit" form="challenge-form" loading={save.isPending}>Salvar</Button></>}>
      <form id="challenge-form" onSubmit={handleSubmit((v) => save.mutate(v))} noValidate className="space-y-3">
        <Input label="Título" required error={errors.title?.message} {...register('title')} />
        <Textarea label="Descrição" rows={3} error={errors.description?.message} {...register('description')} />
        <div className="grid gap-3 sm:grid-cols-2">
          <Select label="Tipo de meta" required disabled={locked} {...register('goalType')}>
            {CHALLENGE_GOAL_TYPES.map((t) => <option key={t} value={t}>{CHALLENGE_GOAL_LABELS[t].label}</option>)}
          </Select>
          <Input label="Meta" required inputMode="decimal" error={errors.goalValue?.message} {...register('goalValue')} />
          <Input label="Data inicial" type="date" required disabled={locked} error={errors.startDate?.message} {...register('startDate')} />
          <Input label="Data final" type="date" required error={errors.endDate?.message} {...register('endDate')} />
        </div>
        <Checkbox label="Exige inscrição (só inscritos contam)" disabled={locked} {...register('requiresEnrollment')} />
      </form>
    </Modal>
  )
}

type Action = { kind: 'activate' | 'cancel' | 'finish' | 'delete'; c: ChallengeRow }

export function ChallengesAdminPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const [formOpen, setFormOpen] = useState(false)
  const [editing, setEditing] = useState<ChallengeRow | null>(null)
  const [action, setAction] = useState<Action | null>(null)
  const q = useQuery({ queryKey: ['challenges', 'admin'], queryFn: () => listChallenges() })
  const refresh = () => { void qc.invalidateQueries({ queryKey: ['challenges'] }); void qc.invalidateQueries({ queryKey: ['challenge'] }); void qc.invalidateQueries({ queryKey: ['member-dashboard'] }) }

  const copy = {
    activate: { title: 'Publicar desafio?', text: 'Todos os integrantes aprovados serão avisados. Depois de publicado, tipo de meta, data inicial e inscrição não mudam.', ok: 'Publicar', danger: false },
    finish: { title: 'Encerrar desafio?', text: 'O resultado é fechado agora: quem atingiu a meta recebe a conclusão e as conquistas ligadas a ela.', ok: 'Encerrar', danger: false },
    cancel: { title: 'Cancelar desafio?', text: 'O desafio é cancelado e não pode ser reaberto.', ok: 'Cancelar desafio', danger: true },
    delete: { title: 'Excluir rascunho?', text: 'Essa ação não pode ser desfeita.', ok: 'Excluir', danger: true },
  } as const

  async function run() {
    if (!action) return
    const { kind, c } = action
    try {
      if (kind === 'activate') await setChallengeStatus(c.id!, 'active')
      else if (kind === 'cancel') await setChallengeStatus(c.id!, 'canceled')
      else if (kind === 'delete') await deleteDraftChallenge(c.id!)
      else { const n = await finishChallenge(c.id!); toast.success(`Desafio encerrado. ${n} integrante(s) concluíram.`); refresh(); return }
      toast.success('Feito.'); refresh()
    } catch (e) { toast.error(translateError(e)); throw e }
  }

  return (
    <div className="max-w-4xl">
      <PageHeader title="Desafios" description="Crie, publique, encerre ou cancele desafios. O progresso é sempre calculado, nunca digitado."
        actions={<Button icon={<Plus className="h-4 w-4" aria-hidden />} onClick={() => { setEditing(null); setFormOpen(true) }}>Novo desafio</Button>} />
      <div className="space-y-3">
        {q.isLoading && [0, 1].map((i) => <Skeleton key={i} className="h-32" />)}
        {q.isError && <ErrorState message={translateError(q.error)} onRetry={() => q.refetch()} />}
        {q.data?.length === 0 && <EmptyState title="Nenhum desafio ainda" description='Use "Novo desafio" para criar o primeiro.' />}
        {q.data?.map((c) => (
          <Card key={c.id}>
            <div className="mb-2 flex flex-wrap items-start justify-between gap-2">
              <div><h2 className="font-display text-xl font-semibold">{c.title}</h2>
                <p className="text-sm text-muted">{CHALLENGE_GOAL_LABELS[c.goal_type as keyof typeof CHALLENGE_GOAL_LABELS].label} · {period(c.start_date!, c.end_date!)}{c.requires_enrollment ? ' · com inscrição' : ''}</p></div>
              <div className="flex items-center gap-2"><ChallengeStatusBadge status={c.status!} /><span className="text-xs text-muted">{daysLeftLabel(c.status!, c.days_left!)}</span></div>
            </div>
            {c.status !== 'draft' && (
              <div className="mb-3">
                <div className="mb-1 flex justify-between text-sm"><span>{c.participants_count} participante(s)</span><span className="tabular">{formatAmount(c.progress!, c.goal_type!)} / {formatAmount(c.goal_value!, c.goal_type!)}</span></div>
                <ProgressBar percent={c.percent!} label={`Progresso em ${c.title}`} />
              </div>
            )}
            <div className="flex flex-wrap gap-2">
              {(c.status === 'draft' || c.status === 'active') && <Button variant="secondary" onClick={() => { setEditing(c); setFormOpen(true) }}>Editar</Button>}
              {c.status === 'draft' && <Button onClick={() => setAction({ kind: 'activate', c })}>Publicar</Button>}
              {c.status === 'active' && <Button variant="outline" onClick={() => setAction({ kind: 'finish', c })}>Encerrar desafio</Button>}
              {(c.status === 'draft' || c.status === 'active') && <Button variant="ghost" onClick={() => setAction({ kind: 'cancel', c })}>Cancelar</Button>}
              {c.status === 'draft' && <Button variant="ghost" onClick={() => setAction({ kind: 'delete', c })}>Excluir</Button>}
            </div>
          </Card>
        ))}
      </div>
      <Form open={formOpen} editing={editing} onClose={() => setFormOpen(false)} onDone={refresh} />
      <ConfirmDialog open={Boolean(action)} onClose={() => setAction(null)} title={action ? copy[action.kind].title : ''}
        description={action ? <><strong>{action.c.title}</strong><br />{copy[action.kind].text}</> : undefined}
        confirmLabel={action ? copy[action.kind].ok : undefined} tone={action && copy[action.kind].danger ? 'danger' : 'primary'} onConfirm={run} />
    </div>
  )
}
