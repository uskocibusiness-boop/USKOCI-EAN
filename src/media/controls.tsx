import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { ActivityIndicator, AppState, Linking, Platform, StyleSheet, View, type ImageStyle, type StyleProp } from 'react-native'
import { Image } from 'expo-image'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect, useIsFocused } from 'expo-router'
import {
  RecordingPresets, getRecordingPermissionsAsync, requestRecordingPermissionsAsync, setAudioModeAsync,
  useAudioPlayer, useAudioPlayerStatus, useAudioRecorder,
  type RecordingOptions, type RecordingStatus,
} from 'expo-audio'
import { ArrowsClockwiseIcon, ImageIcon, MicrophoneIcon, PauseIcon, PlayIcon, StopIcon, XIcon } from '@/ui/icons'
import { backend } from '@/data/client'
import { Failure } from '@/data/rpc'
import { explain } from '@/data/errors'
import { waitForForeground } from '@/dictation/foreground'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { clearLocal, discardMedia, loadPrivateFile, mediaSession, PhotoBytesExceeded, pickPhotos, uploadVoice } from './client'
import { usePhotoVisibility, visiblePhotos } from './visible-photos'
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

type PhotoButtonProps = {
  label?: string; compact?: boolean; disabled?: boolean; onBusyChange?: (busy: boolean) => void
  onPhotoError?: (message?: string) => void
} & ({ kind: PhotoKind; onReady: (id: string) => void } |
  { kind: 'TASK_PHOTO'; limit: number; maxBytes?: number; beforePick?: (proceed:()=>void)=>void
    onReady: (ids: string[], sizes: Record<string,number>) => void })

export function PhotoButton(props: PhotoButtonProps) {
  const { kind, label, disabled, compact = false, onBusyChange } = props
  const t = useT()
  const text = label ?? t('Dodajte fotografiju')
  const job = useRef<AbortController | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string>()
  const report = props.onPhotoError ?? setError
  useBoundary(dialog => { if (!dialog) job.current?.abort() })
  const choose = async () => {
    if (job.current || disabled) return
    const current = new AbortController()
    job.current = current
    setBusy(true)
    onBusyChange?.(true)
    report(undefined)
    try {
      const { ids,sizes } = await pickPhotos(kind,current.signal,'limit' in props ? props.limit : 1,
        'limit' in props ? props.maxBytes : undefined)
      if (!ids.length) return
      if (current.signal.aborted) {
        for (const id of ids) void discardMedia(id).catch(() => {})
      } else if ('limit' in props) props.onReady(ids,sizes)
      else props.onReady(ids[0]!)
    } catch (cause) {
      if (current.signal.aborted) return
      const code = cause instanceof Failure ? cause.code : undefined
      if (cause instanceof PhotoBytesExceeded) report(t('Fotografije u jednoj poruci mogu imati ukupno do 12 MB.'))
      else if (code === 'PHOTO_PICKER') report(t('Ne možemo da učitamo fotografiju iz galerije. Pokušajte ponovo.'))
      else if (code === 'PHOTO_ENCODING') report(t('Ne možemo da obradimo ovu fotografiju. Izaberite drugu.'))
      else if (code === 'SESSION_EXPIRED' || code === 'TOO_FAST' || code === 'NETWORK') report(explain(t,cause))
      else report(t('Fotografija nije poslata. Pokušajte ponovo.'))
    } finally {
      job.current = null
      setBusy(false)
      onBusyChange?.(false)
    }
  }
  const request = 'beforePick' in props ? props.beforePick : undefined
  return <View style={styles.column}>
    <Touch style={[styles.choose, compact ? styles.compact : null]} disabled={busy || disabled}
      accessibilityLabel={text} accessibilityState={{ busy }} onPress={request ? ()=>request(choose) : choose}
      testID="media-pick-photo">
      {busy ? <ActivityIndicator color={color.green} /> : <Art name="camera" size={compact ? 29 : 36} />}
      {!compact && <T tone="action" ink={color.green} style={styles.label}>{text}</T>}
    </Touch>
    {error && <Notice text={error}/>}
  </View>
}

export function MediaPhoto({ mediaId, label, style, fallback, fit = 'cover', retryDownload, portraitOwner }: {
  mediaId: string; label: string; style?: StyleProp<ImageStyle>; fallback?: ReactNode; fit?: 'cover' | 'contain'
  retryDownload?:boolean; portraitOwner?:string
}) {
  const t = useT()
  const focused = useIsFocused()
  const { active, revision } = usePhotoVisibility()
  const [image, show] = useState<{ id: string; revision: number; owner?: string; uri?: string; failed?: boolean }>()
  const [attempt,reload] = useState(0)
  const current = active && image?.id === mediaId && image.revision === revision && image.owner === portraitOwner
    ? image : undefined
  // Hold an already opened own portrait during tab transitions, including
  // an in-flight request. A hidden tab never starts one on launch or resume.
  const wanted = active && (focused || !!(portraitOwner && current && !current.failed))
  useEffect(() => {
    if (!wanted) { show(undefined);return }
    let live = true
    const frame = { id:mediaId, revision, owner:portraitOwner }
    const lease = visiblePhotos.open(mediaId,portraitOwner)
    if (portraitOwner) show(frame)
    void lease.file.then(uri => {
      if (lease.valid()) show({ ...frame, uri })
    }, () => { if (live) show({ ...frame, failed:true }) })
    return () => { live = false;lease.close() }
  },[mediaId,wanted,revision,attempt,portraitOwner])
  if (wanted && current?.failed) {
    if (fallback != null) return fallback
    // A failed download must not collapse the frame and clip its remove
    // control. Small previews use an accessible icon instead of cut-off text.
    const width = StyleSheet.flatten(style)?.width
    const small = typeof width==='number' && width<100
    const message=t('Fotografija nije dostupna.')
    return <View style={[styles.placeholder,style]} accessible={small}
      accessibilityLabel={small ? label+'. '+message : undefined}>
      {small ? <ImageIcon color={color.secondary} size={18}/> :
        <T tone="small" muted style={{textAlign:'center'}}>{message}</T>}
      {retryDownload && <IconButton icon={ArrowsClockwiseIcon} label={t('Pokušajte ponovo')+', '+label}
        ink={color.green} plain onPress={()=>{show(undefined);reload(n=>n+1)}} />}
    </View>
  }
  const uri = wanted && (current?.uri ?? (portraitOwner && visiblePhotos.portrait(mediaId,portraitOwner)))
  if (!uri) {
    return <View style={[styles.placeholder,style]}>
      {fallback ?? <ActivityIndicator color={color.green} />}
    </View>
  }
  return <Image source={{ uri }} style={style} accessible accessibilityLabel={label}
    cachePolicy="none" contentFit={fit} recyclingKey={uri}
    onError={() => show(value=>value?.uri===uri ? {...value,uri:undefined,failed:true} : value)} />
}

const settings: RecordingOptions = {
  ...RecordingPresets.HIGH_QUALITY,
  directory: 'cache', sampleRate: 44100, numberOfChannels: 1, bitRate: 96000,
  android: { outputFormat: 'mpeg4', audioEncoder: 'aac', maxFileSize: voiceLimit },
}

type Capture = {
  controller: AbortController
  phase: 'checking' | 'permission' | 'starting' | 'recording' | 'stopping' | 'upload'
  session?: Awaited<ReturnType<typeof mediaSession>>
  file: string
  started: number
}

export function VoiceRecorder({ onReady, disabled, onBusy }: Ready & { onBusy?: (busy: boolean) => void }) {
  const t = useT()
  const [mode, setMode] = useState<'idle' | 'working' | 'recording'>('idle')
  const [problem, setProblem] = useState<'permission' | 'settings' | 'recording'>()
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
    if (job.phase !== 'checking' && job.phase !== 'permission')
      void setAudioModeAsync({ allowsRecording: false }).catch(() => {})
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
    if (!dialog || AppState.currentState === 'background')
      setProblem(value => value === 'recording' ? value : undefined)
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
    const job: Capture = { controller: new AbortController(), phase: 'checking', file: '', started: 0 }
    capture.current = job
    try {
      job.session = await mediaSession()
      if (job.controller.signal.aborted || AppState.currentState !== 'active') return
      let permission = await getRecordingPermissionsAsync()
      if (job.controller.signal.aborted || AppState.currentState !== 'active') return
      if (!permission.granted && permission.canAskAgain) {
        job.phase = 'permission'
        permission = await requestRecordingPermissionsAsync()
      }
      if (!await waitForForeground(AppState,job.controller.signal,Platform.OS === 'ios')
        || job.controller.signal.aborted || AppState.currentState !== 'active') return
      if (!permission.granted) {
        setProblem(permission.canAskAgain ? 'permission' : 'settings')
        return
      }
      job.phase = 'starting'
      await setAudioModeAsync({
        allowsRecording: true, playsInSilentMode: true, allowsBackgroundRecording: false,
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
    {problem === 'settings' ? <Sheet visible title={t('Glasovna poruka')} onClose={() => setProblem(undefined)}
      testID="voice-permission" unmountOnClose>
      <T>{t('Dozvolite mikrofon za snimanje glasovne poruke.')}</T>
      <Button label={t('Otvorite podešavanja telefona')} variant="secondary" testID="voice-settings"
        onPress={() => { setProblem(undefined); void Linking.openSettings().catch(() => {}) }} />
      <LinkButton label={t('Odustanite')} testID="voice-dismiss" onPress={() => setProblem(undefined)} />
    </Sheet> : problem && <Notice text={problem === 'permission'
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
  // A valid sub-second recording must not look like an empty file.
  const total = duration > 0 ? clock(Math.max(1000,duration)) : ''
  return <View style={styles.column}>
    <View style={styles.row}>
      <IconButton icon={playing ? PauseIcon : PlayIcon} ink={color.green}
        label={playing ? t('Pauzirajte glasovnu poruku') : t('Pustite glasovnu poruku')}
        disabled={busy} onPress={play} testID="voice-play" />
      {busy ? <ActivityIndicator color={color.green} /> :
        <T tone="detail">{clock(elapsed * 1000)}{total ? ' / ' + total : ''}</T>}
    </View>
    {error && <Notice text={t('Glasovna poruka nije dostupna.')} />}
  </View>
}

const styles = StyleSheet.create({
  column: { gap: 6, flexShrink: 1 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 9, flexWrap: 'wrap' },
  choose: {
    flexDirection: 'row', flexWrap: 'wrap', minHeight: 54, alignItems: 'center', justifyContent: 'center',
    gap: 10, paddingHorizontal: 14, paddingVertical: 8, backgroundColor: color.tint, borderRadius: 16,
  },
  compact: { minHeight: 46, width: 46, paddingHorizontal: 0, borderRadius: 23 },
  label: { maxWidth: '100%', flexShrink: 1, textAlign: 'center' },
  placeholder: { justifyContent: 'center', alignItems: 'center', overflow: 'hidden' },
  dot: { width: 8, height: 8, borderRadius: 4, backgroundColor: color.danger },
})
