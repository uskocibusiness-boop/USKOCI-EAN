import { useCallback, useEffect, useRef, useState, type ReactElement } from 'react'
import { StyleSheet, View } from 'react-native'
import { randomUUID } from 'expo-crypto'
import { Directory, FileMode, type FileHandle } from 'expo-file-system'
import { useQueryClient } from '@tanstack/react-query'
import { closureStatus, matchesEmail, type UnfinishedSetup } from '@/data/account-action.ts'
import { backend } from '@/data/client'
import { explain } from '@/data/errors'
import type { Account } from '@/data/models'
import { commitForAccount, Failure, read } from '@/data/rpc'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, Check, Field, LinkButton, Notice, T } from '@/ui/controls'
import { Screen, Sheet } from '@/ui/page'
import { exportScope, sameExportSession, PartialExport, writeExport, type ExportFile, type ExportPage, type ExportScope } from './archive.ts'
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
  const scope = useRef<ExportScope | undefined>(undefined)
  const interrupted = useRef<(ExportScope & {id:string}) | undefined>(undefined)
  const ownerVisit = useRef(0)
  const active = useRef<AbortController | null>(null)
  const [pending, wait] = useState(false)
  const [result, show] = useState<{ kind: 'error' | 'info'; text: string }>()
  useEffect(() => {
    if (!focused) return
    const reset = () => {
      ownerVisit.current++
      active.current?.abort()
      retry.current = undefined
      scope.current = undefined
      if (!active.current) show(undefined)
      interrupted.current = undefined
    }
    const { data } = backend().auth.onAuthStateChange((event, session) => {
      if (event === 'SIGNED_OUT' || !session || session.user.id !== userId) return reset()
      const next = exportScope(session)
      if (scope.current && !sameExportSession(scope.current,next)) reset()
      scope.current = next
    })
    return () => { data.subscription.unsubscribe(); reset() }
  }, [userId,focused])
  async function start() {
    if (active.current || !focused) return
    const visible = visit()
    const started = ownerVisit.current
    const current = () => visible() && started === ownerVisit.current
    const job = new AbortController()
    const { signal } = job
    active.current = job
    wait(true)
    let name = ''
    let snapshot:typeof interrupted.current
    try {
      const directory = await Directory.pickDirectoryAsync()
      if (!directory || signal.aborted || !current()) return
      show(undefined)
      name = 'uskoci-' + new Date().toISOString().slice(0, 10) + '-' + randomUUID().slice(0, 8) + '.json'
      // A retry is always a new file, from page one, after a fresh choice
      // of folder. Never retain a URI, bytes or credentials for recovery.
      const previous = interrupted.current
      interrupted.current = undefined
      let id:string
      if (previous) {
        const {data,error} = await backend().auth.getSession()
        if (signal.aborted || !current()) return
        if (error || !data.session) throw new Failure('SESSION_EXPIRED')
        if (previous.until<=Date.now()) throw new Failure('UNAVAILABLE')
        if (!sameExportSession(previous,exportScope(data.session))) throw new Failure('ACCOUNT_CHANGED')
        snapshot = previous
        id = previous.id
      } else {
        const owner = scope.current
        retry.current ??= randomUUID()
        const receipt = await commitForAccount('account.export', {
          userId, active: () => current() && !signal.aborted,
        }, retry.current, signal)
        retry.current = undefined
        id = receipt.id
        if (owner && sameExportSession(owner,scope.current)) snapshot = {...owner,id}
      }
      if (signal.aborted || !current()) return
      await writeExport({
        signal,
        create: () => createFile(directory, name),
        page: cursor => read<ExportPage>('account.page',
          cursor === undefined ? { id } : { id, cursor }, signal),
      })
      if (current()) show({ kind: 'info', text: t('Sačuvano u izabranoj fascikli · {name}', { name }) })
    } catch (error) {
      if (!current()) return
      if (error instanceof Failure && !error.uncertain) retry.current = undefined
      if (error instanceof PartialExport) {
        show({ kind: 'error', text: t('Obrišite nepotpunu datoteku iz izabrane fascikle · {name}', { name }) })
      } else if (!signal.aborted && error instanceof Failure) {
        if (error.code==='NETWORK' && snapshot && snapshot.until>Date.now() && sameExportSession(snapshot,scope.current)) {
          interrupted.current=snapshot
          show({kind:'error',text:t('Veza je prekinuta. Ponovo izaberite fasciklu da sačuvate istu kopiju.')})
          return
        }
        const text = error.code === 'UNAVAILABLE' ? t('Pokrenite novi izvoz podataka.') :
          error.code === 'TOO_FAST' ? t('Možete pokrenuti tri izvoza za deset minuta. Pokušajte kasnije.') : explain(t, error)
        if (text) show({ kind: 'error', text })
      } else if (!signal.aborted && !(error && typeof error === 'object' && 'code' in error &&
        (error.code === 'ERR_PICKER_CANCELLED' || error.code === 'ERR_FILE_PICKING_CANCELLED'))) {
        show({ kind: 'error', text: t('Izvoz nije uspeo. Proverite vezu i pristup fascikli pa pokušajte ponovo.') })
      }
    } finally {
      active.current = null
      if (!current()) show(undefined)
      wait(false)
    }
  }
  return <Screen key={result ? 'result' : 'export'} title={t('Izvoz podataka')} onBack={pending ? () => active.current?.abort() : back}
    testID="account-export" scrollFooterOnShortScreen footer={<>
      <Button label={t('Sačuvajte kopiju')} onPress={start} loading={pending} testID="export-start" />
      {pending && <LinkButton label={t('Prekinite izvoz')} onPress={() => active.current?.abort()} style={s.center} />}
    </>}>
    {result ? <Notice text={result.text} kind={result.kind} /> :
      <View style={s.hero}><Art name="exportData" size={100} /></View>}
    <View style={s.exportText}>
      <T tone="section" style={s.centerText}>{t('Vaši podaci u JSON datoteci')}</T>
      <T style={s.centerText}>{t('Kopija sadrži podatke o prilozima, bez fotografija i glasovnih poruka.')}</T>
      <T muted tone="detail" style={s.centerText}>{t('Izaberite privatnu fasciklu. Kopija ostaje u njoj i posle odjave ili brisanja naloga.')}</T>
    </View>
  </Screen>
}

export function ClosureAction({userId,email:ownerEmail,back,focused=true,openExport,openAgreements,openSupport,
  restricted=false,blockedContact,unfinished,retrySetup}: RightsProps & {
  email?:string; openExport?:()=>void; openAgreements?:()=>void; openSupport?:()=>void; unfinished?:UnfinishedSetup
  restricted?:boolean; blockedContact?:ReactElement; retrySetup?:()=>void
}) {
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
  const contact = restricted ? blockedContact : undefined
  const uncertain = phase === 'CHECK' && problem instanceof Failure && problem.code === 'NETWORK'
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
      if (retrySetup || !agreed || !confirm) return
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
          await commitForAccount('account.close', { userId, email, active: current, unfinished }, requestId.current)
          accepted = true
        } catch (error) {
          if (error instanceof Failure && !error.uncertain) {
            requestId.current = undefined
            check(false)
            throw error
          }
          // A timeout may hide a successful write. Only read until the account
          // status is known. Never retry a destructive action on its own.
          change('CHECK')
        }
      }
      if (!accepted) {
        if (!current()) return
        const status = closureStatus(userId, await read<Account>('account.self'),restricted,!!unfinished)
        if (status === 'UNKNOWN') throw new Failure('ACCOUNT_CHANGED')
        if (status === 'ACTIVE' || status === 'UNFINISHED') {
          check(false)
          change('READY')
          fail(new Failure('STILL_ACTIVE'))
          return
        }
      }
      change('CLOSING')
      markClosing(cache,userId,!!unfinished)
      const latest = await backend().auth.getSession()
      if (latest.error) throw latest.error
      if (latest.data.session?.user.id === userId) {
        // account.close already revoked every device in the same transaction.
        // AccountGate can unmount the push runtime before this request returns.
        const logout=await backend().auth.signOut({scope:'global'})
        if (logout.error) throw logout.error
      }
    } catch (error) {
      if (current() && unfinished && error instanceof Failure && error.code==='ACCOUNT_CHANGED') {
        change('CHECK')
        void cache.invalidateQueries({queryKey:['account.self']})
      }
      if (current()) fail(error)
    } finally {
      lock.current = false
      wait(false)
      dismiss()
    }
  }

  // Keep in-progress status checks available. A cached null profile cannot authorize a new write.
  if (retrySetup && phase==='READY' && !pending) return <Screen title={t('Brisanje naloga')} onBack={back} testID="account-close">
    <Button testID="close-refresh" label={t('Proverite status naloga')} onPress={retrySetup} />
  </Screen>

  const action = phase === 'CLOSING' ?
    <Button variant="destructive" label={t('Odjavite se')} onPress={proceed} loading={pending} /> :
    phase === 'CHECK' ?
      <Button label={t('Proverite status naloga')} onPress={proceed} loading={pending} testID="close-status" /> :
      <Button label={t('Zatražite brisanje naloga')} variant="destructive" testID="close-request"
        disabled={!agreed} loading={pending} onPress={() => { fail(undefined); show(true) }} />

  return <Screen key={problem ? 'problem' : phase} title={t('Brisanje naloga')} onBack={back} testID="account-close" scrollFooterOnShortScreen footer={action}>
    {!blocked && !uncertain && <Notice text={problem instanceof Failure && problem.code === 'STILL_ACTIVE'
      ? (unfinished ? t('Još nemamo potvrdu o prijemu zahteva.') : t('Nalog je još aktivan. Pokušajte ponovo.'))
      : explain(t, problem)} />}
    {phase === 'CLOSING' ? <Notice kind="info" text={t('Zatražili ste brisanje naloga.')} /> :
      phase === 'CHECK' ? <Notice kind="warning" text={t('Još nemamo potvrdu o prijemu zahteva.')} /> : <>
        {unfinished ? <T>{t('Ne morate da završite prijavu. Gubite pristup čim primimo zahtev za brisanje. Obrada može potrajati.')}</T> : blocked ? <>
          <Notice kind="warning" text={contact ? t('Imate aktivne dogovore. Brisanje naloga nije pokrenuto.') :
            t('Imate aktivne dogovore. Završite ih pa ponovo pošaljite zahtev.')} />
          {contact}
          {openAgreements && <LinkButton label={t('Dogovori')} onPress={openAgreements} />}
        </> : <>
          <T tone="card">{t('Pre slanja zahteva')}</T>
          <T>{t('Završite aktivne dogovore. Gubite pristup čim primimo zahtev za brisanje. Obrada može potrajati.')}</T>
        </>}
        {!unfinished && openExport && <>
          <T muted tone="detail">{t('Ako želite kopiju svojih podataka, sačuvajte je pre slanja zahteva.')}</T>
          <LinkButton label={t('Izvoz podataka')} onPress={openExport} />
        </>}
        <Check label={t('Razumem da ću izgubiti pristup nalogu.')} checked={agreed} onChange={check}
          disabled={pending} testID="close-check" />
        {openSupport && <LinkButton label={t('Privatnost i moja prava')} onPress={openSupport} />}
      </>}
    <Sheet keyboard title={t('Potvrdite zahtev za brisanje')} visible={confirm && phase==='READY'} onClose={() => { if (!pending) dismiss() }}>
      {unfinished ? <T>{t('Zahtev se odnosi na nalog sa ovom adresom e-pošte.')}</T> : <>
        <T>{t('Zahtev se odnosi na ceo nalog i obe uloge.')}</T>
        <T muted tone="detail">{t('Podaci o dogovorima i otvorenim prigovorima mogu ostati sačuvani.')}</T>
      </>}
      {restricted && !!ownerEmail?.trim() &&
        <T selectable textBreakStrategy="simple" testID="close-account-email">{ownerEmail}</T>}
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
  hero: { alignSelf: 'center', paddingTop: 30, paddingBottom: 6 },
  exportText: { width:'100%', alignSelf:'center', maxWidth:450, gap:16 },
  centerText: { textAlign:'center' },
})
