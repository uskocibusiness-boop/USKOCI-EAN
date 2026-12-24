import { useEffect, useRef, useState, type ComponentRef } from 'react'
import { Keyboard, Linking, Platform, ScrollView, StyleSheet, TextInput, useWindowDimensions, View } from 'react-native'
import Animated, { Easing, FadeIn, useReducedMotion } from 'react-native-reanimated'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { backend, build, recoveryClient } from '@/data/client'
import { confirmationCode, confirmationTarget, exchangeConfirmation, providerRejected } from './confirmation'
import { marketsForSignup } from '@/data/rpc'
import { explain } from '@/data/errors'
import { displayName } from '@/account/logic'
import { useLocale } from '@/i18n'
import { entryLayout } from '@/entry/layout'
import { Button, Field, LinkButton, Notice, T } from '@/ui/controls'
import { Loading, Screen, useBack } from '@/ui/page'
import { type } from '@/ui/theme'
import { Consent, emptyConsent, type ConsentValue } from './consent'
import { clearRegistration, readConfirmation, rememberResend, saveRegistration } from './registration'
import { createRecovery } from './recovery'
import { clearChoice } from './document-policy'
import { useConsentDocuments, verifyChoice } from './document-service'
import { AccessHeader, AccessTitle, ProviderButtons, Welcome } from './welcome'
import { AccessHelp } from './access-help'

type Step = 'welcome' | 'signup' | 'login' | 'confirm' | 'forgot' | 'recover' | 'reset'
const validEmail = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const appear = FadeIn.duration(155).withInitialValues({opacity:.68}).easing(Easing.out(Easing.cubic))
// Match the Auth email send interval. Code expiry is independent.
const resendSeconds = 60

// The mail app can suspend the JS timer. Recalculate from the send time on
// each tick without re-rendering the entire form while the user types.
function Resend({sentAt, pending, onPress}: {sentAt: number; pending: boolean; onPress: () => void}) {
  const { t } = useLocale()
  const [now, setNow] = useState(Date.now)
  const seconds = Math.max(0, Math.min(resendSeconds, Math.ceil((sentAt + resendSeconds * 1000 - now) / 1000)))
  useEffect(() => {
    if (!seconds) return
    const timer = setTimeout(() => setNow(Date.now()), 1000)
    return () => clearTimeout(timer)
  }, [seconds, now])
  return <LinkButton testID="resend" disabled={pending || seconds > 0}
    label={seconds ? t('Novi kod za {n} s', { n: seconds }) : t('Pošaljite ponovo')} onPress={onPress} />
}

export function Access() {
  const { language, t } = useLocale()
  const cache=useQueryClient()
  const reduced = useReducedMotion()
  const { width, height, fontScale } = useWindowDimensions()
  const { margin, compact, dockSignup } = entryLayout(width,height,fontScale)
  const [step, setStep] = useState<Step>('welcome')
  const [registration, setRegistration] = useState<ConsentValue>(emptyConsent)
  const emailField = useRef<ComponentRef<typeof TextInput>>(null)
  const [providerBusy, setProviderBusy] = useState(false)
  const [address, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const passwordField = useRef<ComponentRef<typeof TextInput>>(null)
  const form = useRef<ComponentRef<typeof ScrollView>>(null)
  const [token, code] = useState('')
  const [problem, report] = useState<{text:string; support:boolean}>()
  const error = problem?.text
  function setError(text?:string, support=false) {
    report(text ? {text,support} : undefined)
  }
  const [info, setInfo] = useState<string>()
  const [unconfirmed, setUnconfirmed] = useState(false)
  const [pending, setPending] = useState(false)
  const [sentAt, markSent] = useState(0)
  const busy = useRef(false)
  const [recovery] = useState(()=>createRecovery(()=>recoveryClient().auth))
  useEffect(()=>recovery.cancel,[recovery])
  const touched = useRef(false)
  const email = address.trim().toLowerCase()
  const emailRedirectTo = confirmationTarget(build.target)
  const processed = useRef<string | undefined>(undefined)
  const signup = step === 'signup'
  const login = step === 'login'
  const welcome = step === 'welcome'
  const locked = pending || providerBusy
  const verifying = step === 'confirm' || step === 'recover'
  const reset = step === 'reset'
  const marketList = useQuery({
    queryKey: ['markets'], queryFn: ({ signal }) => marketsForSignup(signal),
    enabled: signup, staleTime: 300_000, retry: 1,
  })
  const markets=marketList.isError || marketList.isPaused ? [] : marketList.data ?? []
  const market=signup ? markets.find(item=>item.id===registration.market) : undefined
  const documents=useConsentDocuments(registration,market)

  function go(next: Step) {
    Keyboard.dismiss()
    if (next !== 'confirm' && next !== 'recover') markSent(0)
    if (next!=='recover' && next!=='reset') recovery.cancel()
    if (next==='welcome') {
      setEmail('')
      setRegistration(emptyConsent)
    }
    touched.current = true
    setStep(next)
    code('')
    setPassword('')
    setUnconfirmed(false)
    setError(undefined)
    setInfo(undefined)
  }

  useEffect(() => {
    if (!welcome || touched.current) return
    let live = true
    const providers = build.signIn?.google || build.signIn?.apple
    async function restore(incoming?:string) {
      if (providers) {
        const url = incoming ?? await Linking.getInitialURL().catch(() => null)
        const value = url && confirmationCode(url,build.target)
        // A provider rejection may end this attempt. It can never grant a session.
        const rejected = url && providerRejected(url,build.target)
        if (!live || touched.current || busy.current || processed.current || (incoming!==undefined && !value && !rejected)) return
        if (url && (value || rejected)) {
          let handled = true
          await once(async () => {
            const {resumeProvider} = await import('./provider-login')
            if (!live) return
            const result = await resumeProvider(url)
            if (!live) return
            handled = result !== 'NONE'
            if (handled) {
              processed.current = value || undefined
              stopListening()
            }
            if (result === 'FAILED') setError(t('Prijava nije uspela. Pokušajte ponovo ili se prijavite e-poštom.'))
          })
          if (handled || !live || touched.current) return
        }
      }
      const stored = await readConfirmation()
      if (!live || touched.current || processed.current || busy.current || !stored) return
      markSent(stored.sentAt)
      setEmail(stored.email)
      setStep('confirm')
    }
    // Android may restart at the launcher before the interrupted browser returns.
    // Only the untouched entry screen can resume a saved, matching attempt.
    let listener = providers && Platform.OS==='android'
      ? Linking.addEventListener('url',event=>{ void restore(event.url).catch(()=>{}) })
      : undefined
    function stopListening() {
      listener?.remove()
      listener=undefined
    }
    void restore().catch(() => {})
    return () => { live = false; stopListening() }
  }, [welcome])

  useEffect(() => {
    if (step !== 'confirm' || pending) return
    let live = true
    function accept(url: string | null | undefined) {
      const value = url && confirmationCode(url, build.target)
      if (!live || !value || busy.current || processed.current === value) return
      processed.current = value
      void once(async () => {
        if (await exchangeConfirmation(backend().auth, value) === 'FAILED') {
          setInfo(t('Ako ste već potvrdili adresu, prijavite se lozinkom. U suprotnom zatražite novu poruku.'))
        }
      })
    }
    const handler = Linking.addEventListener('url', event => accept(event.url))
    void Linking.getInitialURL().then(accept).catch(() => {})
    return () => { live = false; handler.remove() }
  }, [step, pending, t])

  function back() {
    if (busy.current) return
    if (step === 'confirm') {
      void clearRegistration().catch(() => {})
      go('login')
    } else if (step === 'forgot') go('login')
    else if (step === 'recover') go('forgot')
    else if (step === 'reset') go('login')
    else {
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
    catch (err) { setError(explain(t, err),true) }
    finally { busy.current = false; setPending(false) }
  }

  async function chooseEmail() {
    if (!build.signIn?.google && !build.signIn?.apple) return
    const { retireProviderAttempt } = await import('./provider-login')
    await retireProviderAttempt()
  }

  async function showCode(isRecovery: boolean) {
    const at = Date.now()
    // Signup choices were saved before the HTTP request. Only the time
    // the server acknowledged sending the message starts the resend wait.
    if (!isRecovery) await rememberResend(email, at).catch(() => {})
    go(isRecovery ? 'recover' : 'confirm')
    markSent(at)
  }

  function resend(isRecovery: boolean) {
    void once(async () => {
      if (!validEmail.test(email)) { setError(t('Proverite adresu e-pošte.')); return }
      await chooseEmail()
      if (isRecovery) {
        if (!await recovery.request(email)) {
          await showCode(true)
          setInfo(t('Slanje nije potvrđeno. Ako ste dobili kod, unesite ga.'))
          return
        }
      } else {
        const result=await backend().auth.resend({type:'signup',email,options:{emailRedirectTo}})
        if (result.error) throw result.error
      }
      await showCode(isRecovery)
      setInfo(t('Proverite i fasciklu sa neželjenom poštom.'))
    })
  }

  function submit() {
    Keyboard.dismiss()
    if (step === 'forgot') return resend(true)
    void once(async () => {
      if (!validEmail.test(email)) { setError(t('Proverite adresu e-pošte.')); return }
      await chooseEmail()
      if (verifying) {
        if (!/^\d{6}$/.test(token)) { setError(t('Unesite šest cifara iz poruke.')); return }
        if (step === 'recover') {
          if (!await recovery.verify(email,token)) { setError(t('Zatražite novi kod za oporavak.')); return }
          go('reset')
          return
        }
        const result = await backend().auth.verifyOtp({ email, token, type: 'signup' })
        if (result.error) throw result.error
        if (!result.data.session) go('login')
        return
      }
      if (!password || (!login && Array.from(password).length < 10)) {
        setError(login ? t('Upišite lozinku.') : t('Lozinka mora imati najmanje 10 znakova.'))
        return
      }
      if (reset) {
        const result=await recovery.save(password)
        if (result==='RESTART') {
          go('forgot')
          setError(t('Zatražite novi kod za oporavak.'))
          return
        }
        go('login')
        if (result==='UNKNOWN') {
          setError(t('Promena lozinke nije potvrđena. Pokušajte da se prijavite novom lozinkom ili zatražite novi kod.'))
          return
        }
        setInfo(result==='CHECK_SESSIONS' ? t('Lozinka je promenjena. Posle prijave proverite aktivne sesije.') :
          t('Lozinka je promenjena. Prijavite se novom lozinkom.'))
        return
      }
      if (login) {
        const result = await backend().auth.signInWithPassword({ email, password })
        if (result.error?.code === 'email_not_confirmed') setUnconfirmed(true)
        if (result.error) throw result.error
        return
      }
      const { adult, agreed } = registration
      const name = displayName(registration.name)
      if (!name) {
        setError(t('Upišite ime od 2 do 60 znakova, bez brojeva i adrese.')); return
      }
      if (!adult || !agreed) { setError(t('Pročitajte uslove i potvrdite da ste punoletni.')); return }
      if (!market || !documents.agreed) {
        setError(t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')); return
      }
      const verified=await verifyChoice(cache,registration,market,language).catch(()=>undefined)
      if (!verified) {
        setRegistration(clearChoice)
        setError(verified===false?t('Proverite važeće uslove i potvrdite da ste punoletni.'):
          t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.'))
        return
      }
      await saveRegistration({ name, market:market.id, adult, agreed, email, language, at: Date.now(),
        termsVersion:market.termsVersion, privacyVersion:market.privacyVersion, proof:registration.proof,
        previewKey:registration.previewKey })
      const result = await backend().auth.signUp({ email, password, options: { emailRedirectTo, data: { language } } })
      if (result.error) {
        if (result.error.status && result.error.status < 500) await clearRegistration()
        throw result.error
      }
      if (!result.data.session) await showCode(false)
    })
  }

  const title = signup ? t('Napravi nalog') : login ? t('Prijavi se') :
    reset ? t('Nova lozinka') : step === 'confirm' ? t('Potvrdite adresu') : t('Oporavak lozinke')
  const action = step === 'forgot' ? t('Pošaljite kod') : verifying ? t('Potvrdite kod') :
    reset ? t('Sačuvajte lozinku') : title
  const canRegister = registration.adult && documents.agreed
  const docked = signup && dockSignup
  const formHelp = !welcome && (problem?.support || (signup && (marketList.isError || marketList.isPaused ||
    documents.docs.isError || documents.preview.isError)))
  const providers = (welcome || login) && <ProviderButtons disabled={locked} helpOnFailure={welcome ? !error : !formHelp} onBusy={active => {
    if (active && busy.current) return false
    if (active) { touched.current = true; setError(undefined) }
    busy.current = active
    setProviderBusy(active)
    return true
  }}/>
  const submitButton = !welcome && <Button label={action} onPress={submit} loading={pending} testID="access-submit"
    style={s.submit} disabled={providerBusy || (signup && !canRegister)} />
  return <Screen testID={step} keyboard scroll={false}
    footer={docked && <View style={s.signupFooter}>
      <Notice text={error}/>
      {submitButton}
    </View>}
    header={!welcome && <AccessHeader back={back} disabled={locked} standalone={login} testID="entry-back"/>}>
    <ScrollView key={step} ref={form} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      contentContainerStyle={[s.body,{paddingHorizontal:margin}]}>
      <Animated.View entering={welcome || reduced ? undefined : appear}
        style={[s.content,login && s.login,(compact || signup) && s.compact,welcome && s.welcome]}>
        {welcome ? <Welcome signIn={() => go('login')} signUp={openSignup} disabled={locked}>
          <Notice text={error}/>
          {providers}
          {!!error && <AccessHelp disabled={locked} />}
        </Welcome> : <>
          {login ? <AccessTitle title={title} /> :
          <T accessibilityRole="header" tone={signup ? 'display' : 'title'} style={s.title}>{title}</T>}
          {step === 'forgot' && <T muted>{t('Poslaćemo vam kod na adresu koju koristite za USKOČI.')}</T>}
          {verifying && <>
            {step === 'confirm' ? <>
              <T>{t('Otvorite poruku na adresi {email} i dodirnite dugme za potvrdu.', { email })}</T>
              <T muted>{t('Možete i da unesete kod iz iste poruke u roku od 10 minuta.')}</T>
            </> : <T>{t('Unesite kod iz poruke za {email}. Važi 10 minuta od slanja.', { email })}</T>}
            <Field testID="access-code" label={t('Kod iz poruke')} value={token} onChangeText={v => code(v.replace(/\D/g, '').slice(0, 6))}
              keyboardType="number-pad" autoComplete="one-time-code" maxLength={6} autoFocus={step === 'recover'} returnKeyType="done"
              editable={!locked}
              style={{ ...type.section, letterSpacing: 8, textAlign: 'center' }} onSubmitEditing={submit} />
            <Resend key={sentAt} sentAt={sentAt} pending={pending} onPress={() => resend(step === 'recover')} />
            <LinkButton label={step === 'confirm' ? t('Već ste potvrdili adresu? Prijavite se') : t('Vratite se na prijavu')}
              disabled={pending} onPress={() => go('login')} />
          </>}
          {signup && <Consent identityOnly locked={pending} value={registration} onChange={setRegistration}
            markets={markets} onNameSubmit={() => emailField.current?.focus()} />}
          {!verifying && !reset && <Field ref={emailField} label={t('E-pošta')} testID="email" value={address}
            autoComplete="email" keyboardType="email-address" autoCorrect={false} autoCapitalize="none"
            editable={!locked} onChangeText={value => { setEmail(value); setUnconfirmed(false) }}
            maxLength={254} returnKeyType={step === 'forgot' ? 'send' : 'next'}
            submitBehavior={step === 'forgot' ? 'blurAndSubmit' : 'submit'}
            onSubmitEditing={step === 'forgot' ? submit : () => passwordField.current?.focus()} />}
          {step==='forgot' && <LinkButton label={t('Već imate kod? Unesite ga')} disabled={locked}
            testID="recovery-existing-code" onPress={()=>{
              if (!validEmail.test(email)) { setError(t('Proverite adresu e-pošte.')); return }
              go('recover')
            }} />}
          {(signup || login || reset) && <Field ref={passwordField} testID="password" label={reset ? t('Nova lozinka') : t('Lozinka')}
            value={password} secret autoCapitalize="none" autoCorrect={false} editable={!locked}
            maxLength={128} autoComplete={login ? 'current-password' : 'new-password'}
            onChangeText={setPassword} returnKeyType="done" onSubmitEditing={signup ?
              () => form.current?.scrollToEnd({animated:!reduced}) : submit}
            hint={login ? undefined : t('Najmanje 10 znakova.')} />}
          {login && <LinkButton style={s.forgot} textStyle={s.link} disabled={locked} label={t('Zaboravili ste lozinku?')} onPress={() => go('forgot')} />}
          {unconfirmed && <LinkButton label={t('Pošaljite kod za potvrdu')} disabled={locked} onPress={() => resend(false)} />}
          {signup && (marketList.isPending && !marketList.isPaused ? <Loading /> : marketList.isError || marketList.isPaused ?
            <LinkButton label={t('Pokušajte ponovo')} onPress={() => void marketList.refetch()} /> :
            <Consent locked={pending} value={registration} onChange={setRegistration} markets={markets} documents={documents} />)}
          <Notice kind="info" text={info} />
          {!docked && <View style={s.actions}>
            <Notice text={error} />
            {submitButton}
            {(signup || login) && <LinkButton style={s.alternate} textStyle={s.link}
              label={login ? t('Napravi nalog') : t('Prijavi se')}
              disabled={locked} onPress={() => login ? openSignup() : go('login')} />}
          </View>}
        </>}
        {login && providers}
        {formHelp && <AccessHelp disabled={locked} />}
      </Animated.View>
    </ScrollView>
  </Screen>
}

const s = StyleSheet.create({
  body:{ flexGrow:1,width:'100%',maxWidth:470,alignSelf:'center',paddingTop:8,paddingBottom:12 },
  content:{ gap:15 },
  login:{ flexGrow:1,justifyContent:'center' },
  welcome:{ flexGrow:1,gap:10,justifyContent:'center' },
  compact:{ gap:10 },
  title:{ textAlign:'center',marginBottom:8 },
  actions:{ gap:3 },
  signupFooter:{ gap:10,width:'100%',maxWidth:426,alignSelf:'center' },
  submit:{ borderRadius:28 },
  alternate:{ alignSelf:'center' },
  link:{ fontSize:15 },
  forgot:{ alignSelf:'flex-end',marginTop:-6 },
})
