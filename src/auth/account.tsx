import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import type { Session } from '@supabase/supabase-js'
import { useLocale } from '@/i18n'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import type { Account, ActiveAccount, Intent } from '@/data/models'
import { commit, Failure } from '@/data/rpc'
import { useRead } from '@/data/requests'
import { Button, LinkButton, Notice, T } from '@/ui/controls'
import { Empty, Loading, Screen } from '@/ui/page'
import { Consent, emptyConsent } from './consent'
import { clearRegistration, readRegistration, sameDocuments } from './intention'
import { Changes } from './changes'

const Current = createContext<{
  account: ActiveAccount; session: Session; intent: Intent | null; consume: () => void
} | null>(null)

export function useAccount() {
  const ctx = useContext(Current)
  if (!ctx) throw new Error('Expected authenticated account')
  return ctx
}

function Activation({ account, session, onIntent }: {
  account: Account; session: Session; onIntent: (intent: Intent | null) => void
}) {
  const { t, language, setLanguage } = useLocale()
  const cache = useQueryClient()
  const [value, setValue] = useState({ ...emptyConsent, market: account.profile?.market ??
    (account.markets.some(m => m.id === 'RS') ? 'RS' : account.markets[0]?.id ?? 'RS'),
    name: account.profile?.name ?? '' })
  const [busy, wait] = useState(true)
  const [problem, setProblem] = useState<string>()
  const pending = useRef(false)
  const initialized = useRef(false)

  async function activate(details: typeof value, lang: typeof language, intent?: Intent | null) {
    if (pending.current) return
    const policy = account.markets.find(m => m.id === details.market)
    if (!policy || policy.state !== 'TRIAL' || policy.termsVersion !== 'trial.1' ||
        policy.privacyVersion !== 'trial.1' || !details.adult || !details.agreed) {
      wait(false)
      setProblem(t('Proverite važeće uslove i potvrdite da ste punoletni.'))
      return
    }
    wait(true)
    pending.current = true
    try {
      await commit('account.accept', { name: details.name, market: details.market, adult: details.adult,
        agreed: details.agreed, language: lang, termsVersion: policy.termsVersion, privacyVersion: policy.privacyVersion })
      await clearRegistration().catch(() => {})
      if (intent !== undefined) onIntent(intent)
      await cache.invalidateQueries({ queryKey: ['account.self'] })
    } catch (cause) { setProblem(explain(t, cause)) }
    finally { pending.current = false; wait(false) }
  }

  useEffect(() => {
    if (initialized.current) return
    initialized.current = true
    void readRegistration(session.user.email).then(async p => {
      if (!p || account.profile) { wait(false); return }
      setValue({ name: p.name, market: p.market, adult: true, agreed: false })
      if (!sameDocuments(p, account.markets)) { wait(false); return }
      setLanguage(p.language)
      await activate(p, p.language, p.intent)
    }).catch(() => wait(false))
  }, [])

  if (busy) return <Loading full />
  return <Screen keyboard title={t('Završite podešavanje')}
    footer={<>
      <Notice text={problem} />
      <Button label={t('Nastavite')} onPress={() => void activate(value, language)} />
      <LinkButton label={t('Odjavite se')} onPress={() => void signOut().catch(e => setProblem(explain(t, e)))} />
    </>}>
    <Consent identityOnly fixed={!!account.profile} markets={account.markets} value={value} onChange={setValue} />
    <Consent value={value} markets={account.markets} onChange={setValue} />
  </Screen>
}

export function AccountGate({ session, intent, onIntent, children }: {
  session: Session; intent: Intent | null; onIntent: (next: Intent | null) => void; children: ReactNode
}) {
  const result = useRead<Account>('account.self', {}, true, 120_000)
  const { t, setLanguage } = useLocale()
  const [problem, setProblem] = useState<string>()
  const a = result.data
  const lang = a?.profile?.language
  useEffect(() => { if (lang) setLanguage(lang) }, [lang, setLanguage])
  useEffect(() => { if (a?.ready) void clearRegistration().catch(() => {}) }, [a?.ready])
  const expired = result.error instanceof Failure && result.error.code === 'SESSION_EXPIRED'
  const logout = <LinkButton label={t('Odjavite se')} style={{ alignSelf: 'center' }}
    onPress={() => void signOut().catch(e => setProblem(explain(t, e)))} />
  if (!a || expired || a.userId !== session.user.id) {
    if (result.isPending && !result.isPaused) return <Loading full />
    return <Screen style={{ justifyContent: 'center' }}>
      <Empty title={t('Nalog nije učitan')} detail={explain(t, result.error) ?? t('Proverite vezu sa internetom.')}
        action={t('Pokušajte ponovo')} onPress={() => void result.refetch()} />
      <Notice text={problem} />{logout}
    </Screen>
  }
  if (a.profile && a.profile.status !== 'ACTIVE') return <Screen style={{ justifyContent: 'center' }}>
    <T tone="section">{a.profile.status === 'CLOSING' ? t('Zatražili ste brisanje naloga.') : t('Pristup je ograničen.')}</T>
    <Notice text={problem} />{logout}
  </Screen>
  if (!a.ready || !a.profile || !a.preferences) return <Activation session={session} account={a} onIntent={onIntent} />
  return <Current.Provider value={{ account: a as ActiveAccount, session, intent, consume: () => onIntent(null) }}>
    <Changes userId={a.userId} initialRevision={a.revision} />
    {children}
  </Current.Provider>
}
