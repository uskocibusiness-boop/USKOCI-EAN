import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { ActivityIndicator, BackHandler, Keyboard, StyleSheet, View } from 'react-native'
import { router, useFocusEffect, useIsFocused, useLocalSearchParams } from 'expo-router'
import Animated, {
  Easing, useAnimatedReaction, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming,
} from 'react-native-reanimated'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { CrosshairIcon, MagnifyingGlassIcon, XIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useLocale } from '@/i18n'
import { TaskMap, type MapCamera, type MapCommand, type MapPoint, type MapViewport } from '@/map'
import { Button, IconButton } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { useMapTabs } from '@/ui/map-tabs'
import { Screen } from '@/ui/page'
import { card, color } from '@/ui/theme'
import { areaCamera, firstPinTargets, initialCamera, revealPin } from './camera.ts'
import { FilterEditor } from './editor.tsx'
import { chooseArea, fromRoute, mapSurface, modeCounts, validBounds, type Filters, type RouteInput, type Scope } from './filters.ts'
import { pinWindow } from './focus.ts'
import { ResultsList } from './list.tsx'
import { LocationWarning, useLocationRequest } from './location.tsx'
import { tabOffset, tabSpace } from './navigation.ts'
import { RemoteSelection, SelectedCard } from './peek.tsx'
import { useFocusedPins, useResults, useSelected } from './queries.ts'
import { matchesRoute } from './search-cache.ts'
import { corners, groupScope, heights, markerFor, needsTaskLookup, pointOf, type Level } from './results.ts'
import { Toolbar } from './toolbar.tsx'

type Frame = { width: number; height: number }

export function DiscoveryScreen() {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const focused = useIsFocused()
  const { forMe, placeId, selectedId: linkedId } = useLocalSearchParams<RouteInput>()
  const incoming = useMemo(() => forMe || placeId || linkedId ?
    fromRoute({ forMe, placeId, selectedId: linkedId }) : undefined, [forMe, placeId, linkedId])
  const [filters, setFilters] = useState<Filters>(() => (incoming ?? fromRoute({})).filters)
  const [selectedId, select] = useState<string | null>(incoming?.selectedId ?? null)
  const [group, setGroup] = useState<Scope>()
  const [panel, open] = useState(false)
  const [opening, begin] = useState(0)
  const [level, setLevel] = useState<Level>(0)
  const [revision, reset] = useState(0)
  const [size, resize] = useState<Frame>({ width: 0, height: 0 })
  const [top, header] = useState(0)
  const [summary, measure] = useState(62)
  const [firstCard, measureCard] = useState(258)
  const [peek, setPeek] = useState(0)
  const [command, setCommand] = useState<MapCommand>()
  const [moving, setMoving] = useState(false)
  const [dirty, setDirty] = useState(false)
  const [me, setMe] = useState<MapPoint>()
  const [mapState, setMapState] = useState<'loading' | 'ready' | 'error'>()
  const ready = mapState === 'ready'
  const location = useLocationRequest()
  const camera = useRef<MapViewport | null>(null)
  const [window, setWindow] = useState<MapViewport['bounds']>()
  const [savedCamera, saveCamera] = useState<MapCamera>()
  const sequence = useRef(0)
  const autoFrame = useRef(true)
  const fitRequest = useRef<Filters | null>(filters.area || selectedId ? null : filters)
  const centered = useRef<string | null>(null)
  const reading = focused && matchesRoute(filters, group, incoming?.filters)
  const results = useResults(filters, group, reading)
  const { first, items } = results
  const selected = selectedId ? items.find(item => item.id === selectedId) : undefined
  const missingCard = !selected && needsTaskLookup(selectedId, first, items.length, results.result.hasNextPage)
  const lookup = useSelected(selectedId, results.body, reading && missingCard && !results.result.isFetching &&
    (!incoming || incoming.selectedId === selectedId))
  const job = selected ?? (missingCard && !lookup.isError && lookup.data?.items[0]?.id === selectedId
    ? lookup.data.items[0] : undefined)
  const counts = modeCounts(filters.mode, group ? undefined : first)
  const surface = mapSurface(filters.mode, counts, results.result.isPending, !!mapState, reading)
  const remote = surface === 'list'
  const insets = useSafeAreaInsets()
  const { height: barHeight, hidden } = useMapTabs()
  const { safe, bar, extra } = tabSpace(insets.bottom, barHeight)
  const sheetHeight = size.height - safe
  const cardHeight = items.length ? firstCard : 0
  const stops = useMemo(() => heights(sheetHeight, top, summary, extra, cardHeight),
    [sheetHeight, top, summary, extra, cardHeight])
  const full = remote || (level === 2 && !selectedId)
  const pins = useFocusedPins(results.body, first, window,
    reading && ready && !full && !moving && !panel && !selectedId && !results.result.isFetching)
  const markers = useMemo(() => (pins ?? []).map(pin => markerFor(pin, language, t)), [pins, language, t])
  const bottom = selectedId ? bar + (peek || Math.min(sheetHeight * .5, 290)) : safe + stops[level]
  const position = useSharedValue(-1)
  const reduce = useReducedMotion()
  const floor = sheetHeight - stops[0]
  const half = sheetHeight - stops[1]
  const showTabs = !focused || remote || !!selectedId
  const height = size.height

  // Never resize the map while dragging. Position is the top edge of the
  // list, so the location button and navigation move on the UI thread.
  useAnimatedReaction(() => {
    if (showTabs) return -1
    const y = position.get()
    if (reduce || y < 0 || !top || !height) return level === 0 ? 1 : 0
    return tabOffset(y, floor, half, bar)
  }, (next, previous) => {
    if (next === previous) return
    const target = Math.max(0, next)
    const slide = focused && !reduce && (previous === null || previous === -1 || next === -1)
    hidden.set(slide ? withTiming(target, { duration: 175, easing: Easing.bezier(.23,1,.32,1) }) : target)
  })

  const phone = useAnimatedStyle(() => ({
    transform: [{ translateY: selectedId || position.get() < 0 ? -bottom : Math.min(0, position.get() - height) }],
  }))
  const frame = useMemo(() => ({ width: size.width, height: sheetHeight - top - stops[0] }),
    [size.width, sheetHeight, top, stops])
  const seed = useMemo(() => savedCamera ?? initialCamera(account.profile.market, filters.area, frame),
    [savedCamera, account.profile.market, filters.area, frame])
  const move = useCallback((target: MapCamera) => {
    setCommand({ key: ++sequence.current, ...target })
  }, [])
  const dismiss = () => { select(null); setPeek(0); centered.current = null }
  const leaveGroup = () => { setGroup(undefined); reset(n => n + 1) }
  const openFilters = () => {
    if (location.busy) location.clear()
    // Remount the form only on a new opening. Keep the sheet owner alive
    // during a dismissal so a swipe follows through to the bottom.
    begin(n => n + 1)
    open(true)
  }
  function closeFilters() {
    Keyboard.dismiss()
    open(false)
  }
  useEffect(() => { if (!focused) open(false) }, [focused])
  function apply(next: Filters, center = false, device?: MapPoint) {
    if (panel) closeFilters()
    dismiss()
    leaveGroup()
    location.clear()
    if (center || next.mode === 'REMOTE') setWindow(undefined)
    fitRequest.current = next.mode !== 'REMOTE' && !next.area && !device && (
      next.forMe !== filters.forMe || next.query !== filters.query || next.market !== filters.market ||
      (remote && !savedCamera)
    ) ? next : null
    if (fitRequest.current || center) autoFrame.current = true
    if (next.mode === 'REMOTE' && filters.mode !== 'REMOTE') {
      if (camera.current) saveCamera({ center: camera.current.center, zoom: camera.current.zoom })
      setMapState(undefined)
      setMoving(false)
      setCommand(undefined)
    }
    if (center && next.mode !== 'REMOTE') {
      const target = areaCamera(next.area, frame)
      if (target) { setLevel(0); move(target); setDirty(false) }
    }
    if (device) setMe(device)
    setFilters(next)
  }

  // Consume an incoming request only once. Returning from a task leaves the
  // same list and map mounted, with no camera command or scroll reset.
  useEffect(() => {
    if (!focused || !incoming) return
    const city = incoming.filters.area
    setWindow(undefined)
    autoFrame.current = true
    setGroup(undefined)
    fitRequest.current = city || incoming.selectedId ? null : incoming.filters
    setFilters(incoming.filters)
    setLevel(incoming.filters.forMe && !city && !incoming.selectedId ? 1 : 0)
    setPeek(0)
    setDirty(false)
    centered.current = null
    select(incoming.selectedId)
    reset(n => n + 1)
    if (city && !incoming.selectedId) {
      const target = areaCamera(city, { width: 320, height: 420 })
      if (target) move(target)
    }
    router.setParams({ forMe: undefined, placeId: undefined, selectedId: undefined })
  }, [focused, incoming, move])

  // One fit per explicit search. Refetches, sheet drags and returns never
  // undo a camera a person has already moved. A selected task takes priority.
  useEffect(() => {
    if (fitRequest.current !== filters || !first || !ready || !focused || remote || full ||
      selectedId || group || panel || !top || size.height - top - bottom < 120) return
    fitRequest.current = null
    const fit = firstPinTargets(first)
    if (!fit.length) return
    setDirty(false)
    setCommand({ key: ++sequence.current, fit, maxZoom: 12.5 })
  }, [filters, first, ready, focused, remote, full, selectedId, group, panel, top, size.height, bottom])

  useEffect(() => {
    if (!focused || !job || !peek || job.mode === 'REMOTE' || centered.current === job.id) return
    const anchor = pins?.find(pin => pin.id === job.id) ?? job.places[0]
    if (!anchor) return
    centered.current = job.id
    move({ center: pointOf(anchor), zoom: Math.max(camera.current?.zoom ?? 0, 13.5) })
  }, [focused, job, pins, peek, move])

  useFocusEffect(useCallback(() => {
    const subscription = BackHandler.addEventListener('hardwareBackPress', () => {
      if (selectedId) { dismiss(); return true }
      if (group) { leaveGroup(); return true }
      if (!remote && level > 0) { setLevel(0); return true }
      return false
    })
    return () => subscription.remove()
  }, [selectedId, group, remote, level]))

  function cluster(ids: string[]) {
    const limit = filters.area?.kind === 'bounds' ? filters.area.bounds : undefined
    const scope = groupScope(ids, pins ?? [], limit)
    if (!scope) return
    dismiss()
    setGroup(scope)
    setLevel(1)
    setDirty(false)
    reset(n => n + 1)
    if ('bounds' in scope) setCommand({ key: ++sequence.current, fit: corners(scope.bounds), maxZoom: 16 })
    else {
      const firstPoint = markers.find(pin => scope.ids.includes(pin.id))
      if (firstPoint) move({ center: pointOf(firstPoint), zoom: camera.current?.zoom ?? 13 })
    }
  }
  function here() {
    const bounds = camera.current?.bounds
    if (moving || !validBounds(bounds)) return
    setDirty(false)
    apply(chooseArea(filters, { kind: 'bounds', bounds }))
  }
  useEffect(() => {
    if (!remote) return
    const view=camera.current
    if (view) saveCamera({center:view.center,zoom:view.zoom})
    setMapState(undefined)
    setMoving(false)
  },[remote])
  const hasRoom = size.height - top - bottom > 80
  const showError = location.status && location.status !== 'waiting' && location.status !== 'ok'
  const mapControls = focused && !remote && !full && ready && hasRoom && !selectedId
  return <Screen tab scroll={false} testID="discover">
    <View style={s.frame} onLayout={e => {
      const { width, height } = e.nativeEvent.layout
      resize(old => old.width === width && old.height === height ? old : { width, height })
    }}>
      {size.height > 0 && top > 0 && <>
        {surface === 'waiting' && focused && !full && hasRoom &&
          <ActivityIndicator color={color.green} accessibilityLabel={t('Učitavanje')}
            style={[StyleSheet.absoluteFill, { top, bottom }]} />}
        {surface === 'map' && <TaskMap mode="browse" initialCamera={seed} command={command} insets={{ top, bottom }}
          onCommandHandled={key => setCommand(current => current?.key === key ? undefined : current)}
          interactive={focused && !full && !panel} markers={markers} selectedId={selectedId} me={me}
          onStatus={status => { setMapState(status); if (status !== 'ready') setMoving(false) }}
          onMoving={active => { if (active) fitRequest.current = null; setMoving(active) }} onCamera={(viewport, reason) => {
            camera.current = viewport
            if (!selectedId) setWindow(previous => pinWindow(viewport, reason, previous))
            if (reason === 'gesture' || reason === 'cluster') {
              if (location.busy) location.clear()
              autoFrame.current = false
              setDirty(validBounds(viewport.bounds))
            } else if (reason === 'layout' && level === 1 && autoFrame.current && !fitRequest.current &&
              !moving && !group && !selectedId && focused && (!filters.area || filters.area.kind === 'city')) {
              const target = revealPin(viewport, first?.pins ?? null, { width: size.width, height: size.height - top - bottom })
              if (target) move(target)
            }
          }}
          onSelect={id => {
            if (location.busy) location.clear()
            if (selectedId !== id) { setPeek(0); centered.current = null; select(id) }
          }}
          onCluster={cluster} onClear={dismiss} />}
        {mapControls && <>
          {showError ? <View style={[s.warning, { top: top + 6 }]}>
            <View style={{ flex: 1 }}><LocationWarning request={location} /></View>
            <IconButton icon={XIcon} label={t('Zatvorite')} onPress={location.clear} />
          </View> : dirty && !moving && <Reveal style={[s.here, { top: top + 6 }]}>
            <Button icon={MagnifyingGlassIcon} label={t('Pretražite ovde')} onPress={here}
              testID="search-here" style={s.search} />
          </Reveal>}
          <Animated.View style={[s.phone, phone]}>
            <IconButton icon={CrosshairIcon} label={t('Moja lokacija')} disabled={location.busy || moving}
              testID="center-device" onPress={() => void location.locate(point => {
                fitRequest.current = null
                autoFrame.current = false
                setWindow(undefined)
                setMe(point)
                setDirty(true)
                move({ center: point, zoom: 14 })
              })} />
          </Animated.View>
        </>}
        <ResultsList listOnly={remote} results={results} filters={filters} level={level} setLevel={setLevel} stops={stops}
          safe={safe} extra={extra} position={position} measure={measure} measureCard={measureCard} hidden={!!selectedId} revision={revision} active={reading}
          edit={openFilters} exitGroup={group ? leaveGroup : undefined}
          clearMatch={() => apply({ ...filters, forMe: false })} />
        <RemoteSelection job={focused && selectedId && job?.mode === 'REMOTE' ? job : undefined} dismiss={dismiss} />
        {selectedId && job?.mode !== 'REMOTE' && <SelectedCard job={job}
          waiting={results.result.isPending || (missingCard && (lookup.isFetching || results.result.isFetching))}
          failed={(missingCard && lookup.isError) || results.result.isError}
          height={size.height - top - bar - 125} bottom={bar} dismiss={dismiss}
          measure={setPeek} retry={() => {
            if (missingCard) void lookup.refetch({cancelRefetch:false})
            else void results.result.refetch({cancelRefetch:false})
          }} />}
      </>}
      <Toolbar counts={counts} filters={filters} full={full} selected={!!selectedId} apply={apply} search={openFilters} measure={header} />
    </View>
    {opening > 0 && <FilterEditor key={opening} visible={focused && panel} initial={filters} close={closeFilters} apply={apply}
      refreshing={results.result.isFetching} refresh={() => {
        closeFilters()
        void results.result.refetch({ cancelRefetch: false })
      }} />}
  </Screen>
}

const s = StyleSheet.create({
  frame: { flex: 1, backgroundColor: color.paper, overflow: 'hidden' },
  phone: { position: 'absolute', bottom: 11, right: 15, ...card, borderRadius: 26 },
  here: { position: 'absolute', alignSelf: 'center', maxWidth: '86%' },
  search: { minHeight: 44, borderRadius: 24, paddingVertical: 9, paddingHorizontal: 17 },
  warning: { position: 'absolute', left: 14, right: 14, gap: 7, alignItems: 'flex-start', flexDirection: 'row',
    backgroundColor: color.paper, padding: 8, borderRadius: 22 },
})
