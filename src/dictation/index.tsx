import { useCallback, useEffect, useRef, useState } from 'react'
import { ActivityIndicator, AppState, Keyboard, Platform, StyleSheet, View } from 'react-native'
import Animated, { cancelAnimation, Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withRepeat, withTiming } from 'react-native-reanimated'
import { requireOptionalNativeModule } from 'expo'
import { requestRecordingPermissionsAsync, useAudioStream } from 'expo-audio'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect } from 'expo-router'
import { MicrophoneIcon, StopIcon } from 'phosphor-react-native'
import { backend } from '@/data/client'
import { useLocale } from '@/i18n'
import { Button, IconButton, LinkButton, T } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { dictationSession, type LocalSpeech, type Phase } from './session'
import { networkSpeech } from './network'
import { shouldCancel, waitForForeground } from './foreground'

type Props = { disabled?: boolean; onText(text: string): void; onBusy?(active: boolean): void }
type Session = ReturnType<typeof dictationSession>

const ios = Platform.OS === 'ios'
const native = ios || (Platform.OS === 'android' && Number(Platform.Version) >= 31)
  ? requireOptionalNativeModule<LocalSpeech>('UskociDictation') ?? undefined : undefined
const local = ios && !native?.authorizeSpeech ? undefined : native

function Listening() {
  const reduced=useReducedMotion()
  const pulse=useSharedValue(0)
  useEffect(()=>{
    if (!reduced) pulse.set(withRepeat(withTiming(1,{duration:740,easing:Easing.inOut(Easing.sin)}),-1,true))
    return ()=>cancelAnimation(pulse)
  },[pulse,reduced])
  const wave=useAnimatedStyle(()=>({opacity:.38-.26*pulse.get(),transform:[{scale:1+.34*pulse.get()}]}))
  return <View style={s.voice}>
    <Animated.View style={[s.halo,wave]} />
    <View style={s.center}><MicrophoneIcon size={32} color={color.paper} weight="fill"/></View>
  </View>
}

// Dictation produces editable text only. It has no relationship to sending
// a voice message to another person or publishing an interview turn.
export function Dictation({ disabled, onText, onBusy }: Props) {
  const { t, language } = useLocale()
  const [phase, setPhase] = useState<Phase>()
  const [seconds, setSeconds] = useState(0)
  const job = useRef<Session | null>(null)
  const [partial, preview] = useState('')
  const sessionId = useRef<string | undefined>(undefined)
  useEffect(() => {
    const sub = local?.addListener?.('onPreview', event => {
      if (event.id === sessionId.current && job.current?.phase()==='device' && AppState.currentState==='active')
        preview(event.text.slice(0,1200))
    })
    return () => sub?.remove()
  }, [])
  const streamOwner = useRef<string | undefined>(undefined)
  const callbacks = useRef({ onText, onBusy })
  callbacks.current = { onText, onBusy }
  const { stream } = useAudioStream({
    channels: 1, sampleRate: 16000, encoding: 'int16',
    onBuffer: frame => job.current?.buffer(frame),
  })
  const recording = phase === 'device' || phase === 'capture'
  useEffect(() => {
    if (!recording) return
    const start = Date.now()
    setSeconds(0)
    const timer = setInterval(() => setSeconds(Math.min(30, Math.floor((Date.now() - start) / 1000))),250)
    return () => clearInterval(timer)
  },[recording])

  const cancel = useCallback(() => job.current?.cancel(),[])
  useFocusEffect(useCallback(() => {
    const state = AppState.addEventListener('change', value => {
      if (shouldCancel(value,job.current?.phase(),ios)) cancel()
    })
    const { data } = backend().auth.onAuthStateChange(action => {
      if (action === 'SIGNED_OUT' || action === 'SIGNED_IN') cancel()
    })
    return () => {
      state.remove()
      data.subscription.unsubscribe()
      cancel()
    }
  },[cancel,language]))

  function begin() {
    if (disabled || job.current || AppState.currentState !== 'active') return
    Keyboard.dismiss()
    const id = randomUUID()
    sessionId.current = id
    preview('')
    setSeconds(0)
    const active: Session = dictationSession({
      id, language, local, remote: networkSpeech(),
      permission: async () => (await requestRecordingPermissionsAsync()).granted,
      foreground: signal => waitForForeground(AppState,signal,ios),
      start: async () => {
        if (streamOwner.current) throw Error('BUSY')
        streamOwner.current = id
        await stream.start()
      },
      stop: () => {
        if (streamOwner.current !== id) return
        streamOwner.current = undefined
        stream.stop()
      },
      render: next => { if (job.current === active) setPhase(next) },
      close: text => {
        if (job.current !== active) return
        sessionId.current = undefined
        preview('')
        job.current = null
        setPhase(undefined)
        callbacks.current.onBusy?.(false)
        if (text && AppState.currentState === 'active') callbacks.current.onText(text)
      },
    })
    job.current = active
    callbacks.current.onBusy?.(true)
    void active.begin().catch(active.cancel)
  }

  const closeOnly = phase === 'denied' || phase === 'speechDenied' || phase === 'unavailable' || phase === 'incomplete'
  return <>
    <IconButton plain label={t('Diktirajte tekst')} testID="dictation-begin" icon={MicrophoneIcon}
      ink={color.paper} style={s.trigger} size={26} disabled={disabled || !!phase} onPress={begin} />
    <Sheet title={t('Diktiranje')} visible={!!phase} onClose={cancel} testID="dictation-sheet">
      {recording ? <>
        <Listening/>
        <T tone="price" style={s.timer}>0:{String(seconds).padStart(2,'0')}</T>
        {partial ? <T style={s.transcript} testID="dictation-preview">{partial}</T> :
          <T style={s.timer} accessibilityLiveRegion="polite">{t('Govorite. Tekst možete ispraviti pre slanja.')}</T>}
        <Button label={t('Završite snimanje')} icon={StopIcon} testID="dictation-stop" onPress={() => job.current?.stop()} />
      </> : phase === 'consent' ? <>
        <T>{t('Na telefonu nema prepisa za ovaj jezik. Možete snimiti do 30 sekundi i zatim izabrati da li da pošaljete snimak servisu Google Gemini. USKOČI ne čuva snimak.')}</T>
        <Button label={t('Snimite za prepis')} testID="dictation-record"
          onPress={() => { void job.current?.record().catch(cancel) }} />
      </> : phase === 'recorded' ? <>
        <T>{t('Da li želite da Google Gemini pretvori snimak u tekst? Tekst ćete moći da ispravite.')}</T>
        <Button label={t('Pošaljite na prepis')} testID="dictation-transcribe"
          onPress={() => { void job.current?.send().catch(cancel) }} />
      </> : phase === 'unavailable' ? <T>{t('Telefon ne podržava diktiranje na ovom jeziku. Možete kucati ili koristiti mikrofon na tastaturi ako ga imate.')}</T>
        : phase === 'incomplete' ? <T>{t('Nismo dobili jasan prepis. Pokušajte ponovo ili unesite tekst.')}</T>
        : phase === 'speechDenied' || phase === 'speechPermission' ? <T>{t('Za diktiranje dozvolite prepoznavanje govora.')}</T>
        : phase === 'denied' || phase === 'permission' ? <T>{t('Za diktiranje dozvolite pristup mikrofonu.')}</T>
        : <View style={s.pending}>
          <ActivityIndicator color={color.green} />
          <T muted accessibilityLiveRegion="polite">{phase === 'waiting' || phase === 'sending' ?
            t('Pripremamo tekst…') : t('Učitavanje')}</T>
        </View>}
      <LinkButton label={closeOnly || phase === 'consent' || phase === 'sending' ? t('Zatvorite') : t('Otkažite snimanje')}
        testID="dictation-cancel" onPress={cancel} />
    </Sheet>
  </>
}

const s = StyleSheet.create({
  trigger: { backgroundColor:color.green },
  voice:{alignSelf:'center',alignItems:'center',justifyContent:'center',height:106,width:106},
  halo:{position:'absolute',width:76,height:76,borderRadius:38,backgroundColor:color.green},
  center:{width:62,height:62,borderRadius:31,backgroundColor:color.green,alignItems:'center',justifyContent:'center'},
  timer:{textAlign:'center',fontVariant:['tabular-nums']},
  transcript:{backgroundColor:color.tint,padding:14,borderRadius:18,lineHeight:25},
  pending: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 46 },
})

export default Dictation
