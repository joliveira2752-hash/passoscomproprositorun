import { useState } from 'react'
import { Button, Card, CardHeader, ConfirmDialog, useToast } from '@/components/ui'
import { translateError } from '@/lib/errors'
import { exportMyData, requestAccountDeletion } from '@/services/profiles'

/** LGPD: baixar os próprios dados e pedir a exclusão da conta. */
export function PrivacyCard() {
  const toast = useToast()
  const [busy, setBusy] = useState(false)
  const [confirming, setConfirming] = useState(false)
  async function download() {
    setBusy(true)
    try {
      const url = URL.createObjectURL(new Blob([await exportMyData()], { type: 'application/json' }))
      const a = document.createElement('a')
      a.href = url; a.download = 'meus-dados.json'; a.click()
      URL.revokeObjectURL(url)
    } catch (e) { toast.error(translateError(e)) } finally { setBusy(false) }
  }
  return (
    <Card className="mt-4">
      <CardHeader title="Meus dados (LGPD)" subtitle="Você pode baixar uma cópia dos seus dados ou pedir a exclusão da conta." />
      <div className="flex flex-wrap gap-3">
        <Button variant="secondary" loading={busy} onClick={download}>Baixar meus dados</Button>
        <Button variant="danger" onClick={() => setConfirming(true)}>Pedir exclusão da conta</Button>
      </div>
      <ConfirmDialog open={confirming} onClose={() => setConfirming(false)} title="Pedir exclusão da conta" tone="danger" confirmLabel="Enviar pedido"
        description="A organização analisa o pedido e remove seus dados pessoais. Registros de auditoria e quilômetros agregados podem ser mantidos de forma anônima."
        reason={{ label: 'Motivo (opcional)', minLength: 0 }}
        onConfirm={async (reason) => { try { await requestAccountDeletion(reason); toast.success('Pedido enviado à organização.') } catch (e) { toast.error(translateError(e)) } setConfirming(false) }} />
    </Card>
  )
}
