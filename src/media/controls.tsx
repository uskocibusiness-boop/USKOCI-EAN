import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { ActivityIndicator, AppState, Platform, StyleSheet, View, type ImageStyle, type StyleProp } from 'react-native'
import { Image } from 'expo-image'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect, useIsFocused } from 'expo-router'
import {
  RecordingPresets, requestRecordingPermissionsAsync, setAudioModeAsync,
  useAudioPlayer, useAudioPlayerStatus, useAudioRecorder,
  type RecordingOptions, type RecordingStatus,
} from 'expo-audio'
import { MicrophoneIcon, PauseIcon, PlayIcon, StopIcon, XIcon } from 'phosphor-react-native'
import { backend } from '@/data/client'
import { waitForForeground } from '@/dictation/foreground'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { IconButton, Notice, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { clearLocal, discardMedia, loadPrivateFile, mediaSession, pickPhoto, uploadVoice } from './client'
import { voiceLimit, type PhotoKind } from '../../supabase/functions/media/format'

type Ready = { onReady: (id: string) => void; disabled?: boolean }
const clock = (ms: number) => {
  const seconds = Math.max(0, Math.floor(ms / 1000))
  return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2,'0')
}

// A navigation blur, logout or Android interruption ends active operations.
// The system picker and permission dialog may temporarily cover the app.
function useBoundary(cancel: (externalDialog: boolean) => void) {
  const stop = useRef(cancel)
  stop.current = cancel
  useFocusEffect(useCallback(() => {
    const blur = AppState.addEventListener('blur',() => stop.current(true))
    const state = AppState.addEventListener('change',next => {
      if (next !== 'active') stop.current(true)
    })
    const { data } = backend().auth.onAuthStateChange(event => {
      if (event === 'SIGNED_OUT' || event === 'SIGNED_IN') stop.current(false)
    })
    return () => {
      blur.remove()
      state.remove()
      data.subscription.unsubscribe()
      stop.current(false)
    }
  },[]))
}

export function PhotoButton({ kind, onReady, label, disabled, compact = false, onBusyChange }: Ready & {
  kind: PhotoKind; label?: string; compact?: boolean; onBusyChange?: (busy: boolean) => void
}) {
  const t = useT()
  const text = label ?? t('Dodajte fotografiju')
  const job = useRef<AbortController | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(false)
  useBoundary(dialog => { if (!dialog) job.current?.abort() })
  const choose = async () => {
    if (job.current || disabled) return
    const current = new AbortController()
    job.current = current
    setBusy(true)
    onBusyChange?.(true)
    setError(false)
    try {
      const id = await pickPhoto(kind,current.signal)
      if (id && !current.signal.aborted) onReady(id)
      else if (id) void discardMedia(id).catch(() => {})
    } catch {
      if (!current.signal.aborted) setError(true)
    } finally {
      job.current = null
      setBusy(false)
      onBusyChange?.(false)
    }
  }
  return <View style={styles.column}>
    <Touch style={[styles.choose, compact ? styles.compact : null]} disabled={busy || disabled}
      accessibilityLabel={text} accessibilityState={{ busy }} onPress={choose} testID="media-pick-photo">
      {busy ? <ActivityIndicator color={color.green} /> : <Art name="camera" size={compact ? 29 : 36} />}
      {!compact && <T tone="action" ink={color.green} style={styles.label}>{text}</T>}
    </Touch>
    {error && <Notice text={t('Ne možemo da dodamo fotografiju. Pokušajte ponovo.')} />}
  </View>
}

export function MediaPhoto({ mediaId, label, style, fallback, fit = 'cover' }: {
  mediaId: string; label: string; style?: StyleProp<ImageStyle>; fallback?: ReactNode; fit?: 'cover' | 'contain'
}) {
  const t = useT()
  const focused = useIsFocused()
  const [active, setActive] = useState(AppState.currentState === 'active')
  const [epoch, rotate] = useState(0)
  const [image, show] = useState<{ id: string; uri: string }>()
  const [failed, fail] = useState(false)
  useEffect(() => {
    const state = AppState.addEventListener('change',next => setActive(next === 'active'))
    const { data } = backend().auth.onAuthStateChange((event,session) => {
      if (event === 'SIGNED_OUT' || event === 'SIGNED_IN') {
        show(undefined)
        rotate(value => value + 1)
        setActive(!!session && AppState.currentState === 'active')
      }
    })
    return () => {
      state.remove()
      data.subscription.unsubscribe()
    }
  },[])
  useEffect(() => {
    const current = new AbortController()
    let path: string | undefined
    show(undefined)
    fail(false)
    if (focused && active) {
      void loadPrivateFile(mediaId,false,current.signal).then(uri => {
        if (current.signal.aborted) return clearLocal(uri)
        path = uri
        show({ id: mediaId, uri })
      }).catch(() => { if (!current.signal.aborted) fail(true) })
    }
    return () => {
      current.abort()
      clearLocal(path)
    }
  },[mediaId,focused,active,epoch])
  if (failed) return fallback ?? <T tone="small" muted>{t('Fotografija nije dostupna.')}</T>
  if (!image || image.id !== mediaId || !active || !focused) {
    return <View style={[styles.placeholder,style]}>
      {fallback ?? <ActivityIndicator color={color.green} />}
    </View>
  }
  return <Image source={{ uri: image.uri }} style={style} accessible accessibilityLabel={label}
    cachePolicy="none" contentFit={fit} recyclingKey={image.uri} onError={() => fail(true)} />
}

const settings: RecordingOptions = {
  ...RecordingPresets.HIGH_QUALITY,
  directory: 'cache', sampleRate: 44100, numberOfChannels: 1, bitRate: 96000,
  android: { outputFormat: 'mpeg4', audioEncoder: 'aac', maxFileSize: voiceLimit },
}

type Capture = {
  controller: AbortController
  phase: 'permission' | 'starting' | 'recording' | 'stopping' | 'upload'
  session?: Awaited<ReturnType<typeof mediaSession>>
  file: string
  started: number
}

export function VoiceRecorder({ onReady, disabled, onBusy }: Ready & { onBusy?: (busy: boolean) => void }) {
  const t = useT()
  const [mode, setMode] = useState<'idle' | 'working' | 'recording'>('idle')
  const [problem, setProblem] = useState<'permission' | 'recording'>()
  const capture = useRef<Capture | null>(null)
  const started = useRef(false)
  const event = useRef<(status: RecordingStatus) => void>(() => {})
  const recorder = useAudioRecorder(settings, status => event.current(status))
  const [elapsed, setElapsed] = useState(0)
  const callbacks = useRef({ onReady,onBusy })
  callbacks.current = { onReady,onBusy }

  function release(job: Capture) {
    clearLocal(job.file)
    if (capture.current !== job) return
    capture.current = null
    started.current = false
    if (job.phase !== 'permission') void setAudioModeAsync({ allowsRecording: false }).catch(() => {})
    setMode('idle')
    callbacks.current.onBusy?.(false)
  }

  async function cancel(dialog = false) {
    const job = capture.current
    if (!job || (dialog && job.phase === 'permission')) return
    job.controller.abort()
    // Start, stop and upload each release their own job after the pending call.
    if (job.phase !== 'recording') return
    job.phase = 'stopping'
    setMode('working')
    try { await recorder.stop() } catch { /* Interrupted recorder. */ }
    release(job)
  }
  useBoundary(dialog => {
    // On iOS a permission sheet is inactive. A trip to the background cancels the request.
    void cancel(dialog && (Platform.OS !== 'ios' || AppState.currentState === 'inactive'))
  })

  useEffect(() => {
    if (mode !== 'recording') return
    const timer = setInterval(() => {
      const job = capture.current
      if (!job || job.phase !== 'recording') return
      const status = recorder.getStatus()
      if (status.isRecording) setElapsed(status.durationMillis)
      else if (Date.now() - job.started > 500) {
        // An audio-focus interruption may pause Android's native recorder
        // without causing a navigation event. Do not resume or send it.
        setProblem('recording')
        void cancel()
      }
    },400)
    return () => clearInterval(timer)
  },[mode,recorder])

  async function finish(job: Capture, automatic = false) {
    if (job.phase !== 'recording' || capture.current !== job) return
    job.phase = 'stopping'
    setMode('working')
    try {
      if (!automatic) await recorder.stop()
      if (job.controller.signal.aborted || !job.session) return
      job.phase = 'upload'
      const id = await uploadVoice(job.file,job.session,job.controller.signal)
      if (job.controller.signal.aborted) void discardMedia(id).catch(() => {})
      else callbacks.current.onReady(id)
    } catch {
      if (!job.controller.signal.aborted) setProblem('recording')
    } finally { release(job) }
  }

  event.current = status => {
    const job = capture.current
    if (!job || job.phase !== 'recording' || (status.url && status.url !== job.file)) return
    if (status.isFinished && !status.hasError && Date.now() - job.started >= 118_000) {
      void finish(job,true)
    } else if (status.isFinished || status.hasError) {
      job.controller.abort()
      setProblem('recording')
      release(job)
    }
  }

  async function start() {
    if (disabled || started.current) return
    started.current = true
    callbacks.current.onBusy?.(true)
    setProblem(undefined)
    setMode('working')
    const job: Capture = { controller: new AbortController(), phase: 'permission', file: '', started: 0 }
    capture.current = job
    try {
      job.session = await mediaSession()
      if (job.controller.signal.aborted || AppState.currentState !== 'active') return
      const permission = await requestRecordingPermissionsAsync()
      if (!permission.granted) {
        setProblem('permission')
        return
      }
      if (!await waitForForeground(AppState,job.controller.signal,Platform.OS === 'ios')
        || job.controller.signal.aborted || AppState.currentState !== 'active') return
      job.phase = 'starting'
      await setAudioModeAsync({
        allowsRecording: true, allowsBackgroundRecording: false,
        shouldPlayInBackground: false, interruptionMode: 'doNotMix',
      })
      if (job.controller.signal.aborted) return
      await recorder.prepareToRecordAsync({ ...settings,fileName: 'uskoci-media-' + randomUUID() })
      job.file = recorder.uri ?? ''
      if (job.controller.signal.aborted || !job.file || AppState.currentState !== 'active') {
        await recorder.stop()
        return
      }
      // Leave room for the encoder's final AAC packet under the two-minute limit.
      job.started = Date.now()
      setElapsed(0)
      recorder.record({ forDuration: 119.75 })
      job.phase = 'recording'
      setMode('recording')
    } catch {
      if (!job?.controller.signal.aborted) setProblem('recording')
    } finally {
      if (job.phase !== 'recording') release(job)
    }
  }

  return <View style={styles.column}>
    <View style={styles.row}>
      {mode === 'idle' && <IconButton icon={MicrophoneIcon} label={t('Snimite glasovnu poruku')}
        onPress={start} disabled={disabled} testID="voice-record" />}
      {mode === 'working' && <ActivityIndicator color={color.green} style={styles.compact} />}
      {mode === 'recording' && <>
        <IconButton icon={XIcon} label={t('Otkažite snimanje')} onPress={() => void cancel()}
          testID="voice-cancel" />
        <View style={styles.dot} />
        <T tone="action" ink={color.danger}>{clock(elapsed)} / 2:00</T>
        <IconButton icon={StopIcon} ink={color.danger} label={t('Završite snimanje')}
          testID="voice-stop" onPress={() => { if (capture.current) void finish(capture.current) }} />
      </>}
    </View>
    {problem && <Notice text={problem === 'permission'
      ? t('Dozvolite mikrofon za snimanje glasovne poruke.') : t('Snimanje je prekinuto. Pokušajte ponovo.')} />}
  </View>
}

export function VoicePlayer({ mediaId, durationMs }: { mediaId: string; durationMs?: number | null }) {
  const t = useT()
  const player = useAudioPlayer(null,{ updateInterval: 250 })
  const status = useAudioPlayerStatus(player)
  const current = useRef<AbortController | null>(null)
  const file = useRef<string | null>(null)
  const pausedAt = useRef(0)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(false)
  const stop = useCallback((pause = false) => {
    current.current?.abort()
    current.current = null
    setBusy(false)
    try {
      pausedAt.current = pause ? player.currentTime : 0
      player.pause()
      player.replace(null)
    } catch { /* Unmounted player. */ }
    clearLocal(file.current)
    file.current = null
  },[player])
  useBoundary(() => stop())
  useEffect(() => {
    setError(false)
    return () => stop()
  },[mediaId,stop])
  useEffect(() => {
    if (status.error && file.current) {
      stop()
      setError(true)
    } else if (status.didJustFinish) stop()
  },[status.didJustFinish,status.error,stop])

  async function play() {
    if (status.playing || file.current) return stop(true)
    if (current.current) return
    const job = new AbortController()
    current.current = job
    setBusy(true)
    setError(false)
    try {
      const uri = await loadPrivateFile(mediaId,true,job.signal)
      if (job.signal.aborted) return clearLocal(uri)
      file.current = uri
      player.replace({ uri })
      if (pausedAt.current) await player.seekTo(pausedAt.current)
      if (!job.signal.aborted) player.play()
    } catch {
      if (!job.signal.aborted) {
        stop()
        setError(true)
      }
    } finally {
      if (current.current === job) {
        current.current = null
        setBusy(false)
      }
    }
  }
  const playing = status.playing || status.isBuffering
  const elapsed = Math.max(0,playing ? status.currentTime : pausedAt.current)
  const duration = durationMs ?? status.duration * 1000
  return <View style={styles.column}>
    <View style={styles.row}>
      <IconButton icon={playing ? PauseIcon : PlayIcon} ink={color.green}
        label={playing ? t('Pauzirajte glasovnu poruku') : t('Pustite glasovnu poruku')}
        disabled={busy} onPress={play} testID="voice-play" />
      {busy ? <ActivityIndicator color={color.green} /> :
        <T tone="detail">{clock(elapsed * 1000)}{duration > 0 ? ' / ' + clock(duration) : ''}</T>}
    </View>
    {error && <Notice text={t('Glasovna poruka nije dostupna.')} />}
  </View>
}

const styles = StyleSheet.create({
  column: { gap: 6, flexShrink: 1 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 9, flexWrap: 'wrap' },
  choose: {
    flexDirection: 'row', minHeight: 54, alignItems: 'center', justifyContent: 'center',
    gap: 10, paddingHorizontal: 14, paddingVertical: 8, backgroundColor: color.tint, borderRadius: 16,
  },
  compact: { minHeight: 46, width: 46, paddingHorizontal: 0, borderRadius: 23 },
  label: { flexShrink: 1 },
  placeholder: { justifyContent: 'center', alignItems: 'center', overflow: 'hidden' },
  dot: { width: 8, height: 8, borderRadius: 4, backgroundColor: color.danger },
})
