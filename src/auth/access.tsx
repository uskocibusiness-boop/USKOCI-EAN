import { useEffect, useRef, useState } from 'react'
import { Keyboard, Linking } from 'react-native'
import { useQuery } from '@tanstack/react-query'
import { backend, build, recoveryClient } from '@/data/client'
import { confirmationCode, confirmationTarget } from './confirmation'
import { marketsForSignup } from '@/data/rpc'
import { explain } from '@/data/errors'
import { useLocale } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, Field, LinkButton, Notice, T } from '@/ui/controls'
import { Loading, Screen, useBack } from '@/ui/page'
import { type } from '@/ui/theme'
import { Consent, emptyConsent, LanguageSheet, type ConsentValue } from './consent'
import { clearRegistration, readRegistration, saveRegistration } from './registration'
import { canAccept, currentRef, noticeProof, sameProof } from './document-policy'
import { fetchDocuments } from './document-service'
import { Welcome } from './welcome'

type Step = 'welcome' | 'signup' | 'login' | 'confirm' | 'forgot' | 'recover' | 'reset'
const validEmail = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

export function Access() {
  const { language, t } = useLocale()
  const [step, setStep] = useState<Step>('welcome')
  const [registration, setRegistration] = useState<ConsentValue>(emptyConsent)
  const [showLanguage, pickLanguage] = useState(false)
  const [address, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [token, code] = useState('')
  const [error, setError] = useState<string>()
  const [info, setInfo] = useState<string>()
  const [unconfirmed, setUnconfirmed] = useState(false)
  const [pending, setPending] = useState(false)
  const [retryIn, setRetryIn] = useState(0)
  const busy = useRef(false)
  const recovery = useRef<ReturnType<typeof recoveryClient> | null>(null)
  const touched = useRef(false)
  const email = address.trim().toLowerCase()
  const emailRedirectTo = confirmationTarget(build.target)
  const processed = useRef<string | undefined>(undefined)
  const signup = step === 'signup'
  const login = step === 'login'
  const verifying = step === 'confirm' || step === 'recover'
  const reset = step === 'reset'
  const marketList = useQuery({
    queryKey: ['markets'], queryFn: ({ signal }) => marketsForSignup(signal),
    enabled: signup, staleTime: 300_000, retry: 1,
  })

  function go(next: Step) {
    Keyboard.dismiss()
    touched.current = true
    setStep(next)
    code('')
    setPassword('')
    setUnconfirmed(false)
    setError(undefined)
    setInfo(undefined)
  }

  useEffect(() => {
    let live = true
    void readRegistration().then(stored => {
      if (!live || touched.current || !stored) return
      setRegistration(stored)
      setEmail(stored.email)
      setStep('confirm')
    }).catch(() => {})
    return () => { live = false }
  }, [])

  useEffect(() => {
    if (step !== 'confirm' || pending) return
    let live = true
    function accept(url: string | null | undefined) {
      const value = url && confirmationCode(url, build.target)
      if (!live || !value || busy.current || processed.current === value) return
      processed.current = value
      void once(async () => {
        const api = backend().auth
        const existing = await api.getSession()
        if (existing.error || existing.data.session) return
        // The verifier stays in device-only storage. An intent never supplies a session.
        const result = await api.exchangeCodeForSession(value)
        if (result.error || !result.data.session) {
          setInfo(t('Ako ste već potvrdili adresu, prijavite se lozinkom. U suprotnom zatražite novu poruku.'))
        }
      })
    }
    const handler = Linking.addEventListener('url', event => accept(event.url))
    void Linking.getInitialURL().then(accept).catch(() => {})
    return () => { live = false; handler.remove() }
  }, [step, pending, t])

  useEffect(() => {
    if (retryIn < 1 || !verifying) return
    const tick = setTimeout(() => setRetryIn(v => v - 1), 1000)
    return () => clearTimeout(tick)
  }, [retryIn, verifying])

  function back() {
    if (busy.current) return
    if (step === 'confirm') {
      void clearRegistration().catch(() => {})
      go('login')
    } else if (step === 'forgot') go('login')
    else if (step === 'recover') go('forgot')
    else if (step === 'reset') {
      void recovery.current?.auth.signOut({ scope: 'local' })
      recovery.current = null
      go('login')
    } else {
      go('welcome')
    }
  }
  useBack(step !== 'welcome' ? back : undefined)

  function openSignup() {
    setRegistration(emptyConsent)
    go('signup')
  }

  async function once(action: () => Promise<void>) {
    if (busy.current) return
    busy.current = true
    setPending(true)
    setError(undefined)
    setInfo(undefined)
    try { await action() }
    catch (err) { setError(explain(t, err)) }
    finally { busy.current = false; setPending(false) }
  }

  function resend(isRecovery: boolean) {
    void once(async () => {
      if (!validEmail.test(email)) { setError(t('Proverite adresu e-pošte.')); return }
      const result = isRecovery
        ? await backend().auth.resetPasswordForEmail(email)
        : await backend().auth.resend({ type: 'signup', email, options: { emailRedirectTo } })
      if (result.error) throw result.error
      go(isRecovery ? 'recover' : 'confirm')
      setRetryIn(45)
      setInfo(t('Proverite i fasciklu sa neželjenom poštom.'))
    })
  }

  function submit() {
    Keyboard.dismiss()
    if (step === 'forgot') return resend(true)
    void once(async () => {
      if (!validEmail.test(email)) { setError(t('Proverite adresu e-pošte.')); return }
      if (verifying) {
        if (!/^\d{6}$/.test(token)) { setError(t('Unesite šest cifara iz poruke.')); return }
        if (step === 'recover') {
          const client = recovery.current ??= recoveryClient()
          const response = await client.auth.verifyOtp({ email, token, type: 'recovery' })
          if (response.error) throw response.error
          if (!response.data.session) { setError(t('Zatražite novi kod za oporavak.')); return }
          go('reset')
          return
        }
        const result = await backend().auth.verifyOtp({ email, token, type: 'signup' })
        if (result.error) throw result.error
        if (!result.data.session) go('login')
        return
      }
      if (!password || (!login && password.length < 10)) {
        setError(login ? t('Upišite lozinku.') : t('Lozinka mora imati najmanje 10 znakova.'))
        return
      }
      if (reset) {
        const client = recovery.current
        if (!client) { go('forgot'); return }
        const saved = await client.auth.updateUser({ password })
        if (saved.error) throw saved.error
        const signedOut = await client.auth.signOut({ scope: 'global' })
        recovery.current = null
        go('login')
        setInfo(signedOut.error ? t('Lozinka je promenjena. Posle prijave proverite aktivne sesije.') :
          t('Lozinka je promenjena. Prijavite se novom lozinkom.'))
        return
      }
      if (login) {
        const result = await backend().auth.signInWithPassword({ email, password })
        if (result.error?.code === 'email_not_confirmed') setUnconfirmed(true)
        if (result.error) throw result.error
        return
      }
      const { name, adult, agreed, market } = registration
      const policy = marketList.data?.find(it => it.id === market)
      if (name.trim().length < 2 || /[0-9@:/<>{}#]/.test(name)) {
        setError(t('Upišite ime od 2 do 60 znakova, bez brojeva i adrese.')); return
      }
      if (!policy || !canAccept(policy,language,registration.proof)) {
        setError(t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')); return
      }
      if (!adult || !agreed) { setError(t('Pročitajte uslove i potvrdite da ste punoletni.')); return }
      const current = currentRef(policy,language)
      if (current) {
        try {
          const pair = await fetchDocuments(current)
          if (!sameProof(registration.proof,noticeProof(current,pair))) throw new Error()
        } catch {
          setRegistration(value => ({ ...value,agreed:false }))
          void marketList.refetch()
          setError(t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.'))
          return
        }
      }
      await saveRegistration({ name: name.trim(), market, adult, agreed, email, language, at: Date.now(),
        termsVersion: policy.termsVersion, privacyVersion: policy.privacyVersion, proof:registration.proof })
      const result = await backend().auth.signUp({ email, password, options: { emailRedirectTo, data: { language } } })
      if (result.error) {
        if (result.error.status && result.error.status < 500) await clearRegistration()
        throw result.error
      }
      if (!result.data.session) {
        go('confirm')
        setRetryIn(45)
      }
    })
  }

  if (step === 'welcome') return <>
    <Welcome signIn={() => go('login')} signUp={openSignup} languagePicker={() => pickLanguage(true)} />
    <LanguageSheet visible={showLanguage} onClose={() => pickLanguage(false)} />
  </>

  const title = signup ? t('Napravite nalog') : login ? t('Prijavite se') :
    reset ? t('Nova lozinka') : step === 'confirm' ? t('Potvrdite adresu') : t('Oporavak lozinke')
  const action = step === 'forgot' ? t('Pošaljite kod') : verifying ? t('Potvrdite kod') :
    reset ? t('Sačuvajte lozinku') : title
  return <Screen key={step} testID={step} keyboard title={title} onBack={back}
    footer={<>
      <Notice text={error} />
      <Button label={action} onPress={submit} loading={pending} testID="access-submit"
        disabled={signup && !marketList.data?.length} />
      {(signup || login) && <LinkButton style={{ alignSelf: 'center' }}
        textStyle={{ fontSize: 14 }} label={login ? t('Napravite nalog') : t('Već imate nalog? Prijavite se')}
        disabled={pending} onPress={() => login ? openSignup() : go('login')} />}
    </>}>
    {step === 'forgot' && <T muted>{t('Poslaćemo vam kod na adresu koju koristite za USKOČI.')}</T>}
    {verifying && <>
      <Art name="symbol" size={62} />
      {step === 'confirm' ? <>
        <T>{t('Otvorite poruku na adresi {email} i dodirnite dugme za potvrdu.', { email })}</T>
        <T muted>{t('Možete i da unesete kod iz iste poruke u roku od 10 minuta.')}</T>
      </> : <T>{t('Unesite kod koji smo poslali na {email}. Važi 10 minuta.', { email })}</T>}
      <Field testID="access-code" label={t('Kod iz poruke')} value={token} onChangeText={v => code(v.replace(/\D/g, '').slice(0, 6))}
        keyboardType="number-pad" autoComplete="one-time-code" maxLength={6} autoFocus={step === 'recover'} returnKeyType="done"
        style={{ ...type.section, letterSpacing: 8, textAlign: 'center' }} onSubmitEditing={submit} />
      <LinkButton testID="resend" disabled={pending || retryIn > 0} label={retryIn > 0 ?
        t('Novi kod za {n} s', { n: retryIn }) : t('Pošaljite ponovo')} onPress={() => resend(step === 'recover')} />
      <LinkButton label={step === 'confirm' ? t('Već ste potvrdili adresu? Prijavite se') : t('Vratite se na prijavu')}
        disabled={pending} onPress={() => {
        go('login')
      }} />
    </>}
    {signup && (marketList.isPending ? <Loading /> : marketList.isError ?
      <LinkButton label={t('Pokušajte ponovo')} onPress={() => void marketList.refetch()} /> :
      <Consent identityOnly locked={pending} value={registration} onChange={setRegistration} markets={marketList.data ?? []} />)}
    {!verifying && !reset && <Field label={t('E-pošta')} testID="email" value={address}
      autoComplete="email" keyboardType="email-address" autoCorrect={false} autoCapitalize="none"
      editable={!pending} onChangeText={value => { setEmail(value); setUnconfirmed(false) }}
      maxLength={254} returnKeyType={step === 'forgot' ? 'send' : 'next'}
      onSubmitEditing={step === 'forgot' ? submit : undefined} />}
    {(signup || login || reset) && <Field testID="password" label={reset ? t('Nova lozinka') : t('Lozinka')}
      value={password} secret autoCapitalize="none" autoCorrect={false} editable={!pending}
      maxLength={128} autoComplete={login ? 'current-password' : 'new-password'}
      onChangeText={setPassword} returnKeyType="done" onSubmitEditing={login || reset ? submit : undefined}
      hint={login ? undefined : t('Najmanje 10 znakova.')} />}
    {login && <LinkButton disabled={pending} label={t('Zaboravili ste lozinku?')} onPress={() => go('forgot')} />}
    {unconfirmed && <LinkButton label={t('Pošaljite kod za potvrdu')} disabled={pending} onPress={() => resend(false)} />}
    {signup && <Consent locked={pending} value={registration} onChange={setRegistration} markets={marketList.data ?? []} />}
    <Notice kind="info" text={info} />
  </Screen>
}
