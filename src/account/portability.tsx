import { useCallback, useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router, useFocusEffect } from 'expo-router'
import { randomUUID } from 'expo-crypto'
import { Directory, FileMode, type FileHandle } from 'expo-file-system'
import { useQueryClient } from '@tanstack/react-query'
import { useAccount } from '@/auth/account'
import { backend, signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { useCommand } from '@/data/requests'
import { Failure, read } from '@/data/rpc'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, Check, LinkButton, Notice, T } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { PartialExport, writeExport, type ExportFile, type ExportPage } from './archive.ts'
import { back } from './shared.tsx'

function createFile(folder: Directory, name: string): ExportFile {
  const file = folder.createFile(name, 'application/json')
  let handle: FileHandle | undefined
  return {
    write(bytes) {
      handle ??= file.open(FileMode.WriteOnly)
      return handle.writeBytes(bytes)
    },
    close() { handle?.close(); handle = undefined },
    remove() { file.delete() },
  }
}

export function ExportScreen() {
  const t = useT()
  const { account } = useAccount()
  const command = useCommand()
  const active = useRef<AbortController | null>(null)
  const [pending, wait] = useState(false)
  const [result, show] = useState<{ kind: 'error' | 'info'; text: string }>()
  useFocusEffect(useCallback(() => {
    const { data } = backend().auth.onAuthStateChange((event, session) => {
      if (event === 'SIGNED_OUT' || (session && session.user.id !== account.userId)) active.current?.abort()
    })
    return () => { data.subscription.unsubscribe(); active.current?.abort() }
  }, [account.userId]))
  async function start() {
    if (active.current) return
    const job = new AbortController()
    const { signal } = job
    active.current = job
    wait(true)
    command.clear()
    show(undefined)
    const name = 'uskoci-' + new Date().toISOString().slice(0, 10) + '-' + randomUUID().slice(0, 8) + '.json'
    try {
      const directory = await Directory.pickDirectoryAsync()
      if (!directory || signal.aborted) return
      const receipt = await command.run('account.export', { confirm: true })
      if (!receipt || signal.aborted) return
      await writeExport({
        signal,
        create: () => createFile(directory, name),
        page: cursor => read<ExportPage>('account.page',
          cursor === undefined ? { id: receipt.id } : { id: receipt.id, cursor }, signal),
      })
      show({ kind: 'info', text: t('Sačuvano u izabranoj fascikli · {name}', { name }) })
    } catch (error) {
      if (error instanceof PartialExport) {
        show({ kind: 'error', text: t('Obrišite nepotpunu datoteku iz izabrane fascikle · {name}', { name }) })
      } else if (!signal.aborted && !(error && typeof error === 'object' && 'code' in error &&
        error.code === 'ERR_PICKER_CANCELLED')) {
        show({ kind: 'error', text: t('Izvoz nije uspeo. Proverite vezu i pristup fascikli pa pokušajte ponovo.') })
      }
    } finally {
      active.current = null
      wait(false)
    }
  }
  return <Screen title={t('Izvoz podataka')} onBack={pending ? () => active.current?.abort() : back}
    testID="account-export" footer={<>
      <Button label={t('Izaberite fasciklu i sačuvajte')} onPress={start} loading={pending} testID="export-start" />
      {pending && <LinkButton label={t('Prekinite izvoz')} onPress={() => active.current?.abort()} style={s.center} />}
    </>}>
    <View style={s.hero}><Art name="document" size={74} /></View>
    <T tone="card">{t('Kopija podataka sa naloga')}</T>
    <T>{t('Sačuvajte svoje podatke u JSON datoteci. Izaberite privatnu fasciklu kojoj samo vi imate pristup.')}</T>
    <T muted>{t('Kopija ostaje u izabranoj fascikli i posle odjave ili brisanja naloga.')}</T>
    <Notice text={explain(t, command.error)} />
    {result && <Notice text={result.text} kind={result.kind} />}
  </Screen>
}

export function ClosureScreen() {
  const t = useT()
  const { account } = useAccount()
  const cache = useQueryClient()
  const action = useCommand()
  const [agreed, check] = useState(false)
  const [confirm, show] = useState(false)
  const [closing, sent] = useState(false)
  const [problem, fail] = useState<unknown>()
  const [pending, wait] = useState(false)
  const lock = useRef(false)
  const blocked = action.error instanceof Failure && action.error.code === 'ACTIVE_AGREEMENTS'
  async function close() {
    if (lock.current || !agreed || (!closing && !confirm)) return
    lock.current = true
    wait(true)
    fail(undefined)
    try {
      if (!closing) {
        const receipt = await action.run<{ id: string; status: 'CLOSING' }>('account.close', { confirm: true })
        if (!receipt) return
        if (!receipt.id || receipt.status !== 'CLOSING') throw new Failure('UNAVAILABLE')
        sent(true)
      }
      const latest = await backend().auth.getSession()
      if (latest.error) throw latest.error
      if (latest.data.session?.user.id === account.userId) await signOut()
    } catch (e) {
      fail(e)
      void cache.invalidateQueries({ queryKey: ['account.self'] })
    } finally { lock.current = false; wait(false); show(false) }
  }
  return <Screen title={t('Brisanje naloga')} onBack={back} testID="account-close" footer={closing ?
    <Button label={t('Odjavite se')} onPress={close} loading={pending} /> :
    <Button label={t('Zatražite brisanje naloga')} variant="destructive" testID="close-request"
      disabled={!agreed} loading={pending} onPress={() => show(true)} />}>
    {closing ? <Notice kind="info" text={t('Zatražili ste brisanje naloga.')} /> : <>
      <T tone="card">{t('Pre slanja zahteva')}</T>
      <T>{t('Prvo završite aktivne dogovore. Posle slanja zahteva izgubićete pristup nalogu.')}</T>
      <T muted>{t('Ako želite kopiju svojih podataka, sačuvajte je pre brisanja.')}</T>
      <LinkButton label={t('Izvoz podataka')} onPress={() => router.push('/podesavanja/izvoz')} />
      <Check label={t('Razumem da ću izgubiti pristup nalogu.')} checked={agreed} onChange={check}
        disabled={pending} testID="close-check" />
      {blocked ? <>
        <Notice kind="warning" text={t('Imate aktivne dogovore. Završite ih pa ponovo pošaljite zahtev.')} />
        <LinkButton label={t('Dogovori')} onPress={() => router.push('/(tabs)/dogovori')} />
      </> : <Notice text={explain(t, action.error)} />}
      <LinkButton label={t('Pomoć i podrška')} onPress={() => router.push('/podrska')} />
    </>}
    <Notice text={explain(t, problem)} />
    <Sheet title={t('Potvrdite zahtev za brisanje')} visible={confirm} onClose={() => { if (!pending) show(false) }}>
      <T>{t('Zahtev se odnosi na ceo nalog i obe uloge.')}</T>
      <Button variant="destructive" label={t('Zatražite brisanje naloga')} onPress={close}
        loading={pending} testID="close-confirm" />
      <LinkButton label={t('Odustanite')} onPress={() => show(false)} disabled={pending} style={s.center} />
    </Sheet>
  </Screen>
}

const s = StyleSheet.create({
  center: { alignSelf: 'center' },
  hero: { alignSelf: 'center', paddingVertical: 18 },
})
