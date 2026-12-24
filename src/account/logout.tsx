import { useRef, useState } from 'react'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { useT } from '@/i18n'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { SignOutIcon } from '@/ui/icons'
import { Sheet } from '@/ui/page'

export function Logout({ testID }: { testID: string }) {
  const t = useT()
  const [confirm, show] = useState(false)
  const [pending, wait] = useState(false)
  const [error, fail] = useState<unknown>()
  const lock = useRef(false)
  function cancel() {
    if (lock.current) return
    show(false)
    fail(undefined)
  }
  async function logout() {
    if (!confirm || lock.current) return
    lock.current = true
    wait(true)
    fail(undefined)
    try { await signOut(); show(false) }
    catch (e) { fail(e) }
    finally { lock.current = false; wait(false) }
  }
  return <>
    <Row danger trailing={false} icon={SignOutIcon} label={t('Odjavite se')} onPress={() => show(true)} testID={testID} />
    <Sheet visible={confirm} title={t('Odjavite se')} onClose={cancel} testID="logout-prompt">
      <T>{t('Odjavićete se samo na ovom uređaju.')}</T>
      <Notice text={explain(t, error)} />
      <Button variant="destructive" label={t('Odjavite se')} onPress={logout} loading={pending} testID="logout-confirm" />
      <LinkButton label={t('Ostanite prijavljeni')} onPress={cancel} disabled={pending}
        style={{ alignSelf: 'center' }} testID="logout-cancel" />
    </Sheet>
  </>
}
