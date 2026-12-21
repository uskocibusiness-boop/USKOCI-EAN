import { useCallback, useEffect, useRef, useState, type ComponentRef } from 'react'
import { AccessibilityInfo, ActivityIndicator, AppState, Keyboard, Linking, Platform, ScrollView,
  StyleSheet, View, useWindowDimensions, type GestureResponderEvent } from 'react-native'
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withDelay, withSequence, withTiming } from 'react-native-reanimated'
import { requireOptionalNativeModule } from 'expo'
import { getRecordingPermissionsAsync, requestRecordingPermissionsAsync } from 'expo-audio'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect } from 'expo-router'
import { ArrowUpIcon, MicrophoneIcon, StopIcon, XIcon } from '@/ui/icons'
import { backend, build } from '@/data/client'
import { useAccount } from '@/auth/account'
import { useLocale } from '@/i18n'
import { Button, IconButton, LinkButton, T } from '@/ui/controls'
import { Assistant } from '@/ui/assistant'
import { useBack } from '@/ui/page'
import { color } from '@/ui/theme'
import { dictationSession, type LocalSpeech, type Phase, type Session } from './session'
import { levelFromPCM, boundedLevel } from './level'
import { liveEndpoint, openLiveSocket, type VoiceSocket } from './network'
import { liveDictation } from './live'
import { liveSeconds } from './pcm'
import { microphone } from './capture'
import { shouldCancel, waitForForeground } from './foreground'
import { releaseVoice, swipedAway, voiceTouch, type VoiceTouch } from './gesture'

type Props = {
  work?: boolean
  conversationKey?: string
  disabled?: boolean
  voiceAllowed(): boolean
  requestVoice(): void
  onText(text: string, sendNow: boolean): void
  onBusy?(active: boolean): void
}
const ios = Platform.OS === 'ios'
type SocketConstructor = new (url:string, protocols:string[], options:{headers:Record<string,string>}) => VoiceSocket
const hosted = (ios || Platform.OS === 'android') && !!liveEndpoint(build)
const native = build.target === 'local' && (ios || (Platform.OS === 'android' && Number(Platform.Version) >= 31))
  ? requireOptionalNativeModule<LocalSpeech>('UskociDictation') ?? undefined : undefined
const local = ios && !native?.authorizeSpeech ? undefined : native

// Only the interview owns its turn, location choice and attachments. Dictation
// hands back a validated final transcript and the user's intent, never audio.
export function Dictation({ work, conversationKey, disabled, voiceAllowed, requestVoice, onText, onBusy }: Props) {
  const { t, language } = useLocale()
  const { account: { userId } } = useAccount()
  const { height } = useWindowDimensions()
  const context = [userId,conversationKey,language,work].join('/')
  const scope = useRef(context)
  scope.current = context
  const permitted=!hosted || voiceAllowed()
  const focused = useRef(false)
  const [phase, setPhase] = useState<Phase>()
  const [seconds, setSeconds] = useState(0)
  const job = useRef<Session | null>(null)
  const touch = useRef<VoiceTouch | undefined>(undefined)
  const [holding, hold] = useState(false)
  const [ready, showReady] = useState(false)
  const live = useRef(false)
  const [reader, setReader] = useState(false)
  const review = useRef(false)
  const [partial, preview] = useState('')
  const words = useRef<ComponentRef<typeof ScrollView>>(null)
  const level = useSharedValue(0)
  const reduced = useReducedMotion()
  const ring = useAnimatedStyle(() => ({
    transform: [{ scale: 1.05 + level.get() * .26 }], opacity: .12 + level.get() * .16,
  }))
  const lastSample = useRef(0)
  const meter = useCallback((value:number) => {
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
  const callbacks = useRef({ onText, onBusy })
  callbacks.current = { onText, onBusy }
  const recording = phase === 'device' || phase === 'capture'
  useEffect(() => {
    if (!recording) return
    const start = Date.now()
    setSeconds(0)
    const timer = setInterval(() => setSeconds(Math.min(hosted ? liveSeconds : 30, Math.floor((Date.now() - start) / 1000))),250)
    return () => clearInterval(timer)
  },[recording])

  const cancel = useCallback(() => job.current?.cancel(),[])
  const interrupt = useCallback(() => {
    const current = job.current
    if (current?.interrupt) current.interrupt()
    else current?.cancel()
    touch.current = undefined
    hold(false)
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
      if ((hosted && value==='background') || shouldCancel(value,job.current?.phase(),ios)) interrupt()
    })
    const blur = Platform.OS === 'android' ? AppState.addEventListener('blur',() => {
      if (job.current?.phase() !== 'permission') interrupt()
    }) : undefined
    return () => {
      focused.current = false
      state.remove()
      blur?.remove()
      interrupt()
    }
  },[interrupt]))

  function begin() {
    if (disabled || !focused.current || job.current || AppState.currentState !== 'active') return
    Keyboard.dismiss()
    // Granting access never starts the microphone. Tap or hold again so
    // the release belongs to the gesture that actually began recording.
    if (hosted && !voiceAllowed()) {
      requestVoice()
      return
    }
    const id = randomUUID()
    level.set(0)
    live.current = false
    showReady(false)
    lastSample.current = 0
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
        if (next === 'partial' || next === 'connection' || next === 'incomplete' || next === 'denied') {
          touch.current = undefined
          hold(false)
        }
        setPhase(next)
      },
      close: (text?: string,sendNow?: boolean) => {
        if (sessionId.current !== id) return
        const allowed = valid()
        sessionId.current = undefined
        touch.current = undefined
        hold(false)
        level.set(0)
        preview('')
        job.current = null
        setPhase(undefined)
        callbacks.current.onBusy?.(false)
        if (text && allowed) callbacks.current.onText(text,!!sendNow)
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
    return id
  }

  const busy = phase === 'checking' || phase === 'permission' || phase === 'speechPermission' ||
    phase === 'starting' || (phase === 'device' && !ready)
  const confirmed = phase === 'confirmed'
  const capture = phase === 'capture'
  const denied = phase === 'denied' || phase === 'speechDenied'
  const closing = denied || phase === 'unavailable' || phase === 'incomplete' || phase === 'connection'
  const waiting = phase === 'waiting'
  const controls = !phase || busy || recording || confirmed

  function press(explicit: boolean) {
    if (disabled || AppState.currentState !== 'active' || touch.current) return
    const current = job.current
    if (!current) {
      review.current = explicit
      return begin()
    }
    if (phase !== current.phase()) return
    if (busy || waiting || !controls) return
    if (explicit) current.stop(false)
    return sessionId.current
  }

  function down({ nativeEvent }: GestureResponderEvent) {
    if (nativeEvent.touches.length !== 1) return cancel()
    const stopping = !!job.current
    const id = press(false)
    if (!id) return
    touch.current = voiceTouch(id,stopping,nativeEvent)
    hold(!stopping)
  }
  function lift({ nativeEvent }: GestureResponderEvent) {
    const finger = touch.current
    const active = job.current
    touch.current = undefined
    hold(false)
    if (!finger || finger.id !== sessionId.current || !active) return
    const action = releaseVoice(finger,nativeEvent,active.phase(),live.current)
    if (action === 'cancel') cancel()
    if (action === 'finish') active.stop(!review.current && !reader)
  }
  const edit = reader || review.current
  const tip = busy ? t('Učitavanje') :
    edit ? confirmed ? t('Izmenite tekst') : t('Govorite. Tekst možete ispraviti pre slanja.') :
    holding ? t('Pustite za slanje. Povucite nagore za otkazivanje.') : t('Dodirnite za slanje')
  const hint = phase === 'speechDenied' ? t('Za diktiranje dozvolite prepoznavanje govora.') :
    phase === 'denied' ? t('Za diktiranje dozvolite pristup mikrofonu.') :
    phase === 'unavailable' ? t('Telefon ne podržava diktiranje na ovom jeziku. Možete kucati ili koristiti mikrofon na tastaturi ako ga imate.') :
    phase === 'incomplete' ? t('Nismo dobili jasan prepis. Pokušajte ponovo ili unesite tekst.') :
    phase === 'partial' ? t('Prepis nije potpun. Proverite tekst pre slanja.') :
    phase === 'connection' ? t('Veza za diktiranje nije dostupna. Pokušajte ponovo.') :
    waiting ? t('Pripremamo tekst…') : undefined
  const active = (recording && !busy) || confirmed
  const Mark = !active ? MicrophoneIcon : edit ? StopIcon : ArrowUpIcon
  const button = !phase ? t('Diktirajte tekst') :
    busy ? t('Učitavanje') : confirmed ? t('Izmenite tekst') : t('Završite snimanje')
  const limit = Math.max(72, Math.min(150, height * .23))
  return <View collapsable={false} testID={phase ? 'dictation-panel' : undefined} style={phase && s.panel}
    onAccessibilityEscape={cancel}>
    {!!hint && <ScrollView style={{ maxHeight:limit }} contentContainerStyle={s.info}>
      <T tone="detail" style={s.center} accessibilityLiveRegion="polite">{hint}</T>
    </ScrollView>}
    {!!partial && (recording || confirmed || waiting || phase === 'partial') &&
      <ScrollView ref={words} style={[s.transcript,{maxHeight:height < 560 ? 66 : 92}]}
        contentContainerStyle={s.words} onContentSizeChange={() => words.current?.scrollToEnd({animated:false})}>
        <T testID="dictation-preview" accessibilityLiveRegion="polite">{partial}</T>
      </ScrollView>}
    {controls && <View collapsable={false} style={s.row}>
      {!!phase && <View style={s.wing}>
        {recording || confirmed ? <Assistant work={work} height={66} level={level}/> : null}
      </View>}
      <View key="voice" style={[s.trigger,phase && s.large,disabled && s.muted]} accessible
        testID={!phase ? 'dictation-begin' : 'dictation-stop'}
        accessibilityRole="button" accessibilityLabel={button} accessibilityState={{ disabled:!!disabled,busy }}
        accessibilityHint={phase ? undefined : !permitted ? t('Google Gemini prepisuje dok govorite.') : t('Dodirnite ili držite dok govorite.')}
        accessibilityActions={[{name:'activate'}]}
        onAccessibilityAction={event => { if (event.nativeEvent.actionName === 'activate') press(true) }}
        onStartShouldSetResponder={() => !disabled && !busy && !reader}
        onResponderGrant={down}
        onResponderMove={({nativeEvent}) => {
          const finger = touch.current
          if (finger && (nativeEvent.touches.length !== 1 || swipedAway(finger,nativeEvent))) cancel()
        }}
        onResponderRelease={lift}
        onResponderTerminate={() => { if (touch.current) cancel() }}
        onResponderTerminationRequest={() => true}>
        {recording && !reduced && <Animated.View pointerEvents="none" style={[s.ring, ring]}/>}
        {busy ? <ActivityIndicator color={color.paper} /> :
          <Mark size={phase ? 34 : 26} weight={active && edit ? 'fill' : 'regular'} color={color.paper}/>}
      </View>
      {!!phase && <View style={s.wing}>
        <IconButton plain icon={XIcon} onPress={cancel} testID="dictation-cancel"
          label={t('Otkažite snimanje')}/>
      </View>}
    </View>}
    {!!phase && controls && <View style={s.status}>
      {(recording || confirmed) && !busy &&
        <T tone="label" style={s.timer}>{Math.floor(seconds / 60)}:{String(seconds % 60).padStart(2,'0')}</T>}
      <T tone="detail" muted style={s.center} accessibilityLiveRegion="polite">{tip}</T>
    </View>}
    {((confirmed || capture) && !edit || phase === 'partial') && <LinkButton label={t('Izmenite tekst')} style={s.link}
      onPress={() => job.current?.stop(false)} testID="dictation-edit" />}
    {denied && <Button label={t('Otvorite podešavanja telefona')} variant="secondary"
      onPress={() => { cancel(); void Linking.openSettings().catch(() => {}) }} />}
    {waiting && <ActivityIndicator color={color.green}/>}
    {!controls && <LinkButton label={closing ? t('Zatvorite') : t('Odustanite')} style={s.link}
      testID="dictation-cancel" onPress={cancel}/>}
  </View>
}

const s = StyleSheet.create({
  panel: { width:'100%', gap:8, paddingVertical:6 },
  row: { flexDirection:'row', alignItems:'center', justifyContent:'center' },
  wing: { flex:1, alignItems:'center', justifyContent:'center' },
  trigger: { width:46, height:46, alignItems:'center', justifyContent:'center', borderRadius:23, backgroundColor:color.green },
  large: { width:72, height:72, borderRadius:36, marginVertical:8 },
  ring: { ...StyleSheet.absoluteFill, backgroundColor:color.green, borderRadius:36 },
  muted: { opacity:.5 },
  center: { textAlign:'center', flexShrink:1 },
  timer: { color:color.green, fontVariant:['tabular-nums'] },
  transcript: { backgroundColor:color.tint, borderRadius:18 },
  words: { paddingHorizontal:14, paddingVertical:10 },
  status: { flexDirection:'row', alignItems:'center', justifyContent:'center', gap:8, paddingHorizontal:6 },
  info: { paddingHorizontal:8 },
  link: { alignSelf:'center', paddingHorizontal:12 },
})

export default Dictation
