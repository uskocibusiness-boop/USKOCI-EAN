import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { ActivityIndicator, Image, StyleSheet, Text, View } from 'react-native'
import {
  Camera, Map as NativeMap, type CameraRef, type InitialViewState, type MapRef, type ViewState,
} from '@maplibre/maplibre-react-native'
import { useNetInfo } from '@react-native-community/netinfo'
import { useReducedMotion } from 'react-native-reanimated'
import { useLocale } from '@/i18n'
import { art } from '@/ui/art'
import { LinkButton } from '@/ui/controls'
import { color, type } from '@/ui/theme'
import { Credits } from './credits.tsx'
import {
  commandCamera, MAX_ZOOM, MIN_ZOOM, nativeCamera, sameCamera, validPoint, viewport, visibleFrame,
  type Frame, type VisibleFrame,
} from './geometry.ts'
import { clusterTarget, type PinFrame, type PinGroup } from './markers.ts'
import { browseTarget } from './spread.ts'
import { Pins } from './pins.tsx'
import { styleJson } from './style.ts'
import type { CameraReason, MapBounds, MapCamera, MapMarker, TaskMapProps } from './types.ts'

type Phase = 'loading' | 'slow' | 'ready' | 'error'
type Snapshot = { camera: MapCamera; frame?: MapBounds }
type Move = { target: MapCamera; reason: Exclude<CameraReason, 'initial' | 'layout'> }
const none: readonly MapMarker[] = []

function viewState(view: ViewState): Snapshot | null {
  if (!view?.center || !Number.isFinite(view.zoom) || view.zoom < MIN_ZOOM || view.zoom > MAX_ZOOM) return null
  const center = { longitude: view.center[0], latitude: view.center[1] }
  if (!validPoint(center)) return null
  const camera = { center, zoom: view.zoom }
  if (!view.bounds) return { camera }
  const [west, south, east, north] = view.bounds
  return { camera, frame: { west, south, east, north } }
}

function Pin({ visible, end }: { visible: VisibleFrame; end: boolean }) {
  const x = visible.left + visible.width / 2
  const y = visible.top + visible.height / 2
  const height = 36 * (end ? 253 : 254) / 192
  // Tip positions measured on the original route images, leaving the shadow below the chosen point.
  return <View pointerEvents="none" style={StyleSheet.absoluteFill} accessible={false}>
    <View style={[s.shadow, { left: x - 9, top: y - 2 }]} />
    <Image source={end ? art.endPin : art.startPin} accessible={false} resizeMode="contain"
      style={{ position: 'absolute', width: 36, height, left: x - 36 * (end ? .4827 : .481633), top: y - height * .987667 }} />
  </View>
}

/** Fill a bounded parent. The app owns screen controls, search, unsaved values and confirmation. */
export function TaskMap(props: TaskMapProps) {
  const [size, setSize] = useState<Frame>({ width: 0, height: 0 })
  const { top, bottom, left, right } = props.insets ?? {}
  const visible = useMemo(() => visibleFrame(size, {
    top: top ?? 0, bottom: bottom ?? 0, left: left ?? 0, right: right ?? 0,
  }), [size, top, bottom, left, right])
  const [seed, setSeed] = useState<MapCamera | null>(null)
  const [generation, setGeneration] = useState(0)
  const last = useRef<MapCamera | null>(null)
  const consumed = useRef<string | number | null>(null)
  const { t } = useLocale()
  const invalid = !validPoint(props.initialCamera.center) || !Number.isFinite(props.initialCamera.zoom)

  useLayoutEffect(() => {
    if (!seed && visible && !invalid) setSeed(nativeCamera(props.initialCamera, visible))
  }, [seed, visible, invalid, props.initialCamera])

  const touch=props.mode==='pick' ? props.onPinTouch : undefined
  return <View style={s.frame} testID={props.testID ?? 'task-map'}
    onTouchStart={touch && (()=>touch(true))} onTouchEnd={touch && (()=>touch(false))}
    onTouchCancel={touch && (()=>touch(false))} onLayout={event => {
    const { width, height } = event.nativeEvent.layout
    setSize(old => old.width === width && old.height === height ? old : { width, height })
  }}>
    {seed ? <Canvas key={generation} options={props} visible={visible} seed={seed}
      consumed={consumed} remember={camera => { last.current = camera }} retry={() => {
        // A GPS selection may have changed while the native camera failed.
        // Resume a picker at the current candidate, not the last rendered pin.
        const pick=props.mode==='pick' && visible && !invalid ? nativeCamera(props.initialCamera,visible) : null
        setSeed(pick ?? last.current ?? seed)
        setGeneration(n => n + 1)
      }} /> : invalid && <Text style={type.detail}>{t('Lokacija nije dostupna.')}</Text>}
  </View>
}

type CanvasProps = {
  options: TaskMapProps
  visible: VisibleFrame | null
  seed: MapCamera
  consumed: { current: string | number | null }
  remember: (camera: MapCamera) => void
  retry: () => void
}

function Canvas({ options, visible, seed, consumed, remember, retry }: CanvasProps) {
  const { t, language } = useLocale()
  const reduced = useReducedMotion()
  const network = useNetInfo()
  const offline = network.isConnected === false || network.isInternetReachable === false
  const [phase, setPhase] = useState<Phase>('loading')
  // At the deadline keep offering the existing manual fallback to callers.
  // The current map may still finish. A native or camera failure needs a retry.
  const status = phase === 'slow' ? 'error' : phase
  const [rendered, setRendered] = useState<{ zoom: number; frame: PinFrame | null }>({ zoom: seed.zoom, frame: null })
  const [browsed, setBrowsed] = useState(false)
  const [initial] = useState<InitialViewState>(() => ({
    center: [seed.center.longitude, seed.center.latitude], zoom: seed.zoom, pitch: 0, bearing: 0,
  }))
  const map = useRef<MapRef>(null)
  const camera = useRef<CameraRef>(null)
  const last = useRef<Snapshot>({ camera: seed })
  const pending = useRef<Move | null>(null)
  const manual = useRef(false)
  const started = useRef(false)
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined)
  const live = useRef({ visible, options, remember, reduced, status })
  useLayoutEffect(() => { live.current = { visible, options, remember, reduced, status } })

  const report = useCallback((reason: CameraReason) => {
    const current = live.current
    if (!current.visible || current.status !== 'ready') return
    const view = viewport(last.current.camera, current.visible, last.current.frame)
    if (!view) return
    current.remember(last.current.camera)
    // Keep hit testing and the drawing anchored to the same settled viewport.
    const frame = current.options.mode === 'browse' ? {
      center: view.center, bounds: view.bounds, width: current.visible.width, height: current.visible.height,
    } : null
    setRendered({ zoom: view.zoom, frame })
    current.options.onCamera?.(view, reason)
    if (reason === 'gesture' && current.options.mode === 'pick') current.options.onPick?.(view.center)
  }, [])

  const complete = useCallback((snapshot: Snapshot, gesture: boolean) => {
    if (live.current.status==='error') return
    const moving = pending.current
    const user = gesture || manual.current
    if (moving && !user && !sameCamera(snapshot.camera, moving.target)) return
    const changed = !sameCamera(last.current.camera, snapshot.camera)
    last.current = snapshot
    pending.current = null
    manual.current = false
    clearTimeout(timer.current)
    if (user || moving) live.current.options.onMoving?.(false)
    if (user || moving || changed) report(user ? 'gesture' : moving?.reason ?? 'layout')
  }, [report])

  const move = useCallback((target: MapCamera, reason: Move['reason']) => {
    const controller = camera.current
    if (!controller || live.current.status !== 'ready') return
    if (!pending.current && sameCamera(last.current.camera, target)) { report(reason); return }
    clearTimeout(timer.current)
    const request: Move = { target, reason }
    pending.current = request
    manual.current = false
    live.current.options.onMoving?.(true, reason)
    function failed() {
      if (pending.current !== request) return
      pending.current = null
      clearTimeout(timer.current)
      live.current.options.onMoving?.(false)
      setPhase('error')
    }
    // Some native versions suppress the idle event for an already centered point. One bounded read, no polling.
    timer.current = setTimeout(async () => {
      if (pending.current !== request || !map.current) return
      try {
        const snapshot = viewState(await map.current.getViewState())
        if (pending.current !== request) return
        if (snapshot && sameCamera(snapshot.camera, target)) complete(snapshot, false)
        else failed()
      } catch { failed() }
    }, 1200)
    try {
      void controller.setStop({
        center: [target.center.longitude, target.center.latitude], zoom: target.zoom,
        duration: live.current.reduced ? 0 : 240, easing: 'ease',
      }).catch(failed)
    } catch { failed() }
  }, [complete, report])

  useEffect(() => {
    // A failed native map may never send the matching region-did-change.
    // Release the gesture without converting it into a chosen point.
    if (status==='error' && (manual.current || pending.current)) {
      clearTimeout(timer.current)
      manual.current=false
      pending.current=null
      live.current.options.onMoving?.(false)
    }
    live.current.options.onStatus?.(status)
    if (status !== 'loading') return
    const timeout = setTimeout(() => setPhase(current => current === 'loading' ? 'slow' : current), 15_000)
    return () => clearTimeout(timeout)
  }, [status])

  useEffect(() => () => { clearTimeout(timer.current); pending.current = null }, [])


  useEffect(() => {
    if (!visible || status !== 'ready' || pending.current || manual.current) return
    report(started.current ? 'layout' : 'initial')
    started.current = true
  }, [visible, status, report])

  const command = options.command
  useEffect(() => {
    if (!visible || status !== 'ready' || !command || command.key === consumed.current) return
    const target = commandCamera(command, visible)
    consumed.current = command.key
    if (target) move(target, command.nearby && live.current.options.mode === 'browse' ? 'nearby' : 'command')
    live.current.options.onCommandHandled?.(command.key)
  }, [visible, command, consumed, status, move])

  const pressGroup = useCallback((group: PinGroup) => {
    const current = live.current
    if (!current.visible || current.status !== 'ready' || current.options.interactive === false) return
    if (group.count === 1) { current.options.onSelect?.(group.ids[0]!); return }
    const target = current.options.mode === 'browse'
      ? browseTarget(group, last.current.camera.zoom, current.visible, current.options.markers)
      : clusterTarget(group, last.current.camera.zoom, current.visible)
    const next = target && nativeCamera(target, current.visible)
    if (next) move(next, 'cluster')
    else current.options.onCluster?.([...group.ids])
  }, [move])

  const pick = options.mode === 'pick'
  const interactive = options.interactive !== false && !!visible && status === 'ready'
  const activeArea = visible && {
    top: visible.top, bottom: visible.bottom, left: visible.left, right: visible.right,
  }
  return <>
    <NativeMap ref={map} style={StyleSheet.absoluteFill} androidView="texture" mapStyle={styleJson(language)}
      accessibilityLabel={pick ? t('Mapa za izbor mesta') : t('Mapa zadataka')}
      compass={false} attribution={false} logo={false} scaleBar={false} touchPitch={false} touchRotate={false}
      pointerEvents={interactive ? 'auto' : 'none'} dragPan={interactive} touchZoom={interactive}
      onDidFinishLoadingMap={() => setPhase(current => current === 'error' ? current : 'ready')}
      onDidFailLoadingMap={() => setPhase('error')}
      onRegionWillChange={event => {
        if (!event.nativeEvent.userInteraction || !interactive) return
        clearTimeout(timer.current)
        pending.current = null
        manual.current = true
        if (options.mode === 'browse' && !browsed) setBrowsed(true)
        options.onMoving?.(true, 'gesture')
      }}
      onRegionDidChange={event => {
        const snapshot = viewState(event.nativeEvent)
        if (snapshot) complete(snapshot, event.nativeEvent.userInteraction)
      }}
      onPress={event => {
        if (!interactive || !visible || ('features' in event.nativeEvent && event.nativeEvent.features.length)) return
        if (!pick) { options.onClear?.(); return }
        const [longitude, latitude] = event.nativeEvent.lngLat
        const next = nativeCamera({ center: { longitude, latitude }, zoom: last.current.camera.zoom }, visible)
        if (next) move(next, 'gesture')
      }}>
      <Camera ref={camera} initialViewState={initial} minZoom={MIN_ZOOM} maxZoom={MAX_ZOOM} />
      <Pins markers={pick ? none : options.markers ?? none} selectedId={options.selectedId ?? null}
        me={options.me ?? null} zoom={rendered.zoom} frame={rendered.frame} preview={options.mode !== 'browse'} onPress={pressGroup} />
    </NativeMap>
    {visible && status === 'ready' && <>
      {pick && <Pin visible={visible} end={options.pinRole === 'end'} />}
      {offline && visible.height > 170 && <View pointerEvents="none"
        style={[s.offline, { top: visible.top + 7, left: visible.left + 14, right: visible.right + 14 }]}>
        <Text style={type.small}>{t('Za nove delove mape potrebna je internet veza.')}</Text>
      </View>}
    </>}
    {activeArea && status !== 'ready' && <View style={[s.notice, activeArea]} accessibilityLiveRegion="polite">
      {status === 'loading' ? <ActivityIndicator accessibilityLabel={t('Učitavanje')} color={color.green} />
        : <View style={s.error}>
          <Text style={[type.detail,{textAlign:'center'}]}>
            {phase === 'slow' ? t('Mapa se još učitava.') : t('Mapa trenutno nije dostupna.')}
          </Text>
          <LinkButton label={t('Pokušajte ponovo')} style={{alignSelf:'center'}} onPress={retry} />
        </View>}
    </View>}
    {status==='ready' && <Credits visible={visible} browse={options.mode==='browse'}
      floor={options.creditsBottom} browsed={browsed}/>}
  </>
}

const s = StyleSheet.create({
  frame: { flex: 1, overflow: 'hidden', backgroundColor: color.wash, justifyContent: 'center', alignItems: 'center' },
  notice: { position: 'absolute', alignItems: 'center', justifyContent: 'center' },
  error: { padding: 14, alignItems: 'center', borderRadius: 17, backgroundColor: color.paper },
  shadow: { position: 'absolute', width: 18, height: 5, borderRadius: 9, backgroundColor: color.veil },
  offline: { position: 'absolute', backgroundColor: color.warm, paddingHorizontal: 12, paddingVertical: 7, borderRadius: 12 },
})
