import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { AppState, View } from 'react-native'
import { onlineManager, useQueryClient } from '@tanstack/react-query'
import type { Session } from '@supabase/supabase-js'
import { useLocale } from '@/i18n'
import { signOut } from '@/data/client'
import { emailRegistrationSession } from '@/data/session-identity'
import { forgetAccountInterviews } from '@/interview/journal'
import { explain } from '@/data/errors'
import type { Account, ActiveAccount } from '@/data/models'
import { commit, Failure } from '@/data/rpc'
import { useRead } from '@/data/requests'
import { Button, LinkButton, Notice, T } from '@/ui/controls'
import { Empty, Loading, Screen, useBack } from '@/ui/page'
import { ClosureAction, ExportAction } from '@/account/rights-actions'
import { displayName } from '@/account/logic'
import { Consent, emptyConsent, LanguageSheet, PrivacyContact, type ConsentValue } from './consent'
import { acceptance, clearChoice } from './document-policy'
import { useConsentDocuments, verifyChoice } from './document-service'
import { clearAfterActivation, clearRegistration, readRegistration, sameDocuments } from './registration'
import { Changes } from './changes'
import { AccessHelp } from './access-help'

const Current = createContext<{
  account: ActiveAccount; session: Session
} | null>(null)

export function useAccount() {
  const ctx = useContext(Current)
  if (!ctx) throw new Error('Expected authenticated account')
  return ctx
}

type Rights = 'export' | 'close'

function RightsLinks({ open }: { open: (next: Rights) => void }) {
  const t = useLocale().t
  return <View style={{ flexDirection:'row',flexWrap:'wrap',columnGap:24 }}>
    <LinkButton label={t('Izvoz podataka')} onPress={() => open('export')} testID="renew-export" />
    <LinkButton label={t('Brisanje naloga')} onPress={() => open('close')} testID="renew-close" />
  </View>
}

function Activation({ account, session, open }: {
  account: Account; session: Session; open: (next: Rights) => void
}) {
  const { t, language } = useLocale()
  const cache = useQueryClient()
  const [value, setValue] = useState<ConsentValue>({ ...emptyConsent, market: account.profile?.market ??
    (account.markets.some(m => m.id === 'RS') ? 'RS' : account.markets[0]?.id ?? 'RS'),
    name: account.profile?.name ?? '' })
  const [busy, wait] = useState(!account.profile)
  const [problem, setProblem] = useState<string>()
  const pending = useRef(false)
  const initialized = useRef(false)
  const mounted=useRef(true)
  const selected=account.markets.find(m=>m.id===value.market)
  const documents=useConsentDocuments(value,busy && !value.agreed ? undefined : selected)
  useEffect(()=>{
    mounted.current=true
    return ()=>{mounted.current=false}
  },[])

  async function activate(details: typeof value, lang: typeof language) {
    if (pending.current) return
    const name = account.profile?.name ?? displayName(details.name)
    if (!name) {
      wait(false)
      setProblem(t('Upišite ime od 2 do 60 znakova, bez brojeva i adrese.'))
      return
    }
    const policy = account.markets.find(m => m.id === details.market)
    const accepted = acceptance({...details,name},lang,policy)
    if (!accepted || !policy) {
      wait(false)
      setProblem(t('Proverite važeće uslove i potvrdite da ste punoletni.'))
      return
    }
    wait(true)
    pending.current = true
    try {
      const verified=await verifyChoice(cache,details,policy,lang).catch(()=>undefined)
      if (!mounted.current) return
      if (!verified) {
        setValue(clearChoice)
        setProblem(verified===false?t('Proverite važeće uslove i potvrdite da ste punoletni.'):
          t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.'))
        await clearRegistration().catch(()=>{})
        return
      }
      await commit('account.accept',accepted)
      await clearRegistration().catch(() => {})
      await cache.invalidateQueries({ queryKey: ['account.self'] })
    } catch (cause) {
      if (cause instanceof Failure && ['CONSENT_REQUIRED','MARKET_CLOSED','ACCOUNT_CHANGED'].includes(cause.code)) {
        setValue(clearChoice)
        void clearRegistration().catch(()=>{})
        void cache.invalidateQueries({ queryKey:['account.self'] })
        void cache.invalidateQueries({ queryKey:['legal.documents'] })
      }
      setProblem(explain(t, cause))
    }
    finally { pending.current = false; wait(false) }
  }

  useEffect(() => {
    if (initialized.current) return
    initialized.current = true
    if (account.profile) return
    if (!session.user.email?.trim() || !emailRegistrationSession(session)) { wait(false); return }
    void readRegistration(session.user.email).then(async p => {
      if (!mounted.current) return
      if (!p) { wait(false); return }
      setValue({ name: p.name, market: p.market, adult: true, agreed: false })
      if (!sameDocuments(p,account.markets,language)) {
        void clearRegistration().catch(()=>{})
        wait(false)
        return
      }
      await activate(p, p.language)
    }).catch(() => wait(false))
  }, [])

  if (busy) return <Loading full />
  return <Screen keyboard title={account.profile ? t('Važeći uslovi') : t('Završite podešavanje')}
    footer={<>
      <Notice text={problem} />
      <Button label={t('Nastavite')} disabled={!value.adult || !documents.agreed}
        onPress={() => void activate(value, language)} />
      <LinkButton danger label={t('Odjavite se')} onPress={() => void signOut().catch(e => setProblem(explain(t, e)))} />
    </>}>
    <Consent identityOnly fixed={!!account.profile} markets={account.markets} value={value} onChange={setValue} />
    <Consent value={value} markets={account.markets} onChange={setValue} documents={documents} />
    {account.profile ? <RightsLinks open={open} /> : value.market === 'RS' && <PrivacyContact />}
    {(!account.profile || !!problem || !selected || documents.docs.isError || documents.preview.isError) && <AccessHelp />}
  </Screen>
}

function Limited({ account, session }: { account: Account; session: Session }) {
  const { t } = useLocale()
  const cache = useQueryClient()
  const [mode,open] = useState<Rights>()
  const [languages,show] = useState(false)
  const [problem,fail] = useState<string>()
  const close = () => open(undefined)
  useBack(mode ? close : undefined)
  const profile = account.profile
  if (profile && mode === 'export') return <ExportAction userId={account.userId} back={close} />
  if (profile && mode === 'close') return <ClosureAction restricted userId={account.userId} email={session.user.email}
    back={close} openExport={() => open('export')} />
  if (profile && (profile.status === 'SUSPENDED' || !account.markets.some(m => m.id === profile.market))) {
    return <Screen title={t('Nalog')}>
      <T tone="section">{profile.status === 'SUSPENDED' ? t('Pristup je ograničen.') :
        t('Usluga još nije dostupna za izabranu zemlju.')}</T>
      <RightsLinks open={open} />
      <LinkButton label={t('Jezik aplikacije')} onPress={() => show(true)} />
      <LinkButton label={t('Pokušajte ponovo')}
        onPress={() => { void cache.invalidateQueries({ queryKey:['account.self'] }) }} />
      <AccessHelp />
      <Notice text={problem} />
      <LinkButton danger label={t('Odjavite se')} onPress={() => void signOut().catch(e => fail(explain(t,e)))} />
      <LanguageSheet visible={languages} onClose={() => show(false)} />
    </Screen>
  }
  return <Activation account={account} session={session} open={open} />
}

export function useDelayedStart(start:number, active:boolean) {
  const [late,setLate] = useState(false)
  useEffect(() => {
    if (!active) return
    const remaining = Math.min(8_000, Math.max(0, start + 8_000 - Date.now()))
    const timer = setTimeout(() => setLate(true), remaining)
    return () => clearTimeout(timer)
  }, [active,start])
  return late || Date.now() - start >= 8_000
}

export function AccountGate({ session, children, start }: {
  session: Session; children: ReactNode; start: number
}) {
  const result = useRead<Account>('account.self', {}, true, 120_000)
  const cache = useQueryClient()
  const { t, setLanguage } = useLocale()
  const [problem, setProblem] = useState<string>()
  const a = result.data
  const late = useDelayedStart(start, !a && result.isPending)
  const lang = a?.profile?.language
  const status = a?.profile?.status
  useEffect(() => {
    if (a?.userId === session.user.id && (status === 'CLOSING' || status === 'REMOVED')) {
      void forgetAccountInterviews(a.userId).catch(()=>{})
    }
  }, [a?.userId, session.user.id, status])
  useEffect(() => {
    const refresh = () => { void cache.invalidateQueries({ queryKey:['account.self'] },{cancelRefetch:false}) }
    const app = AppState.addEventListener('change',status => { if (status === 'active') refresh() })
    const watch = cache.getQueryCache().subscribe(event => {
      if (event.type !== 'updated' || event.action.type !== 'error' || event.query.queryKey[0] === 'account.self') return
      const error = event.action.error
      if (error instanceof Failure && error.code === 'ACCOUNT_REQUIRED') refresh()
    })
    return () => { app.remove(); watch() }
  },[cache])
  useEffect(() => { if (lang) setLanguage(lang) }, [lang, setLanguage])
  useEffect(() => {
    void clearAfterActivation(session.user.id, a?.userId, a?.profile?.id).catch(() => {})
  }, [session.user.id, a?.userId, a?.profile?.id])
  const expired = result.error instanceof Failure && result.error.code === 'SESSION_EXPIRED'
  const logout = <LinkButton danger label={t('Odjavite se')} style={{ alignSelf: 'center' }}
    onPress={() => void signOut().catch(e => setProblem(explain(t, e)))} />
  if (!a || expired || a.userId !== session.user.id) {
    if (result.isPending && !result.isPaused) {
      return <Loading full detail={late ? t('Otvaramo aplikaciju…') : undefined} />
    }
    // A gateway or pool timeout alone says nothing about the device's connection.
    const interrupted = result.isPaused || (result.error instanceof Failure && result.error.code==='NETWORK')
    const detail = expired ? explain(t, result.error)
      : interrupted && !onlineManager.isOnline() ? t('Proverite vezu sa internetom.') : undefined
    return <Screen style={{ justifyContent: 'center' }}>
      <Empty title={t('Nalog nije učitan')} detail={detail}
        action={t('Pokušajte ponovo')} onPress={() => void result.refetch()} />
      <AccessHelp />
      <Notice text={problem} />{logout}
    </Screen>
  }
  if (a.profile && (a.profile.status === 'CLOSING' || a.profile.status === 'REMOVED')) return <Screen style={{ justifyContent: 'center' }}>
    <T tone="section">{a.profile.status === 'CLOSING' ? t('Zatražili ste brisanje naloga.') : t('Pristup je ograničen.')}</T>
    <Notice text={problem} />{logout}
  </Screen>
  if (!a.ready || !a.profile || !a.preferences || a.profile.status !== 'ACTIVE') {
    return <Limited key={a.userId} session={session} account={a} />
  }
  return <Current.Provider value={{ account: a as ActiveAccount, session }}>
    <Changes userId={a.userId} initialRevision={a.revision} />
    {children}
  </Current.Provider>
}
