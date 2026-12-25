import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { ActivityIndicator, AppState, Linking, Platform, StyleSheet, View, type ImageStyle, type StyleProp } from 'react-native'
import { Image } from 'expo-image'
import type { ImageRef } from 'expo-image-manipulator'
import { randomUUID } from 'expo-crypto'
import { useFocusEffect, useIsFocused } from 'expo-router'
import {
  RecordingPresets, getRecordingPermissionsAsync, requestRecordingPermissionsAsync, setAudioModeAsync,
  useAudioPlayer, useAudioPlayerStatus, useAudioRecorder,
  type RecordingOptions, type RecordingStatus,
} from 'expo-audio'
import { ArrowsClockwiseIcon, ImageIcon, MicrophoneIcon, PauseIcon, PlayIcon, PlusIcon, XIcon } from '@/ui/icons'
import { backend } from '@/data/client'
import { Failure } from '@/data/rpc'
import { explain } from '@/data/errors'
import { waitForForeground } from '@/dictation/foreground'
import { levelFromDB } from '@/dictation/level'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Button, IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Sheet, useBack } from '@/ui/page'
import { RecordingBar } from '@/ui/recording'
import { color } from '@/ui/theme'
import { clearLocal, discardMedia, loadPrivateFile, mediaSession, PhotoBytesExceeded, pickPhotos, uploadVoice } from './client'
import { usePhotoVisibility, visiblePhotos } from './visible-photos'
import { voiceLimit, type PhotoKind } from '../../supabase/functions/media/format'

type Ready = { onReady: (id: string, durationMs: number) => void; disabled?: boolean }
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
  label?: string; compact?: boolean; tile?: number; plus?: boolean; testID?: string; disabled?: boolean; onBusyChange?: (busy: boolean) => void
  onPhotoError?: (message?: string) => void
} & ({ kind: PhotoKind; onReady: (id: string) => void } |
  { kind: 'TASK_PHOTO'; limit: number; maxBytes?: number; beforePick?: (proceed:()=>void)=>void
    onReady: (ids: string[], sizes: Record<string,number>) => void })

export function PhotoButton(props: PhotoButtonProps) {
  const { kind, label, disabled, compact = false, tile, plus, onBusyChange } = props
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
    <Touch style={[styles.choose, compact && styles.compact, tile ? [styles.addTile,{width:tile,height:tile}] : null,plus && styles.plus]}
      disabled={busy || disabled}
      accessibilityLabel={text} accessibilityState={{ busy }} onPress={request ? ()=>request(choose) : choose}
      testID={props.testID ?? 'media-pick-photo'}>
      {busy ? <ActivityIndicator color={color.green} /> : tile || plus ? <PlusIcon size={plus ? 24 : 30} color={color.green}/> :
        <Art name="camera" size={compact ? 29 : 36} />}
      {!tile && !plus && !compact && <T tone="action" ink={color.green} style={styles.label}>{text}</T>}
    </Touch>
    {error && <Notice text={error}/>}
  </View>
}

// Only mounted failed readers wait for a successful peer. No file or URI is cached here.
const failedPhotoReaders = new Set<(id:string, revision:number, owner?:string) => void>()

export function MediaPhoto({ mediaId, label, style, fallback, fit = 'cover', retryDownload, portraitViewer, ownPortrait, deferred }: {
  mediaId: string; label: string; style?: StyleProp<ImageStyle>; fallback?: ReactNode; fit?: 'cover' | 'contain'
  retryDownload?:boolean; portraitViewer?:string; ownPortrait?:boolean; deferred?:boolean
}) {
  const t = useT()
  const focused = useIsFocused()
  const { active, revision } = usePhotoVisibility()
  const [image, show] = useState<{ id: string; revision: number; owner?: string; uri?: string | ImageRef; failed?: boolean }>()
  const [attempt,reload] = useState(0)
  const current = active && image?.id === mediaId && image.revision === revision && image.owner === portraitViewer
    ? image : undefined
  // Keep the outgoing frame during navigation and claim any warm portrait
  // immediately, even in a row that has not reported its visibility yet.
  const warm = active && portraitViewer ? visiblePhotos.portrait(mediaId,portraitViewer) : undefined
  const wanted = active && ((focused && !deferred) || !!warm)
  useEffect(() => {
    if (!wanted) { show(undefined);return }
    let live = true
    const frame = { id:mediaId, revision, owner:portraitViewer }
    function attach() {
      const lease = visiblePhotos.open(mediaId,portraitViewer,ownPortrait)
      void lease.file.then(uri => {
        if (!lease.valid()) return
        for (const recover of failedPhotoReaders) recover(mediaId,revision,portraitViewer)
        show({ ...frame, uri })
      }, () => {
        if (!live) return
        failedPhotoReaders.add(rejoin)
        show({ ...frame, failed:true })
      })
      return lease
    }
    let currentLease = attach()
    function rejoin(id:string, generation:number, owner?:string) {
      if (!live || id!==mediaId || generation!==revision || owner!==portraitViewer) return
      failedPhotoReaders.delete(rejoin)
      currentLease.close()
      // Claim the same live file before the enlarged view can close.
      currentLease = attach()
    }
    return () => {
      live = false
      failedPhotoReaders.delete(rejoin)
      currentLease.close()
    }
  },[mediaId,wanted,revision,attempt,portraitViewer,ownPortrait])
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
  const source = (wanted && current?.uri) || warm
  if (!source) {
    if (portraitViewer && !deferred) {
      // A known portrait is being decoded. Initials mean no picture or a
      // failed request, never a frame in between two copies of the same face.
      return <View style={[styles.placeholder,style]} accessible accessibilityLabel={label}/>
    }
    return <View style={[styles.placeholder,style]}>
      {fallback ?? <ActivityIndicator color={color.green} />}
    </View>
  }
  return <Image source={typeof source === 'string' ? {uri:source} : source} style={style}
    accessible accessibilityLabel={label} cachePolicy="none" contentFit={fit}
    recyclingKey={typeof source === 'string' ? source : portraitViewer+':'+mediaId}
    onError={() => {
      if (portraitViewer) visiblePhotos.forget(mediaId,portraitViewer,source)
      show(value=>value?.uri===source ? {...value,uri:undefined,failed:true} : value)
    }}/>
}

const settings: RecordingOptions = {
  ...RecordingPresets.HIGH_QUALITY,
  isMeteringEnabled: true,
  directory: 'cache', sampleRate: 44100, numberOfChannels: 1, bitRate: 96000,
  android: { outputFormat: 'mpeg4', audioEncoder: 'aac', maxFileSize: voiceLimit },
}

type Capture = {
  controller: AbortController
  phase: 'checking' | 'permission' | 'starting' | 'recording' | 'stopping' | 'upload'
  session?: Awaited<ReturnType<typeof mediaSession>>
  file: string
  started: number
  duration: number
  signal?: boolean
  permissionPaused?: boolean
}

export function VoiceRecorder({ onReady, disabled, onBusy }: Ready & { onBusy?: (busy: boolean) => void }) {
  const t = useT()
  const [mode, setMode] = useState<'idle' | 'ready' | 'working' | 'recording' | 'preparing'>('idle')
  const [problem, setProblem] = useState<'permission' | 'settings' | 'recording' | 'empty'>()
  const capture = useRef<Capture | null>(null)
  const wave = useRef<((level: number) => void) | null>(null)
  const started = useRef(false)
  const event = useRef<(status: RecordingStatus) => void>(() => {})
  const recorder = useAudioRecorder(settings, status => event.current(status))
  const [elapsed, setElapsed] = useState(0)
  const callbacks = useRef({ onReady,onBusy })
  callbacks.current = { onReady,onBusy }

  function release(job: Capture, ready = false) {
    clearLocal(job.file)
    if (capture.current !== job) return
    capture.current = null
    started.current = false
    if (job.phase !== 'checking' && job.phase !== 'permission' && job.phase !== 'upload')
      void setAudioModeAsync({ allowsRecording: false }).catch(() => {})
    setMode(ready ? 'ready' : 'idle')
    if (!ready) callbacks.current.onBusy?.(false)
  }

  async function cancel(dialog = false) {
    const job = capture.current
    if (!job && mode === 'ready') {
      setMode('idle')
      callbacks.current.onBusy?.(false)
    }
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
    // Android can pause the activity while asking for permission. Keep only
    // the answer. After a pause even a grant requires a fresh tap to record.
    const job = capture.current
    if (dialog && Platform.OS === 'android' && AppState.currentState === 'background' && job?.phase === 'permission') {
      job.permissionPaused = true
      return
    }
    void cancel(dialog && AppState.currentState !== 'background')
  })
  useBack(mode !== 'idle' ? () => void cancel() : undefined)
  useEffect(() => { if (disabled) void cancel() }, [disabled])

  // Expo provides dBFS on supported platforms. Do not reject a quiet voice
  // for falling below the visible waveform or require hardware metering.
  function sample(job: Capture) {
    try {
      const status = recorder.getStatus()
      if (status.mediaServicesDidReset || !status.isRecording) return false
      if (Number.isFinite(status.durationMillis)) job.duration = status.durationMillis
      if (typeof status.metering === 'number' && Number.isFinite(status.metering)) {
        job.signal = job.signal || status.metering > -160
        wave.current?.(levelFromDB(status.metering))
      }
      return true
    } catch { return false }
  }

  useEffect(() => {
    if (mode !== 'recording') return
    const timer = setInterval(() => {
      const job = capture.current
      if (!job || job.phase !== 'recording') return
      if (sample(job)) setElapsed(Math.floor(job.duration / 1000))
      else if (Date.now() - job.started > 500) {
        // An audio-focus interruption may pause Android's native recorder
        // without causing a navigation event. Do not resume or send it.
        setProblem('recording')
        void cancel()
      }
    },100)
    return () => clearInterval(timer)
  },[mode,recorder])

  async function finish(job: Capture, automatic = false) {
    if (job.phase !== 'recording' || capture.current !== job) return
    if (AppState.currentState !== 'active' || (!automatic && !sample(job))) {
      setProblem('recording')
      return cancel()
    }
    job.phase = 'stopping'
    setMode('preparing')
    try {
      if (!automatic) await recorder.stop()
      if (job.controller.signal.aborted || !job.session || AppState.currentState !== 'active') return
      if (job.duration <= 0 || job.signal === false) {
        setProblem('empty')
        return
      }
      job.phase = 'upload'
      await setAudioModeAsync({ allowsRecording:false }).catch(() => {})
      if (job.controller.signal.aborted || AppState.currentState !== 'active') return
      const {id,durationMs} = await uploadVoice(job.file,job.session,job.controller.signal)
      if (job.controller.signal.aborted || AppState.currentState !== 'active') void discardMedia(id).catch(() => {})
      else if (id) callbacks.current.onReady(id,durationMs)
      else setProblem('recording')
    } catch {
      if (!job.controller.signal.aborted) setProblem('recording')
    } finally { release(job) }
  }

  event.current = status => {
    const job = capture.current
    if (!job || (status.url && status.url !== job.file) || job.controller.signal.aborted) return
    if (job.phase === 'stopping' || job.phase === 'upload') {
      if (status.hasError || status.mediaServicesDidReset) {
        job.controller.abort()
        setProblem('recording')
      }
      return
    }
    if (job.phase !== 'recording') return
    if (status.isFinished && !status.hasError && Date.now() - job.started >= 118_000) {
      void finish(job,true)
    } else if (status.isFinished || status.hasError) {
      job.controller.abort()
      setProblem('recording')
      release(job)
    }
  }

  async function start() {
    if (disabled || started.current || AppState.currentState !== 'active') return
    started.current = true
    callbacks.current.onBusy?.(true)
    setProblem(undefined)
    setMode('working')
    const job: Capture = { controller: new AbortController(), phase: 'checking', file: '', started: 0, duration: 0 }
    capture.current = job
    let ready = false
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
      if (job.permissionPaused) {
        ready = true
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
      sample(job)
      setMode('recording')
    } catch {
      if (!job?.controller.signal.aborted) setProblem('recording')
    } finally {
      if (job.phase !== 'recording') release(job,ready)
    }
  }

  const take = capture.current
  return <View style={mode === 'idle' ? styles.column : styles.recording}>
    {mode === 'idle' ? <IconButton icon={MicrophoneIcon} label={t('Snimite glasovnu poruku')}
      plain size={26} style={styles.microphone} ink={color.paper} onPress={start} disabled={disabled} testID="voice-record" />
      : mode === 'ready' ? <View style={styles.ready}>
        <IconButton icon={XIcon} label={t('Odustanite')} plain onPress={() => void cancel()} testID="voice-cancel"/>
        <Button style={{flex:1}} icon={MicrophoneIcon} label={t('Snimite glasovnu poruku')}
          onPress={start} disabled={disabled} testID="voice-begin"/>
      </View> : <RecordingBar id="voice" cancel={() => { if (take === capture.current) void cancel() }}
        label={mode === 'recording' ? t('Snimanje') : mode === 'preparing' ? t('Pripremamo snimak…') : t('Učitavanje')}
        active={mode === 'recording' ? {
          meter: wave, seconds: elapsed, limit: 120,
          stop: () => { if (take) void finish(take) },
        } : undefined}/>}
    {problem && <Sheet visible title={t('Glasovna poruka')} onClose={() => setProblem(undefined)}
      testID="voice-permission" unmountOnClose>
      <T>{problem === 'recording' ? t('Snimanje je prekinuto. Pokušajte ponovo.')
        : problem === 'empty' ? t('Snimak je prazan. Pokušajte ponovo.') : t('Dozvolite mikrofon za snimanje glasovne poruke.')}</T>
      {problem === 'settings' && <Button label={t('Otvorite podešavanja telefona')} variant="secondary" testID="voice-settings"
        onPress={() => { setProblem(undefined); void Linking.openSettings().catch(() => {}) }} />}
      <LinkButton label={problem === 'settings' ? t('Odustanite') : t('Zatvorite')}
        testID="voice-dismiss" onPress={() => setProblem(undefined)} />
    </Sheet>}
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
  const position = playing ? status.currentTime : pausedAt.current
  const elapsed = Number.isFinite(position) ? Math.max(0,Math.round(position*1000)) : 0
  const duration = durationMs ?? Math.round(status.duration*1000)
  const known = Number.isFinite(duration) && duration>0
  const percent = known ? Math.min(100,Math.floor(100*elapsed/duration)) : 0
  // A valid sub-second recording must not look like an empty file.
  const total = known ? clock(Math.max(1000,duration)) : ''
  const currentTime = known && elapsed >= duration ? total : clock(elapsed)
  return <View style={styles.player}>
    <View style={styles.row}>
      <IconButton icon={playing ? PauseIcon : PlayIcon} ink={color.paper} plain style={styles.play}
        label={playing ? t('Pauzirajte glasovnu poruku') : t('Pustite glasovnu poruku')}
        disabled={busy} onPress={play} testID="voice-play" />
      {busy ? <ActivityIndicator color={color.green} style={styles.timeline}/> :
        <View style={styles.timeline} testID="voice-position" accessible accessibilityRole="progressbar"
          accessibilityLabel={t('Glasovna poruka')}
          accessibilityValue={known ? {min:0,max:100,now:percent,text:currentTime+' / '+total} : {text:currentTime}}>
          {known && <View style={styles.track}>
            <View style={[styles.progress,{width:`${percent}%`}]}/>
          </View>}
          <View style={styles.times}>
            <T tone="small" maxFontSizeMultiplier={1.6} ink={color.green} style={styles.time}>{currentTime}</T>
            {!!total && <T tone="small" maxFontSizeMultiplier={1.6} muted style={styles.time}>{total}</T>}
          </View>
        </View>}
    </View>
    {error && <Notice text={t('Glasovna poruka nije dostupna.')} />}
  </View>
}

const styles = StyleSheet.create({
  column: { gap: 6, flexShrink: 1 },
  player: { flexShrink: 1, flexGrow: 1, gap: 6, maxWidth: 280 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 9 },
  play: { backgroundColor: color.green },
  timeline: { flexBasis: 122, flexGrow: 1, flexShrink: 1, gap: 5 },
  track: { height: 4, borderRadius: 2, backgroundColor: '#BDCEC6' },
  progress: { height: 4, borderRadius: 2, backgroundColor: color.green },
  times: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', columnGap: 3 },
  time: { fontVariant: ['tabular-nums'] },
  choose: {
    flexDirection: 'row', flexWrap: 'wrap', minHeight: 54, alignItems: 'center', justifyContent: 'center',
    gap: 10, paddingHorizontal: 14, paddingVertical: 8, backgroundColor: color.tint, borderRadius: 16,
  },
  plus: { flexWrap: 'nowrap', width: 48, height: 48, minHeight: 48, paddingHorizontal: 0, paddingVertical: 0, backgroundColor: color.paper },
  addTile: { flexWrap: 'nowrap', borderWidth: 1, borderColor: color.strongLine, backgroundColor: color.paper, borderStyle: 'dashed' },
  compact: { minHeight: 48, width: 48, paddingHorizontal: 0, borderRadius: 24 },
  label: { maxWidth: '100%', flexShrink: 1, textAlign: 'center' },
  placeholder: { justifyContent: 'center', alignItems: 'center', overflow: 'hidden' },
  microphone: { width: 48, height: 48, borderRadius: 24, backgroundColor: color.green },
  recording: { flex: 1 },
  ready: { flexDirection: 'row', alignItems: 'center', gap: 8 },
})
