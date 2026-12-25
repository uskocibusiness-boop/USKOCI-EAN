import { useCallback, useEffect, useRef, useState, type ComponentRef, type ReactNode } from 'react'
import { AccessibilityInfo, AppState, Keyboard, Linking, Platform, ScrollView,
  StyleSheet, View, useWindowDimensions } from 'react-native'
import { useReducedMotion, useSharedValue, type SharedValue, withDelay, withSequence, withTiming } from 'react-native-reanimated'
import { requireOptionalNativeModule } from 'expo'
import { getRecordingPermissionsAsync, requestRecordingPermissionsAsync } from 'expo-audio'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect } from 'expo-router'
import { KeyboardIcon, MicrophoneIcon } from '@/ui/icons'
import { backend, build } from '@/data/client'
import { useAccount } from '@/auth/account'
import { useLocale } from '@/i18n'
import { Button, IconButton, LinkButton, T, Touch } from '@/ui/controls'
import { RecordingBar } from '@/ui/recording'
import { useRevealedText } from '@/ui/revealed-text'
import { useBack } from '@/ui/page'
import { color } from '@/ui/theme'
import { dictationSession, type LocalSpeech, type Phase, type Session } from './session'
import { levelFromPCM, boundedLevel } from './level'
import { liveEndpoint, openLiveSocket, type VoiceSocket } from './network'
import { liveDictation } from './live'
import { liveSeconds } from './pcm'
import { microphone } from './capture'
import { shouldCancel, waitForForeground } from './foreground'
import { reviewVoice } from './gesture'

type Props = {
  work?: boolean
  conversationKey?: string
  disabled?: boolean
  voiceAllowed(): boolean
  requestVoice(authorized:()=>void): void
  onLevel?(level?:SharedValue<number>):void
  leading?: ReactNode
  onKeyboard():void
  onText(text: string): void
  onBusy?(active: boolean): void
}
const ios = Platform.OS === 'ios'
type SocketConstructor = new (url:string, protocols:string[], options:{headers:Record<string,string>}) => VoiceSocket
const hosted = (ios || Platform.OS === 'android') && !!liveEndpoint(build)
const native = build.target === 'local' && (ios || (Platform.OS === 'android' && Number(Platform.Version) >= 31))
  ? requireOptionalNativeModule<LocalSpeech>('UskociDictation') ?? undefined : undefined
const local = ios && !native?.authorizeSpeech ? undefined : native

// Only the interview owns its turn, location choice and attachments. Dictation
// hands back editable text and has no permission to send a message.
export function Dictation({ work, conversationKey, disabled, voiceAllowed, requestVoice, onText, onBusy, leading, onKeyboard, onLevel }: Props) {
  const { t, language } = useLocale()
  const { account: { userId } } = useAccount()
  const { height } = useWindowDimensions()
  const context = [userId,conversationKey,language,work].join('/')
  const scope = useRef(context)
  scope.current = context
  const permitted=!hosted || voiceAllowed()
  const focused = useRef(false)
  const [phase, setPhase] = useState<Phase>()
  const [empty, showEmpty] = useState(false)
  const [firstRefusal, showFirstRefusal] = useState<'denied'|'settings'>()
  const permissionVisit = useRef(0)
  const clearFirstRefusal = useCallback(() => {
    permissionVisit.current++
    showFirstRefusal(undefined)
  },[])
  const [seconds, setSeconds] = useState(0)
  const job = useRef<Session | null>(null)
  const wave = useRef<((level: number) => void) | null>(null)
  const [ready, showReady] = useState(false)
  const live = useRef(false)
  const [reader, setReader] = useState(false)
  const [partial, preview] = useState('')
  const words = useRef<ComponentRef<typeof ScrollView>>(null)
  const level = useSharedValue(0)
  const reduced = useReducedMotion()
  const lastSample = useRef(0)
  const meter = useCallback((value:number) => {
    wave.current?.(boundedLevel(value))
    // Let the meter decay if a device stops producing RMS events during silence.
    level.set(withSequence(withTiming(boundedLevel(value),{duration:64}),
      withDelay(115,withTiming(0,{duration:190}))))
  },[level])
  const sessionId = useRef<string | undefined>(undefined)
  useEffect(() => {
    let mounted = true
    const sub = AccessibilityInfo.addEventListener('screenReaderChanged',setReader)
    void AccessibilityInfo.isScreenReaderEnabled().then(on => { if (mounted) setReader(on) }).catch(() => {})
    return () => { mounted = false; sub.remove() }
  },[])
  useEffect(() => {
    const active = (event: {id:string}) => event.id === sessionId.current && job.current?.phase()==='device' && AppState.currentState==='active'
    const listening = () => {
      if (live.current) return
      live.current = true
      showReady(true)
    }
    const start = local?.addListener?.('onReady', event => { if (active(event)) listening() })
    const sub = local?.addListener?.('onPreview', event => {
      if (active(event)) {
        listening()
        preview(event.text.slice(0,1200))
      }
    })
    const sound = local?.addListener?.('onLevel', event => {
      if (active(event)) {
        listening()
        if (!reduced) meter(event.level)
      }
    })
    return () => { start?.remove(); sub?.remove(); sound?.remove() }
  }, [meter,reduced])
  const callbacks = useRef({ onText, onBusy, onLevel })
  callbacks.current = { onText, onBusy, onLevel }
  const recording = phase === 'device' || phase === 'capture'
  const transcript=useRevealedText(partial, reduced || reader || !recording)
  const audible=phase==='capture' || (phase==='device' && ready)
  useEffect(()=>{
    callbacks.current.onLevel?.(audible?level:undefined)
  },[audible,level])
  useEffect(() => {
    if (!audible) return
    const start = Date.now()
    setSeconds(0)
    const timer = setInterval(() => setSeconds(Math.min(hosted ? liveSeconds : 30, Math.floor((Date.now() - start) / 1000))),250)
    return () => clearInterval(timer)
  },[audible])

  useEffect(() => {
    if (!empty) return
    const timer = setTimeout(() => showEmpty(false),2500)
    return () => clearTimeout(timer)
  },[empty])
  const cancel = useCallback(() => {
    clearFirstRefusal()
    showEmpty(false)
    job.current?.cancel()
  },[clearFirstRefusal])
  const interrupt = useCallback(() => {
    showEmpty(false)
    const current = job.current
    if (current?.interrupt) current.interrupt()
    else current?.cancel()
  },[])
  useBack(phase ? cancel : undefined)
  useEffect(() => { if (disabled || !permitted) cancel() },[disabled,permitted,cancel])
  useEffect(() => {
    const { data } = backend().auth.onAuthStateChange((action,current) => {
      if (action === 'SIGNED_OUT' || action === 'SIGNED_IN' || (current && current.user.id !== userId)) cancel()
    })
    return () => { data.subscription.unsubscribe(); cancel() }
  },[cancel,userId,context])
  useFocusEffect(useCallback(() => {
    focused.current = true
    const state = AppState.addEventListener('change', value => {
      if (value==='background' || shouldCancel(value,job.current?.phase(),ios)) interrupt()
    })
    const blur = Platform.OS === 'android' ? AppState.addEventListener('blur',() => {
      if (job.current?.phase() !== 'permission') interrupt()
    }) : undefined
    return () => {
      focused.current = false
      clearFirstRefusal()
      state.remove()
      blur?.remove()
      interrupt()
    }
  },[interrupt,clearFirstRefusal]))

  function begin() {
    if (disabled || !focused.current || job.current || AppState.currentState !== 'active') return
    clearFirstRefusal()
    showEmpty(false)
    Keyboard.dismiss()
    // A disclosure choice cannot double as a recording command.
    if (hosted && !voiceAllowed()) {
      // The disclosure is accepted first. Ask the OS in the same visit,
      // without turning a permission tap into a fresh recording gesture.
      const visit = permissionVisit.current
      const current = () => visit === permissionVisit.current && focused.current &&
        context === scope.current && !job.current && voiceAllowed()
      requestVoice(() => {
        if (!current() || AppState.currentState !== 'active') return
        void getRecordingPermissionsAsync().then(async prior => {
          if (!current() || AppState.currentState !== 'active' || prior.granted) return
          const answer = prior.canAskAgain ? await requestRecordingPermissionsAsync() : prior
          // The OS may still cover the app. Only publish a hint for this visit.
          if (!answer.granted && current()) showFirstRefusal(answer.canAskAgain ? 'denied' : 'settings')
        }).catch(() => {}) // A later explicit tap can check again.
      })
      return
    }
    const id = randomUUID()
    level.set(0)
    live.current = false
    showReady(false)
    lastSample.current = -Infinity
    sessionId.current = id
    preview('')
    setSeconds(0)
    const valid = () => (!hosted || voiceAllowed()) && focused.current && sessionId.current === id && context === scope.current &&
      AppState.currentState === 'active'
    const shared = {
      permission: async () => {
        const status = await getRecordingPermissionsAsync()
        if (!valid()) return false
        if (status.granted || !status.canAskAgain) return status.granted
        return (await requestRecordingPermissionsAsync()).granted
      },
      foreground: (signal: AbortSignal) => waitForForeground(AppState,signal,ios),
      render: (next: Phase) => {
        if (sessionId.current !== id) return
        setPhase(next)
      },
      close: (text?: string,_sendNow?: boolean,notice?: 'empty') => {
        if (sessionId.current !== id) return
        const allowed = valid()
        sessionId.current = undefined
        level.set(0)
        preview('')
        job.current = null
        setPhase(undefined)
        if (allowed && notice==='empty') showEmpty(true)
        callbacks.current.onBusy?.(false)
        if (text?.trim() && allowed) callbacks.current.onText(text)
      },
    }
    const active = hosted ? liveDictation({
      ...shared,
      language,
      active: valid,
      preview,
      microphone: (buffer,interrupted) => microphone(frame => {
        if (!valid()) return interrupted()
        if (!reduced && performance.now() - lastSample.current >= 50) {
          lastSample.current = performance.now()
          meter(levelFromPCM(frame.data))
        }
        buffer(frame)
      },interrupted),
      connect: signal => openLiveSocket(build,userId,id,language,signal,
        async () => (await backend().auth.getSession()).data.session,
        (url,headers) => new (WebSocket as unknown as SocketConstructor)(url,[],{headers})),
    }) : dictationSession({...shared,id,language,local,confirmed:preview})
    job.current = active
    callbacks.current.onBusy?.(true)
    void active.begin().catch(active.cancel)
  }

  const busy = phase === 'checking' || phase === 'permission' || phase === 'speechPermission' ||
    phase === 'starting' || (phase === 'device' && !ready)
  const confirmed = phase === 'confirmed'
  const denied = phase === 'denied' || phase === 'speechDenied' || firstRefusal === 'settings'
  const waiting = phase === 'waiting'
  const take = job.current
  const dismiss = () => { if (job.current === take) cancel() }
  const finish = () => {
    if (!take || job.current !== take) return
    if (disabled || !focused.current || AppState.currentState !== 'active') return cancel()
    reviewVoice(take, phase, ready)
  }
  const hint = phase === 'speechDenied' ? t('Za diktiranje dozvolite prepoznavanje govora.') :
    (phase === 'denied' || firstRefusal) ? t('Za diktiranje dozvolite pristup mikrofonu.') :
    phase === 'unavailable' ? t('Telefon ne podržava diktiranje na ovom jeziku. Možete kucati ili koristiti mikrofon na tastaturi ako ga imate.') :
    phase === 'incomplete' ? t('Nismo dobili jasan prepis. Pokušajte ponovo ili unesite tekst.') :
    phase === 'partial' ? t('Prepis nije potpun. Proverite tekst pre slanja.') :
    phase === 'connection' ? t('Veza za diktiranje nije dostupna. Pokušajte ponovo.') :
    undefined
  const limit = Math.max(72, Math.min(150, height * .23))
  return <View collapsable={false} testID={phase ? 'dictation-panel' : undefined} style={s.panel}
    onAccessibilityEscape={dismiss}>
    {!!hint && <ScrollView style={{ maxHeight:limit }} contentContainerStyle={s.info}>
      <T tone="detail" style={s.center} accessibilityLiveRegion="polite">{hint}</T>
    </ScrollView>}
    {!!transcript && (recording || confirmed || waiting || phase === 'partial') &&
      <ScrollView ref={words} style={[s.transcript,{maxHeight:height < 560 ? 54 : 79}]}
        contentContainerStyle={s.words} onContentSizeChange={() => words.current?.scrollToEnd({animated:!reduced})}>
        <T testID="dictation-preview" accessibilityLiveRegion="polite">{transcript}</T>
      </ScrollView>}
    {empty && <T tone="small" muted style={s.center} accessibilityLiveRegion="polite" testID="dictation-empty">
      {t('Govor nije prepoznat.')}
    </T>}
    {!phase ? <View style={s.row}>
      <View style={s.wing}>{leading}</View>
      <Touch style={s.trigger} testID="dictation-begin" disabled={disabled} onPress={begin}
        accessibilityLabel={t('Diktirajte tekst')}
        accessibilityHint={!permitted ? t('Google Gemini prepisuje dok govorite.') : t('Govorite. Tekst možete ispraviti pre slanja.')}>
        <MicrophoneIcon size={32} color={color.paper}/>
      </Touch>
      <View style={s.wing}>
        <IconButton icon={KeyboardIcon} plain size={28} label={t('Tastatura')}
          onPress={onKeyboard} testID="interview-keyboard" disabled={disabled}/>
      </View>
    </View> : audible || busy || waiting ? <RecordingBar id="dictation" cancel={dismiss}
      label={audible ? t('Diktiranje') : waiting ? t('Pripremamo tekst…') : t('Učitavanje')}
      active={audible ? { meter: wave, seconds, limit: hosted ? liveSeconds : 30, stop: finish } : undefined}/>
      : (confirmed || phase === 'partial') ? <Button label={t('Izmenite tekst')} onPress={finish}
        testID="dictation-edit"/> : null}
    {denied && <Button label={t('Otvorite podešavanja telefona')} variant="secondary"
      onPress={() => { cancel(); void Linking.openSettings().catch(() => {}) }} />}

    {!!phase && !busy && !audible && !waiting && <LinkButton
      label={confirmed || phase === 'partial' ? t('Odustanite') : t('Zatvorite')} style={s.link}
      testID="dictation-cancel" onPress={dismiss}/>}
  </View>
}

const s = StyleSheet.create({
  panel: { width:'100%', gap:4 },
  row: { flexDirection:'row', alignItems:'center', justifyContent:'center', minHeight:80, width:'100%', maxWidth:358, alignSelf:'center' },
  wing: { flex:1, alignItems:'center', justifyContent:'center' },
  trigger: { width:64, height:64, alignItems:'center', justifyContent:'center', borderRadius:32, backgroundColor:color.green },
  center: { textAlign:'center', flexShrink:1 },
  transcript: { flexGrow:0 },
  words: { paddingHorizontal:10, paddingVertical:3 },
  info: { paddingHorizontal:8 },
  link: { alignSelf:'center', paddingHorizontal:12 },
})

export default Dictation
