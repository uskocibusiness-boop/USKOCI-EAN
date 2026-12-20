import { useCallback, useEffect, useRef, useState } from 'react'
import { ActivityIndicator, AppState, Keyboard, Platform, StyleSheet, View } from 'react-native'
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

// Dictation produces editable text only. It has no relationship to sending
// a voice message to another person or publishing an interview turn.
export function Dictation({ disabled, onText, onBusy }: Props) {
  const { t, language } = useLocale()
  const [phase, setPhase] = useState<Phase>()
  const [seconds, setSeconds] = useState(0)
  const job = useRef<Session | null>(null)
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
      ink={color.green} disabled={disabled || !!phase} onPress={begin} />
    <Sheet title={t('Diktiranje')} visible={!!phase} onClose={cancel} testID="dictation-sheet">
      {recording ? <>
        <View style={s.mic}>
          <MicrophoneIcon size={24} color={color.danger} weight="fill" />
          <T tone="price">0:{String(seconds).padStart(2,'0')}</T>
        </View>
        <T accessibilityLiveRegion="polite">{t('Govorite. Tekst možete ispraviti pre slanja.')}</T>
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
  mic: { flexDirection: 'row', gap: 10, backgroundColor: color.blush, alignItems: 'center',
    alignSelf: 'flex-start', borderRadius: 20, paddingVertical: 9, paddingHorizontal: 15 },
  pending: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 46 },
})

export default Dictation
