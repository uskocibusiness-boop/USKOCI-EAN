import { useCallback, useEffect, useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { randomUUID } from 'expo-crypto'
import { Directory, FileMode, type FileHandle } from 'expo-file-system'
import { useQueryClient } from '@tanstack/react-query'
import { closureStatus, matchesEmail } from '@/data/account-action.ts'
import { backend } from '@/data/client'
import { explain } from '@/data/errors'
import type { Account } from '@/data/models'
import { commitForAccount, Failure, read } from '@/data/rpc'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, Check, Field, LinkButton, Notice, T } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { PartialExport, writeExport, type ExportFile, type ExportPage } from './archive.ts'
import { markClosing } from './closure.ts'

// This panel also works before the authenticated router is mounted. Never
// expose the regular product context to an account awaiting current terms.
type RightsProps = { userId: string; back: () => void; focused?: boolean }

function useVisit(focused: boolean) {
  const generation = useRef(0)
  useEffect(() => {
    if (!focused) return
    generation.current++
    return () => { generation.current++ }
  },[focused])
  return useCallback(() => {
    const visit = generation.current
    return () => visit % 2 === 1 && visit === generation.current
  },[])
}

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

export function ExportAction({userId,back,focused=true}: RightsProps) {
  const t = useT()
  const visit = useVisit(focused)
  const retry = useRef<string | undefined>(undefined)
  const active = useRef<AbortController | null>(null)
  const [pending, wait] = useState(false)
  const [result, show] = useState<{ kind: 'error' | 'info'; text: string }>()
  useEffect(() => {
    if (!focused) return
    const { data } = backend().auth.onAuthStateChange((event, session) => {
      if (event === 'SIGNED_OUT' || (session && session.user.id !== userId)) active.current?.abort()
    })
    return () => { data.subscription.unsubscribe(); active.current?.abort() }
  }, [userId,focused])
  async function start() {
    if (active.current) return
    const current = visit()
    const job = new AbortController()
    const { signal } = job
    active.current = job
    wait(true)
    show(undefined)
    const name = 'uskoci-' + new Date().toISOString().slice(0, 10) + '-' + randomUUID().slice(0, 8) + '.json'
    try {
      const directory = await Directory.pickDirectoryAsync()
      if (!directory || signal.aborted || !current()) return
      retry.current ??= randomUUID()
      const receipt = await commitForAccount('account.export', {
        userId, active: () => current() && !signal.aborted,
      }, retry.current, signal)
      retry.current = undefined
      if (signal.aborted || !current()) return
      await writeExport({
        signal,
        create: () => createFile(directory, name),
        page: cursor => read<ExportPage>('account.page',
          cursor === undefined ? { id: receipt.id } : { id: receipt.id, cursor }, signal),
      })
      show({ kind: 'info', text: t('Sačuvano u izabranoj fascikli · {name}', { name }) })
    } catch (error) {
      if (error instanceof Failure && !error.uncertain) retry.current = undefined
      if (error instanceof PartialExport) {
        show({ kind: 'error', text: t('Obrišite nepotpunu datoteku iz izabrane fascikle · {name}', { name }) })
      } else if (!signal.aborted && error instanceof Failure) {
        const text = error.code === 'UNAVAILABLE' ? t('Pokrenite novi izvoz podataka.') : explain(t, error)
        if (text) show({ kind: 'error', text })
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
    <T muted tone="detail">{t('Kopija sadrži podatke o prilozima, bez fotografija i glasovnih poruka.')}</T>
    <T muted tone="detail">{t('Kopija ostaje u izabranoj fascikli i posle odjave ili brisanja naloga.')}</T>
    {result && <Notice text={result.text} kind={result.kind} />}
  </Screen>
}

export function ClosureAction({userId,email:ownerEmail,back,focused=true,openExport,openAgreements,openSupport,restricted=false}:
  RightsProps & { email?:string; openExport:()=>void; openAgreements?:()=>void; openSupport?:()=>void; restricted?:boolean }) {
  const t = useT()
  const cache = useQueryClient()
  const visit = useVisit(focused)
  const [agreed, check] = useState(false)
  const [confirm, show] = useState(false)
  const [email, enter] = useState('')
  const [invalid, mark] = useState(false)
  const [phase, change] = useState<'READY' | 'CHECK' | 'CLOSING'>('READY')
  const [problem, fail] = useState<unknown>()
  const [pending, wait] = useState(false)
  const lock = useRef(false)
  const requestId = useRef<string | undefined>(undefined)
  const blocked = problem instanceof Failure && problem.code === 'ACTIVE_AGREEMENTS'
  const dismiss = useCallback(() => {
    show(false)
    enter('')
    mark(false)
  }, [])
  useEffect(() => {
    if (focused) return () => { dismiss(); check(false) }
  }, [dismiss,focused])

  async function proceed() {
    if (lock.current) return
    if (phase === 'READY') {
      if (!agreed || !confirm) return
      if (!matchesEmail(email, ownerEmail)) { mark(true); return }
    }
    const current = visit()
    let accepted = phase === 'CLOSING'
    lock.current = true
    wait(true)
    fail(undefined)
    try {
      if (phase === 'READY') {
        requestId.current ??= randomUUID()
        try {
          await commitForAccount('account.close', { userId, email, active: current }, requestId.current)
          accepted = true
        } catch (error) {
          if (error instanceof Failure && !error.uncertain) {
            requestId.current = undefined
            throw error
          }
          // A timeout may hide a successful write. Only read until the account
          // status is known. Never retry a destructive action on its own.
          change('CHECK')
        }
      }
      if (!accepted) {
        if (!current()) return
        const status = closureStatus(userId, await read<Account>('account.self'),restricted)
        if (status === 'UNKNOWN') throw new Failure('ACCOUNT_CHANGED')
        if (status === 'ACTIVE') {
          check(false)
          change('READY')
          fail(new Failure('STILL_ACTIVE'))
          return
        }
      }
      change('CLOSING')
      markClosing(cache,userId)
      const latest = await backend().auth.getSession()
      if (latest.error) throw latest.error
      if (latest.data.session?.user.id === userId) {
        // account.close already revoked every device in the same transaction.
        // AccountGate can unmount the push runtime before this request returns.
        const logout=await backend().auth.signOut({scope:'global'})
        if (logout.error) throw logout.error
      }
    } catch (error) {
      if (current()) fail(error)
    } finally {
      lock.current = false
      wait(false)
      dismiss()
    }
  }

  const action = phase === 'CLOSING' ?
    <Button label={t('Odjavite se')} onPress={proceed} loading={pending} /> :
    phase === 'CHECK' ?
      <Button label={t('Proverite status naloga')} onPress={proceed} loading={pending} testID="close-status" /> :
      <Button label={t('Zatražite brisanje naloga')} variant="destructive" testID="close-request"
        disabled={!agreed} loading={pending} onPress={() => { fail(undefined); show(true) }} />

  return <Screen title={t('Brisanje naloga')} onBack={back} testID="account-close" footer={action}>
    {phase === 'CLOSING' ? <Notice kind="info" text={t('Zatražili ste brisanje naloga.')} /> :
      phase === 'CHECK' ? <Notice kind="warning" text={t('Još nemamo potvrdu o prijemu zahteva.')} /> : <>
        <T tone="card">{t('Pre slanja zahteva')}</T>
        <T>{t('Prvo završite aktivne dogovore. Posle slanja zahteva izgubićete pristup nalogu.')}</T>
        <T muted tone="detail">{t('Ako želite kopiju svojih podataka, sačuvajte je pre brisanja.')}</T>
        <LinkButton label={t('Izvoz podataka')} onPress={openExport} />
        <Check label={t('Razumem da ću izgubiti pristup nalogu.')} checked={agreed} onChange={check}
          disabled={pending} testID="close-check" />
        {blocked && <>
          <Notice kind="warning" text={t('Imate aktivne dogovore. Završite ih pa ponovo pošaljite zahtev.')} />
          {openAgreements && <LinkButton label={t('Dogovori')} onPress={openAgreements} />}
        </>}
        {openSupport && <LinkButton label={t('Privatnost i moja prava')} onPress={openSupport} />}
      </>}
    {!blocked && <Notice text={problem instanceof Failure && problem.code === 'STILL_ACTIVE'
      ? t('Nalog je još aktivan. Pokušajte ponovo.') : explain(t, problem)} />}
    <Sheet title={t('Potvrdite zahtev za brisanje')} visible={confirm} onClose={() => { if (!pending) dismiss() }}>
      <T>{t('Zahtev se odnosi na ceo nalog i obe uloge.')}</T>
      <T muted tone="detail">{t('Podaci o dogovorima i otvorenim prigovorima mogu ostati sačuvani.')}</T>
      <Field label={t('E-pošta za prijavu')} value={email} testID="close-email"
        autoCapitalize="none" autoCorrect={false} keyboardType="email-address" autoComplete="off"
        editable={!pending} onChangeText={value => { enter(value); mark(false) }}
        error={invalid ? t('Unesite adresu e-pošte ovog naloga.') : undefined} />
      <Button variant="destructive" label={t('Zatražite brisanje naloga')} onPress={proceed}
        loading={pending} testID="close-confirm" />
      <LinkButton label={t('Odustanite')} onPress={dismiss} disabled={pending} style={s.center} />
    </Sheet>
  </Screen>
}

const s = StyleSheet.create({
  center: { alignSelf: 'center' },
  hero: { alignSelf: 'center', paddingVertical: 18 },
})
