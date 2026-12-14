import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Crown } from 'lucide-react'
import { Button, Card, ConfirmDialog, ErrorState, PageHeader, Select, Skeleton, Switch, useToast } from '@/components/ui'
import { MemberAvatar } from '@/components/MemberAvatar'
import { MembershipBadge, RoleBadge } from '@/components/StatusBadges'
import { usePermissions } from '@/hooks/usePermissions'
import { useAuth } from '@/hooks/useAuth'
import {
  grantPermission, listMembers, listStaff, revokePermission, setMemberRole, transferOwnership, type StaffRow,
} from '@/services/members'
import { PERMISSIONS, PERMISSION_LABELS, ROLE_LABELS, type Permission, type Role } from '@/lib/constants'
import { translateError } from '@/lib/errors'

/** Lista de admins e organizers com as permissões em chaves liga/desliga. Só o owner altera admins. */
export function AdminsPage() {
  const toast = useToast()
  const qc = useQueryClient()
  const { profile } = useAuth()
  const { isOwner } = usePermissions()
  const staff = useQuery({ queryKey: ['admin', 'staff'], queryFn: listStaff })
  const [newRole, setNewRole] = useState<{ member: string; role: Role } | null>(null)
  const [transferTo, setTransferTo] = useState<StaffRow | null>(null)
  const [pickMember, setPickMember] = useState('')
  const [pickRole, setPickRole] = useState<'organizer' | 'admin'>('organizer')

  const candidates = useQuery({
    queryKey: ['admin', 'members', 'candidates'],
    queryFn: () => listMembers({ search: '', status: 'approved', role: 'member', sort: 'full_name', desc: false, page: 1, pageSize: 100 }),
  })

  const refresh = () => qc.invalidateQueries({ queryKey: ['admin'] })
  const onError = (e: unknown) => { toast.error(translateError(e)); void refresh() }

  const togglePermission = useMutation({
    mutationFn: ({ userId, permission, on }: { userId: string; permission: Permission; on: boolean }) =>
      on ? grantPermission(userId, permission) : revokePermission(userId, permission),
    onSuccess: () => { toast.success('Permissão atualizada.'); void refresh() },
    onError,
  })
  const changeRole = useMutation({
    mutationFn: ({ userId, role }: { userId: string; role: Role }) => setMemberRole(userId, role),
    onSuccess: () => { toast.success('Papel atualizado.'); void refresh() },
    onError,
  })
  const transfer = useMutation({
    mutationFn: ({ userId, confirmation }: { userId: string; confirmation: string }) => transferOwnership(userId, confirmation),
    onSuccess: () => { toast.success('Responsabilidade transferida. Você agora é administrador.'); window.setTimeout(() => window.location.assign('/admin'), 600) },
    onError,
  })

  function canEditRole(s: StaffRow) {
    if (s.id === profile?.id || s.role === 'owner') return false
    return s.role === 'admin' ? isOwner : true // admin só mexe em organizers
  }

  return (
    <div>
      <PageHeader title="Administradores e permissões"
        description="Organizadores recebem apenas as permissões marcadas aqui. Administradores têm todas. Só o responsável (owner) cria ou remove administradores." />

      <Card className="mb-6">
        <h2 className="mb-3 text-lg">Promover um integrante</h2>
        <div className="grid gap-3 md:grid-cols-[1fr_220px_auto] md:items-end">
          <Select label="Integrante aprovado" value={pickMember} onChange={(e) => setPickMember(e.target.value)}>
            <option value="">Selecione…</option>
            {candidates.data?.rows.map((m) => <option key={m.id} value={m.id!}>{m.full_name}</option>)}
          </Select>
          <Select label="Novo papel" value={pickRole} onChange={(e) => setPickRole(e.target.value as 'organizer' | 'admin')}>
            <option value="organizer">{ROLE_LABELS.organizer}</option>
            {isOwner && <option value="admin">{ROLE_LABELS.admin}</option>}
          </Select>
          <Button disabled={!pickMember} onClick={() => setNewRole({ member: pickMember, role: pickRole })}>Promover</Button>
        </div>
        {candidates.data && candidates.data.rows.length === 0 && <p className="mt-3 text-sm text-muted">Nenhum integrante comum disponível para promoção.</p>}
      </Card>

      {staff.isLoading && <div className="space-y-3"><Skeleton className="h-40" /><Skeleton className="h-40" /></div>}
      {staff.isError && <ErrorState message={translateError(staff.error)} onRetry={() => void staff.refetch()} />}
      <ul className="space-y-4">
        {staff.data?.map((s) => (
          <li key={s.id}>
            <Card>
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div className="flex items-center gap-3">
                  <MemberAvatar name={s.full_name} path={s.avatar_path} />
                  <div>
                    <p className="font-medium">{s.full_name}{s.id === profile?.id && <span className="text-muted"> (você)</span>}</p>
                    <p className="text-xs text-muted">{s.email}</p>
                  </div>
                </div>
                <div className="flex flex-wrap items-center gap-2">
                  {s.role === 'owner' && <Crown className="h-4 w-4 text-gold" aria-label="Responsável" />}
                  <RoleBadge role={s.role!} /><MembershipBadge status={s.membership_status!} />
                </div>
              </div>

              {s.role === 'organizer' && (
                <div className="mt-4 divide-y divide-border border-t border-border">
                  {PERMISSIONS.map((perm) => (
                    <Switch key={perm} label={PERMISSION_LABELS[perm]} checked={s.permissions?.includes(perm) ?? false}
                      disabled={togglePermission.isPending}
                      onChange={(on) => togglePermission.mutate({ userId: s.id!, permission: perm, on })} />
                  ))}
                </div>
              )}
              {s.role !== 'organizer' && <p className="mt-3 text-sm text-muted">{s.role === 'owner' ? 'Responsável pela comunidade: acesso total, auditoria completa e gestão de administradores.' : 'Administrador: possui todas as permissões.'}</p>}

              {(canEditRole(s) || (isOwner && s.role === 'admin' && s.id !== profile?.id)) && (
                <div className="mt-4 flex flex-wrap gap-2 border-t border-border pt-4">
                  {canEditRole(s) && s.role === 'organizer' && <Button size="sm" variant="secondary" onClick={() => setNewRole({ member: s.id!, role: 'member' })}>Remover papel de organizador</Button>}
                  {canEditRole(s) && s.role === 'admin' && <Button size="sm" variant="secondary" onClick={() => setNewRole({ member: s.id!, role: 'organizer' })}>Rebaixar para organizador</Button>}
                  {isOwner && s.role === 'admin' && s.membership_status === 'approved' && s.id !== profile?.id &&
                    <Button size="sm" variant="outline" onClick={() => setTransferTo(s)}>Transferir responsabilidade</Button>}
                </div>
              )}
            </Card>
          </li>
        ))}
      </ul>

      <ConfirmDialog
        open={Boolean(newRole)}
        onClose={() => setNewRole(null)}
        title="Alterar papel?"
        description={newRole && <>Novo papel: <strong>{ROLE_LABELS[newRole.role]}</strong>. A pessoa será avisada e a mudança fica registrada na auditoria.</>}
        confirmLabel="Confirmar"
        onConfirm={async () => { if (newRole) await changeRole.mutateAsync({ userId: newRole.member, role: newRole.role }).then(() => setPickMember('')).catch(() => undefined) }}
      />
      <ConfirmDialog
        open={Boolean(transferTo)}
        onClose={() => setTransferTo(null)}
        title="Transferir responsabilidade"
        description={transferTo && <>{transferTo.full_name} passará a ser o responsável (owner) e você se tornará administrador. Esta ação é registrada e só o novo responsável poderá desfazê-la.</>}
        confirmLabel="Transferir"
        tone="danger"
        confirmText={transferTo?.full_name ?? ''}
        onConfirm={async () => { if (transferTo) await transfer.mutateAsync({ userId: transferTo.id!, confirmation: transferTo.full_name! }).catch(() => undefined) }}
      />
    </div>
  )
}
