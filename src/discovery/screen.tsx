import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { ActivityIndicator, BackHandler, Keyboard, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useFocusEffect, useIsFocused, useLocalSearchParams, useNavigation } from 'expo-router'
import Animated, {
  Easing, useAnimatedReaction, useAnimatedStyle, useDerivedValue, useReducedMotion, useSharedValue, withTiming,
} from 'react-native-reanimated'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { CrosshairIcon, XIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useLocale } from '@/i18n'
import { TaskMap, type MapCamera, type MapCommand, type MapPoint, type MapViewport } from '@/map'
import { IconButton } from '@/ui/controls'
import { useMapTabs } from '@/ui/map-tabs'
import { Screen } from '@/ui/page'
import { card, color } from '@/ui/theme'
import { areaCamera, firstPinTargets, initialCamera, revealPin } from './camera.ts'
import { FilterEditor } from './editor.tsx'
import { chooseAudience, fromRoute, mapSurface, modeCounts, type Filters, type RouteInput, type Scope } from './filters.ts'
import { applyInFrame, areaQueue, inFrame, visibleArea, visiblePin } from './focus.ts'
import { ResultsList } from './list.tsx'
import { LocationWarning, useLocationRequest } from './location.tsx'
import { discoveryLayout, quickLayout, tabOffset, tabSpace, toolbarSize } from './navigation.ts'
import { RemoteSelection, SelectedCard } from './peek.tsx'
import { useResults, useSelected } from './queries.ts'
import { matchesRoute } from './search-cache.ts'
import { corners, groupScope, heights, markerFor, needsTaskLookup, pointOf, type Level } from './results.ts'
import { Toolbar } from './toolbar.tsx'

type Frame = { width: number; height: number }

export function DiscoveryScreen() {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const focused = useIsFocused()
  const { forMe, placeId, selectedId: linkedId } = useLocalSearchParams<RouteInput>()
  const navigation = useNavigation<{ setParams(params: RouteInput): void }>()
  const request = useMemo(() => forMe || placeId || linkedId ?
    fromRoute({ forMe, placeId, selectedId: linkedId }) : undefined, [forMe, placeId, linkedId])
  // Links initialize the tab once. A parent navigator can retain the URL
  // while this tab is already showing a different audience or map area.
  const [applied, setApplied] = useState<typeof request>()
  const incoming = request === applied ? undefined : request
  const [filters, setFilters] = useState<Filters>(() => (incoming ?? fromRoute({})).filters)
  const [selectedId, select] = useState<string | null>(incoming?.selectedId ?? null)
  const [group, setGroup] = useState<Scope>()
  const [panel, open] = useState(false)
  const [opening, begin] = useState(0)
  const [level, setLevel] = useState<Level>(0)
  const [revision, reset] = useState(0)
  const [size, resize] = useState<Frame>({ width: 0, height: 0 })
  const [top, header] = useState(0)
  const [railHeight, measureRail] = useState(0)
  const [summary, measure] = useState(52)
  const [firstCard, measureCard] = useState(258)
  const [peek, setPeek] = useState(0)
  const [command, setCommand] = useState<MapCommand>()
  const [moving, setMoving] = useState(false)
  const [queue] = useState(areaQueue)
  const [me, setMe] = useState<MapPoint>()
  const [mapState, setMapState] = useState<'loading' | 'ready' | 'error'>()
  const ready = mapState === 'ready'
  const location = useLocationRequest()
  const camera = useRef<MapViewport | null>(null)
  const [savedCamera, saveCamera] = useState<MapCamera>()
  // Only an explicit pin tap can own a return view. Keep it across pin changes
  // and a trip to the task details, until the user chooses a different area.
  const beforePin = useRef<MapCamera | null>(null)
  const sequence = useRef(0)
  const autoFrame = useRef(true)
  const fitRequest = useRef<Filters | null>(filters.area || selectedId ? null : filters)
  const centered = useRef<string | null>(null)
  const reading = focused && matchesRoute(filters, group, incoming?.filters)
  const results = useResults(filters, group, reading)
  const { first, items, pins } = results
  const selected = selectedId ? items.find(item => item.id === selectedId) : undefined
  const missingCard = !selected && needsTaskLookup(selectedId, first, items.length, results.result.hasNextPage)
  const lookup = useSelected(selectedId, results.body, reading && missingCard && !results.result.isFetching &&
    (!incoming || incoming.selectedId === selectedId))
  const job = selected ?? (missingCard && !lookup.isError && lookup.job?.id === selectedId
    ? lookup.job : undefined)
  const counts = modeCounts(filters.mode, group ? undefined : first)
  const surface = mapSurface(filters.mode, counts, results.pending, !!mapState, reading, filters.area?.kind === 'bounds')
  const remote = surface === 'list'
  const insets = useSafeAreaInsets()
  const { height: barHeight, hidden } = useMapTabs()
  const { safe, bar, extra } = tabSpace(insets.bottom, barHeight)
  const { compact, pane, toolsWidth, mapTop, peekHeight, overlay } = discoveryLayout(size, bar, top, remote)
  const rail = compact || pane || selectedId ? 0 : railHeight
  const split = pane > 0
  const mapWidth = size.width - pane
  const sheetHeight = size.height - safe
  const cardHeight = items.length ? firstCard : 0
  const stops = useMemo(() => heights(sheetHeight, top, summary, extra, cardHeight, rail),
    [sheetHeight, top, summary, extra, cardHeight, rail])
  // Keep the toolbar stable. The split must expose the task facts, but the
  // person row and its gaps can sit behind the tabs. A group has a button above the card.
  const footer = group ? 0 : 45 + 10 + 14
  const compactList = compact || (!split && !remote && cardHeight > 0 &&
    stops[1] - summary - 5 - extra < cardHeight - footer)
  const listLevel = compactList && !split && level === 1 ? 2 : level
  const full = remote || (!split && listLevel === 2 && !selectedId)
  const anchor = selectedId ? pins?.find(pin => pin.id === selectedId) ?? job?.places[0] : undefined
  const markers = useMemo(() => (pins ?? []).map(pin => markerFor(pin, language, t)), [pins, language, t])
  const cardLimit = split && peekHeight >= 420 ? Math.floor(peekHeight / 2) : peekHeight
  const cardSize = Math.min(cardLimit, peek || Math.min(sheetHeight * .5, 290))
  const keepList = split && !!job && cardLimit < peekHeight
  const bottom = split ? bar : selectedId ? bar + (overlay ? 0 : cardSize) : safe + stops[listLevel]
  const mapRoom = size.height - mapTop - bottom
  const position = useSharedValue(-1)
  const offset = useSharedValue(0)
  const { fontScale } = useWindowDimensions()
  const pinCount = !remote && !split && !compact && !toolbarSize(size.width,fontScale).rows
  const layout = useDerivedValue(() => quickLayout(top, rail, position.get(), offset.get(), remote || split, summary, pinCount))
  const reduce = useReducedMotion()
  const floor = sheetHeight - stops[0]
  const half = sheetHeight - stops[compactList ? 2 : 1]
  const showTabs = !focused || remote || split || !!selectedId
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
    transform: [{ translateY: split || selectedId || position.get() < 0 ? -bottom : Math.min(0, position.get() - height) }],
  }))
  const frame = useMemo(() => ({ width: mapWidth, height: height - mapTop - (split ? bar : safe + stops[0]) }),
    [mapWidth, height, mapTop, split, bar, safe, stops])
  const seed = useMemo(() => savedCamera ?? initialCamera(account.profile.market, filters.area, frame),
    [savedCamera, account.profile.market, filters.area, frame])
  const move = useCallback((target: MapCamera) => {
    setCommand({ key: ++sequence.current, ...target })
  }, [])
  const clearSelection = useCallback(() => {
    select(null); setPeek(0); centered.current = null; beforePin.current = null
  }, [])
  const leaveGroup = useCallback(() => { setGroup(undefined); reset(n => n + 1) }, [])
  const browse = useCallback((bounds?: MapViewport['bounds']) => {
    if (!bounds) return false
    if (selectedId && !visiblePin(bounds, anchor)) clearSelection()
    const next = inFrame(filters, bounds)
    if (next === filters && !group) return false
    leaveGroup()
    setFilters(next)
    return true
  }, [filters, group, selectedId, anchor, clearSelection, leaveGroup])
  const dismiss = useCallback(() => {
    const previous = beforePin.current
    const area = queue.take()
    browse(area)
    clearSelection()
    if (previous && !area && focused && ready && !incoming && !remote) {
      autoFrame.current = false
      move(previous)
    }
  }, [browse, queue, clearSelection, focused, ready, incoming, remote, move])
  const openFilters = () => {
    if (location.busy) location.clear()
    const latest = inFrame(filters, queue.take())
    if (latest !== filters) apply(latest)
    // Remount the form only on a new opening. Keep the sheet owner alive
    // during a dismissal so a swipe follows through to the bottom.
    begin(n => n + 1)
    open(true)
  }
  function closeFilters() {
    Keyboard.dismiss()
    open(false)
    return browse(queue.take())
  }
  useEffect(() => { if (!focused) open(false) }, [focused])
  useLayoutEffect(() => () => { queue.take() }, [queue, focused, ready, selectedId, remote, incoming])
  function apply(next: Filters, pickedArea = false, device?: MapPoint) {
    const center = pickedArea && !!next.area
    next = applyInFrame(filters, next, queue.take(), pickedArea || !!device)
    if (panel) closeFilters()
    clearSelection()
    leaveGroup()
    location.clear()
    fitRequest.current = next.mode !== 'REMOTE' && !next.area && !device && (
      next.query !== filters.query || next.market !== filters.market
    ) ? next : null
    // Switching work modes alone can hide and restore the same map. It
    // must neither forget an automatic frame nor reclaim a manual one.
    const sameView = next.mode !== filters.mode && next.area === filters.area && next.query === filters.query &&
      next.market === filters.market && !pickedArea && !device
    autoFrame.current = !!fitRequest.current || center || (autoFrame.current && sameView)
    if (next.mode === 'REMOTE' && filters.mode !== 'REMOTE') {
      if (camera.current) saveCamera({ center: camera.current.center, zoom: camera.current.zoom })
      setMapState(undefined)
      setMoving(false)
      setCommand(undefined)
    }
    if (center && next.mode !== 'REMOTE') {
      const target = areaCamera(next.area, frame)
      if (target) { setLevel(0); move(target) }
    }
    if (device) setMe(device)
    setFilters(next)
  }

  // Consume an incoming request only once. Returning from a task leaves the
  // same list and map mounted, with no camera command or scroll reset.
  useEffect(() => {
    if (!focused || !incoming) return
    beforePin.current = null
    setApplied(incoming)
    const city = incoming.filters.area
    autoFrame.current = true
    setGroup(undefined)
    fitRequest.current = city || incoming.selectedId ? null : incoming.filters
    setFilters(incoming.filters)
    setLevel(incoming.filters.forMe && !city && !incoming.selectedId ? 1 : 0)
    setPeek(0)
    centered.current = null
    select(incoming.selectedId)
    reset(n => n + 1)
    if (city && !incoming.selectedId) {
      const target = areaCamera(city, { width: 320, height: 420 })
      if (target) move(target)
    }
    navigation.setParams({ forMe: undefined, placeId: undefined, selectedId: undefined })
  }, [focused, incoming, move, navigation])

  // One fit per explicit search. Refetches, sheet drags and returns never
  // undo a camera a person has already moved. A selected task takes priority.
  useEffect(() => {
    if (fitRequest.current !== filters || !first || !ready || !focused || remote || full ||
      selectedId || group || panel || !top || mapRoom < 120) return
    fitRequest.current = null
    const fit = firstPinTargets(first)
    if (!fit.length) return
    setCommand({ key: ++sequence.current, fit, maxZoom: 12.5 })
  }, [filters, first, ready, focused, remote, full, selectedId, group, panel, top, mapRoom])

  useEffect(() => {
    if (!focused || moving || !job || !peek || job.mode === 'REMOTE' || centered.current === job.id || !anchor) return
    centered.current = job.id
    move({ center: pointOf(anchor), zoom: Math.max(camera.current?.zoom ?? 0, 13.5) })
  }, [focused, moving, job, anchor, peek, move])

  useFocusEffect(useCallback(() => {
    const subscription = BackHandler.addEventListener('hardwareBackPress', () => {
      if (selectedId) { dismiss(); return true }
      if (group) { leaveGroup(); return true }
      if (!remote && !split && level > 0) { setLevel(0); return true }
      return false
    })
    return () => subscription.remove()
  }, [selectedId, group, remote, split, level, dismiss, leaveGroup]))

  function cluster(ids: string[]) {
    queue.take()
    const limit = filters.area?.kind === 'bounds' ? filters.area.bounds : undefined
    const scope = groupScope(ids, pins ?? [], limit)
    if (!scope) return
    clearSelection()
    setGroup(scope)
    setLevel(1)
    reset(n => n + 1)
    if ('bounds' in scope) setCommand({ key: ++sequence.current, fit: corners(scope.bounds), maxZoom: 16 })
    else {
      const firstPoint = markers.find(pin => scope.ids.includes(pin.id))
      if (firstPoint) move({ center: pointOf(firstPoint), zoom: camera.current?.zoom ?? 13 })
    }
  }
  useEffect(() => {
    if (!remote) return
    const view=camera.current
    if (view) saveCamera({center:view.center,zoom:view.zoom})
    setMapState(undefined)
    setMoving(false)
  },[remote])
  const hasRoom = mapRoom > 80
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
            style={[StyleSheet.absoluteFill, { left: pane, top: mapTop, bottom }]} />}
        {/* Keep one native map. Give it the measured width next to the list so
            resizing never needs a camera command to correct a lateral offset. */}
        {surface === 'map' && <View testID="discover-map-pane" style={[StyleSheet.absoluteFill, { left: pane }]}>
          <TaskMap mode="browse" creditsBottom={split ? bar : safe + stops[0]} initialCamera={seed} command={command}
          insets={{ top: mapTop, bottom }}
          onCommandHandled={key => setCommand(current => current?.key === key ? undefined : current)}
          interactive={focused && !full && !panel && !(overlay && selectedId)} markers={markers} selectedId={selectedId} me={me}
          onStatus={status => { setMapState(status); if (status !== 'ready') setMoving(false) }}
          onMoving={(active, reason) => {
            if (active) {
              if (reason !== 'command') {
                beforePin.current = null
                autoFrame.current = false
              }
              fitRequest.current = null
              queue.take()
              if (location.busy) location.clear()
            }
            setMoving(active)
          }} onCamera={(viewport, reason) => {
            camera.current = viewport
            const area = visibleArea(viewport.bounds, reason)
            if (area) {
              beforePin.current = null
              if (location.busy) location.clear()
              autoFrame.current = false
              fitRequest.current = null
              centered.current = selectedId
              if (reading) queue.settle(area, panel ? undefined : browse)
            } else if (reason === 'layout' && !split && listLevel === 1 && autoFrame.current && !fitRequest.current &&
              !moving && !command && !panel && !group && !selectedId && focused && (!filters.area || filters.area.kind === 'city')) {
              const target = revealPin(viewport, first?.pins ?? null, { width: mapWidth, height: mapRoom }, frame.height)
              if (target) move(target)
            }
          }}
          onSelect={id => {
            browse(queue.take())
            if (location.busy) location.clear()
            if (!selectedId && !moving && camera.current) {
              const { center, zoom } = camera.current
              beforePin.current = { center, zoom }
            }
            if (selectedId !== id) { setPeek(0); centered.current = null; select(id) }
          }}
          onCluster={cluster} onClear={dismiss} />
        </View>}
        {mapControls && <>
          {showError && <View style={[s.warning, { left: pane + 14, top: mapTop + 6, maxHeight: mapRoom - 12 }]}>
            <ScrollView style={{ flex: 1 }}><LocationWarning request={location} /></ScrollView>
            <IconButton icon={XIcon} label={t('Zatvorite')} onPress={location.clear} />
          </View>}
          <Animated.View style={[s.phone, phone]}>
            <IconButton icon={CrosshairIcon} label={t('Moja lokacija')} disabled={location.busy || moving}
              testID="center-device" onPress={() => {
                fitRequest.current = null
                autoFrame.current = false
                browse(queue.take())
                void location.locate(point => {
                  setMe(point)
                  setCommand({ key: ++sequence.current, center: point, zoom: 14, nearby: true })
                })
              }} />
          </Animated.View>
        </>}
        <ResultsList listOnly={remote} results={results} filters={filters} level={listLevel} setLevel={setLevel} stops={stops}
          compact={compactList} pinCount={pinCount} pane={pane} paneTop={top + (keepList ? cardSize : 0)}
          rail={rail} layout={layout} offset={offset} summary={summary}
          safe={safe} extra={extra} position={position} measure={measure} measureCard={measureCard} hidden={!!selectedId && !keepList} revision={revision} active={reading}
          edit={openFilters} exitGroup={group ? leaveGroup : undefined}
          clearMatch={() => apply(chooseAudience(filters,false))} />
        <RemoteSelection job={focused && selectedId && job?.mode === 'REMOTE' ? job : undefined} dismiss={dismiss} />
        {selectedId && job?.mode !== 'REMOTE' && <SelectedCard key={selectedId} job={job}
          waiting={results.pending || (missingCard && (lookup.isFetching || results.result.isFetching))}
          failed={(missingCard && lookup.isError) || results.result.isError}
          height={cardLimit} bottom={bar} pane={pane} top={top} dismiss={dismiss}
          measure={setPeek} retry={() => {
            if (missingCard) void lookup.refetch({cancelRefetch:false})
            else void results.result.refetch({cancelRefetch:false})
          }} />}
      </>}
      <Toolbar counts={counts} filters={filters} full={full || split} selected={!!selectedId && !split} apply={apply} search={openFilters}
        showMap={!pinCount && !remote && full && reading && items.length > 0 ? () => setLevel(0) : undefined}
        width={toolsWidth || size.width} compact={compact} constrained={!!toolsWidth}
        measure={header} measureRail={measureRail} layout={layout} />
    </View>
    {opening > 0 && <FilterEditor key={opening} visible={focused && panel} initial={filters} close={closeFilters} apply={apply}
      refreshing={results.result.isFetching} refresh={() => {
        if (!closeFilters()) void results.result.refetch({ cancelRefetch: false })
      }} />}
  </Screen>
}

const s = StyleSheet.create({
  frame: { flex: 1, backgroundColor: color.paper, overflow: 'hidden' },
  phone: { position: 'absolute', bottom: 11, right: 15, ...card, borderRadius: 26 },
  warning: { position: 'absolute', right: 14, gap: 7, alignItems: 'flex-start', flexDirection: 'row',
    backgroundColor: color.paper, padding: 8, borderRadius: 22 },
})
