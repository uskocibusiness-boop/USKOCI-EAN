import { useCallback, useEffect, useRef, useState, type ComponentRef, type ReactNode } from 'react'
import { AccessibilityInfo, ActivityIndicator, AppState, type GestureResponderEvent, Keyboard, Linking, Platform, ScrollView,
  StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, type SharedValue, withDelay, withSequence, withTiming } from 'react-native-reanimated'
import Svg, { Path } from 'react-native-svg'
import { requireOptionalNativeModule } from 'expo'
import { getRecordingPermissionsAsync, requestRecordingPermissionsAsync } from 'expo-audio'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect } from 'expo-router'
import { ArrowUpIcon, CheckIcon, ClockIcon, InfoIcon, KeyboardIcon, MicrophoneIcon, XIcon } from '@/ui/icons'
import { backend, build } from '@/data/client'
import { useAccount } from '@/auth/account'
import { useLocale } from '@/i18n'
import { IconButton, LinkButton, T } from '@/ui/controls'
import type { VoiceMeter } from '@/ui/recording'
import { useRevealedText } from '@/ui/revealed-text'
import { useBack } from '@/ui/page'
import { color } from '@/ui/theme'
import { dictationSession, type LocalSpeech, type MicrophoneGrant, type Phase, type Session } from './session'
import { levelFromPCM, boundedLevel } from './level'
import { liveEndpoint, openLiveSocket, type VoiceSocket } from './network'
import { liveDictation } from './live'
import { liveSeconds } from './pcm'
import { microphone } from './capture'
import { shouldCancel, waitForForeground } from './foreground'
import { reviewVoice, voiceGesture, type Contact } from './gesture'

type Props = {
  work?: boolean
  conversationKey?: string
  disabled?: boolean
  turnKey?: object
  canSend?: boolean
  voiceAllowed(): boolean
  requestVoice(authorized:()=>void): void
  onLevel?(level?:SharedValue<number>):void
  leading?: ReactNode
  onKeyboard():void
  onText(text: string, sendNow: boolean): void
  onBusy?(active: boolean): void
}
const ios = Platform.OS === 'ios'
type SocketConstructor = new (url:string, protocols:string[], options:{headers:Record<string,string>}) => VoiceSocket
const hosted = (ios || Platform.OS === 'android') && !!liveEndpoint(build)
const native = build.target === 'local' && (ios || (Platform.OS === 'android' && Number(Platform.Version) >= 31))
  ? requireOptionalNativeModule<LocalSpeech>('UskociDictation') ?? undefined : undefined
const local = ios && !native?.authorizeSpeech ? undefined : native

// The existing local iOS bridge returns AVAILABLE both after its first prompt
// and on an existing grant. Require a fresh gesture after the first success.
let localSpeechKnown = false

function contact({ nativeEvent: p }: GestureResponderEvent): Contact {
  return { id:p.identifier, x:p.pageX, y:p.pageY, at:p.timestamp }
}
const clock = (seconds:number) => Math.floor(seconds/60) + ':' + String(seconds%60).padStart(2,'0')

// Only the interview owns the send operation, attachments and map consent.
// A release can request immediate delivery for that same, unchanged turn.
export function Dictation({ work, conversationKey, disabled, turnKey, canSend, voiceAllowed, requestVoice,
  onText, onBusy, leading, onKeyboard, onLevel }: Props) {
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
  const [gesture] = useState(voiceGesture)
  const prompting = useRef(false)
  const [ready, showReady] = useState(false)
  const live = useRef(false)
  const [reader, setReader] = useState<boolean>()
  const [partial, preview] = useState('')
  const words = useRef<ComponentRef<typeof ScrollView>>(null)
  const level = useSharedValue(0)
  const reduced = useReducedMotion()
  const peaks = useRef<VoiceMeter['current']>(null)
  const lastSample = useRef(0)
  const meter = useCallback((value:number) => {
    peaks.current?.(value)
    // Let the meter decay if a device stops producing RMS events during silence.
    level.set(withSequence(withTiming(boundedLevel(value),{duration:64}),
      withDelay(115,withTiming(0,{duration:190}))))
  },[level])
  const sessionId = useRef<string | undefined>(undefined)
  const immediate = !!turnKey && canSend === true && reader === false && !disabled
  const callbacks = useRef({ onText, onBusy, onLevel, immediate, turnKey, disabled })
  callbacks.current = { onText, onBusy, onLevel, immediate, turnKey, disabled }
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
  const recording = phase === 'device' || phase === 'capture'
  const transcript=useRevealedText(partial, reduced || !!reader || !recording)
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
    gesture.reset()
    job.current?.cancel()
    setPhase(undefined)
  },[clearFirstRefusal,gesture])
  const interrupt = useCallback(() => {
    showEmpty(false)
    gesture.reset()
    const current = job.current
    if (current?.interrupt) current.interrupt()
    else current?.cancel()
  },[gesture])
  useBack(job.current ? cancel : undefined)
  useEffect(() => { if (disabled || !permitted) cancel() },[disabled,permitted,cancel])
  useEffect(() => {
    const { data } = backend().auth.onAuthStateChange((action,current) => {
      if (action === 'SIGNED_OUT' || action === 'SIGNED_IN' || (current && current.user.id !== userId)) cancel()
    })
    return () => { data.subscription.unsubscribe(); cancel() }
  },[cancel,userId,context,turnKey])
  useFocusEffect(useCallback(() => {
    focused.current = true
    const state = AppState.addEventListener('change', value => {
      if (value==='background' || shouldCancel(value,job.current?.phase(),ios)) interrupt()
    })
    const blur = Platform.OS === 'android' ? AppState.addEventListener('blur',() => {
      interrupt()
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
    if (disabled || !focused.current || job.current || prompting.current || AppState.currentState !== 'active') return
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
        if (!current() || prompting.current || AppState.currentState !== 'active') return
        prompting.current = true
        void getRecordingPermissionsAsync().then(async prior => {
          if (!current() || AppState.currentState !== 'active' || prior.granted) return
          const answer = prior.canAskAgain ? await requestRecordingPermissionsAsync() : prior
          // The OS may still cover the app. Only publish a hint for this visit.
          if (!answer.granted && current()) showFirstRefusal(answer.canAskAgain ? 'denied' : 'settings')
        }).catch(() => {}).finally(() => { prompting.current = false })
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
      !callbacks.current.disabled && callbacks.current.turnKey===turnKey && AppState.currentState === 'active'
    const shared = {
      permission: async (): Promise<MicrophoneGrant> => {
        const firstSpeech = !hosted && ios && !!local?.authorizeSpeech && !localSpeechKnown
        if (firstSpeech) localSpeechKnown = true
        const status = await getRecordingPermissionsAsync()
        if (!valid()) return false
        if (status.granted) return firstSpeech ? 'prompted' : true
        if (!status.canAskAgain) return false
        prompting.current = true
        try {
          const answer = await requestRecordingPermissionsAsync()
          if (!answer.granted && answer.canAskAgain && valid()) showFirstRefusal('denied')
          return answer.granted ? 'prompted' : false
        } finally { prompting.current = false }
      },
      foreground: (signal: AbortSignal) => waitForForeground(AppState,signal,ios),
      render: (next: Phase) => {
        if (sessionId.current !== id) return
        // A finger already down cannot operate the new edit action.
        if (next==='partial') gesture.reset()
        if (next==='denied' || next==='speechDenied' || next==='unavailable' ||
            next==='incomplete' || next==='connection') {
          // A failed take must not occupy the microphone or trap the keyboard.
          job.current?.cancel()
        }
        setPhase(next)
      },
      close: (text?: string,sendNow?: boolean,notice?: 'empty') => {
        if (sessionId.current !== id) return
        const allowed = valid()
        gesture.reset()
        sessionId.current = undefined
        level.set(0)
        preview('')
        job.current = null
        setPhase(undefined)
        if (allowed && notice==='empty') showEmpty(true)
        callbacks.current.onBusy?.(false)
        if (text?.trim() && allowed) callbacks.current.onText(text,sendNow===true && immediate && callbacks.current.immediate)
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
    return active
  }

  const busy = phase === 'checking' || phase === 'permission' || phase === 'speechPermission' ||
    phase === 'starting' || (phase === 'device' && !ready)
  const confirmed = phase === 'confirmed'
  const partialOnly = phase === 'partial'
  const waiting = phase === 'waiting'
  const take = job.current
  const dismiss = () => { if (job.current === take) cancel() }
  const edit = () => {
    if (!take || job.current !== take) return
    if (disabled || !focused.current || AppState.currentState !== 'active') return cancel()
    gesture.reset()
    reviewVoice(take,phase,live.current)
  }
  const enabled = !disabled && !waiting && !partialOnly
  const press = (point?: Contact) => {
    if (!enabled || job.current !== take || !focused.current || AppState.currentState !== 'active') return
    if (take && !gesture.owns(take)) return
    const next = take ?? begin()
    if (!next || next !== job.current) return
    if (point) gesture.press(next,point,live.current,immediate)
    else gesture.accessible(next,live.current)
  }
  const release = (event: GestureResponderEvent) => {
    if (disabled || !focused.current || AppState.currentState !== 'active') return gesture.cancel()
    gesture.release(contact(event),event.nativeEvent.touches.length,live.current,immediate)
  }
  const hint = phase === 'speechDenied' ? t('Za diktiranje dozvolite prepoznavanje govora.') :
    (phase === 'denied' || firstRefusal) ? t('Za diktiranje dozvolite pristup mikrofonu.') :
    phase === 'unavailable' ? t('Telefon ne podržava diktiranje na ovom jeziku. Možete kucati ili koristiti mikrofon na tastaturi ako ga imate.') :
    phase === 'incomplete' ? t('Nismo dobili jasan prepis. Pokušajte ponovo ili unesite tekst.') :
    partialOnly ? t('Prepis nije potpun. Proverite tekst pre slanja.') :
    phase === 'connection' ? t('Veza za diktiranje nije dostupna. Pokušajte ponovo.') :
    undefined
  const settings = phase === 'speechDenied' || firstRefusal === 'settings' || (phase === 'denied' && !firstRefusal)
  const limit = Math.max(72, Math.min(150, height * .23))

  // View boundary. The central native responder stays mounted while its
  // icon and the two wings change. Nothing here starts a take on layout.
  const finishing = audible || confirmed
  // Switch devices can activate the same button without a screen reader.
  // Reflect the initial gesture, never offer sending midway through review.
  const [directTouch, showDirectTouch] = useState(false)
  const pressControl = (point?: Contact) => {
    if (!take) showDirectTouch(!!point && immediate)
    press(point)
  }
  const showSend = finishing && immediate && directTouch
  const pending = busy || waiting
  const control = waiting ? t('Pripremamo tekst…') : busy ? t('Učitavanje') :
    showSend ? t('Pošaljite') : finishing ? t('Završite snimanje') : t('Diktirajte tekst')
  const duration = clock(seconds)+' / '+clock(hosted ? liveSeconds : 30)
  const ring = useAnimatedStyle(() => {
    const peak = reduced || !audible ? 0 : level.get()
    return {opacity:peak * .19, transform:[{scale:1 + peak * .12}]}
  },[level,reduced,audible])
  return <View collapsable={false} testID={take ? 'dictation-panel' : undefined} style={s.panel}
    onAccessibilityEscape={dismiss}>
    {!!hint && <ScrollView style={[s.transcript,{ maxHeight:limit }]} contentContainerStyle={s.info}>
      <View style={s.note}>
        <View accessible={false} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
          <InfoIcon size={19} color={partialOnly ? color.amber : color.secondary}/>
        </View>
        <T tone="detail" muted style={s.message} accessibilityLiveRegion="polite">{hint}</T>
      </View>
      {settings && <LinkButton label={t('Otvorite podešavanja telefona')}
        onPress={() => { cancel(); void Linking.openSettings().catch(() => {}) }} />}
    </ScrollView>}
    {!!transcript && (recording || confirmed || waiting || partialOnly) &&
      <ScrollView ref={words} style={[s.transcript,{maxHeight:height < 560 ? 54 : 79}]}
        contentContainerStyle={s.words} onContentSizeChange={() => words.current?.scrollToEnd({animated:!reduced})}>
        <T testID="dictation-preview" accessibilityLiveRegion="polite">{transcript}</T>
      </ScrollView>}
    {empty && <T tone="small" muted style={s.center} accessibilityLiveRegion="polite" testID="dictation-empty">
      {t('Govor nije prepoznat.')}
    </T>}
    {audible && <View style={s.signal}>
      <View style={s.duration}>
        <View style={s.dot}/>
        <T tone="label" style={s.time} testID="dictation-time" accessibilityLabel={t('Snimanje')+' '+duration}>
          {duration}
        </T>
      </View>
      {!reduced && <VoiceTrace peaks={peaks}/>}
    </View>}
    <View style={s.row}>
      <View style={s.wing}>{take ?
        <IconButton plain icon={XIcon} size={24} style={s.cancel} label={t('Otkažite snimanje')} testID="dictation-cancel" onPress={dismiss}/>
        : leading}</View>
      <View testID={partialOnly ? 'dictation-partial' : finishing ? 'dictation-stop' : 'dictation-begin'}
        collapsable={false} accessible={!partialOnly} accessibilityRole="button"
        importantForAccessibility={partialOnly ? 'no-hide-descendants' : 'auto'} accessibilityElementsHidden={partialOnly}
        accessibilityLabel={partialOnly ? undefined : control} accessibilityLiveRegion={pending ? 'polite' : 'none'}
        accessibilityHint={pending ? undefined : !permitted ? t('Google Gemini prepisuje dok govorite.') :
          !immediate ? t('Govorite. Tekst možete ispraviti pre slanja.') : undefined}
        accessibilityState={{disabled:!enabled,busy:busy || waiting}}
        accessibilityActions={[{name:'activate'}]}
        onAccessibilityAction={event => {
          if (event.nativeEvent.actionName==='activate') pressControl()
        }}
        onStartShouldSetResponder={() => enabled}
        onResponderGrant={event => pressControl(contact(event))}
        onResponderStart={event => { if (event.nativeEvent.touches.length>1) gesture.cancel() }}
        onResponderMove={event => gesture.move(contact(event),event.nativeEvent.touches.length)}
        onResponderRelease={release}
        onResponderTerminate={gesture.cancel}
        onResponderTerminationRequest={() => true}
        style={s.trigger}>
        {!partialOnly && <View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
          {audible && !reduced && <Animated.View style={[s.ring,ring]}/>}
          <View style={[s.core,pending && s.pending,!take && disabled && s.disabled]}>
            {pending ? <View testID="dictation-waiting">
              {reduced ? <ClockIcon size={26} color={color.green}/> : <ActivityIndicator color={color.green}/>}
            </View> :
              showSend ? <ArrowUpIcon size={30} weight="bold" color={color.paper}/> :
              finishing ? <CheckIcon size={28} weight="bold" color={color.paper}/> :
              <MicrophoneIcon size={32} color={color.paper}/>}
          </View>
        </View>}
      </View>
      <View style={s.wing}>
        {!pending && <IconButton icon={KeyboardIcon} plain size={28} label={take ? t('Izmenite tekst') : t('Tastatura')}
          style={partialOnly ? s.edit : undefined} ink={partialOnly ? color.paper : color.ink}
          onPress={take ? edit : onKeyboard} testID={partialOnly ? 'dictation-edit' : take ? 'dictation-review' : 'interview-keyboard'}
          disabled={!!disabled}/>}
      </View>
    </View>
  </View>
}

// Samples stay local to this view. The newest peak is always on the right.
// A narrow screen clips old readings, never the newest one or the controls.
function VoiceTrace({ peaks }: {peaks:VoiceMeter}) {
  const [path, draw] = useState('')
  useEffect(() => {
    const trail: number[] = []
    let peak = 0
    let timer: ReturnType<typeof setTimeout> | undefined
    function advance() {
      trail.push(peak)
      peak = 0
      if (trail.length > 32) trail.shift()
      if (!trail.some(Boolean)) trail.length = 0
      draw(trail.map((value,index) => {
        if (!value) return ''
        const x = 157 - (trail.length - 1 - index) * 5
        const half = Math.round(10 * value)
        return 'M'+x+' '+(12-half)+'v'+(half*2)
      }).join(''))
      timer = trail.length ? setTimeout(advance,80) : undefined
    }
    peaks.current = value => {
      peak = Math.max(peak, boundedLevel(value))
      if (peak && timer === undefined) timer = setTimeout(advance,80)
    }
    return () => { clearTimeout(timer); peaks.current = null }
  },[peaks])
  return <View testID="dictation-meter" style={s.trace} pointerEvents="none"
    accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
    <View style={s.baseline}/>
    {!!path && <Svg width={160} height={24}>
      <Path testID="dictation-trace" d={path} stroke={color.green} strokeWidth={3} strokeLinecap="round"/>
    </Svg>}
  </View>
}

const s = StyleSheet.create({
  panel: { width:'100%', gap:4 },
  row: { flexDirection:'row', alignItems:'center', justifyContent:'center', minHeight:80, width:'100%', maxWidth:358, alignSelf:'center' },
  wing: { flex:1, alignItems:'center', justifyContent:'center' },
  trigger: { width:64, height:64, alignItems:'center', justifyContent:'center' },
  disabled: { opacity:.55 },
  cancel: { backgroundColor:color.wash, borderWidth:1, borderColor:color.line },
  edit: { backgroundColor:color.green },
  pending: { backgroundColor:color.paper, borderWidth:1, borderColor:color.line },
  core: { width:64, height:64, borderRadius:32, alignItems:'center', justifyContent:'center', backgroundColor:color.green },
  ring: { position:'absolute', width:64, height:64, borderRadius:32, backgroundColor:color.green },
  signal: { flexDirection:'row', alignItems:'center', justifyContent:'center', alignSelf:'center',
    flexWrap:'wrap', columnGap:10, width:'100%', maxWidth:294, paddingHorizontal:8, minHeight:24 },
  duration: { flexDirection:'row', alignItems:'center', gap:8, flexShrink:1 },
  dot: { width:8, height:8, borderRadius:4, backgroundColor:color.destructive },
  time: { fontVariant:['tabular-nums'], flexShrink:1 },
  trace: { flexGrow:1, flexBasis:60, maxWidth:160, height:24, overflow:'hidden', alignItems:'flex-end', justifyContent:'center' },
  baseline: { position:'absolute', width:'100%', height:1, backgroundColor:color.line },
  message: { flexShrink:1 },
  note: { flexDirection:'row', alignItems:'center', justifyContent:'center', gap:8 },
  center: { textAlign:'center', flexShrink:1 },
  transcript: { flexGrow:0 },
  words: { paddingHorizontal:10, paddingVertical:3 },
  info: { paddingHorizontal:8, paddingVertical:3 },
})

export default Dictation
