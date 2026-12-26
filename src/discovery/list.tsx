import { useCallback, useLayoutEffect, useMemo, useRef } from 'react'
import { StyleSheet, View } from 'react-native'
import BottomSheet, { BottomSheetFlatList } from '@gorhom/bottom-sheet'
import Animated, {
  useAnimatedScrollHandler, useAnimatedStyle, useReducedMotion, type DerivedValue, type SharedValue,
} from 'react-native-reanimated'
import { router } from 'expo-router'
import { CaretUpIcon, MapTrifoldIcon, XIcon } from '@/ui/icons'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { localeTags } from '@/region'
import { JobCard } from '@/jobs/card'
import type { JobCardData } from '@/jobs/models'
import { LinkButton, Notice, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading } from '@/ui/page'
import { color } from '@/ui/theme'
import type { Filters } from './filters.ts'
import { ListMotion, useListScroll, useSheetPan } from './gestures.ts'
import { mapShortcutOpacity, mapShortcutSpace as shortcut, type quickLayout } from './navigation.ts'
import type { useResults } from './queries.ts'
import { nextLevel, type Level } from './results.ts'

type Props = {
  filters: Filters
  listOnly: boolean
  pane: number
  paneTop: number
  compact: boolean
  results: ReturnType<typeof useResults>
  level: Level
  setLevel: (level: Level) => void
  stops: [number, number, number]
  safe: number
  extra: number
  position: SharedValue<number>
  rail: number
  summary: number
  offset: SharedValue<number>
  layout: DerivedValue<ReturnType<typeof quickLayout>>
  measure: (height: number) => void
  measureCard: (height: number) => void
  hidden: boolean
  edit: () => void
  exitGroup?: () => void
  clearMatch: () => void
  active: boolean
  revision: number
}

function Summary({ listOnly: remote, pane, compact, level, setLevel, measure, results }: Props) {
  const { t, language } = useLocale()
  const { first, result } = results
  const count = first ? countText('task', first.total, language) : result.isError ? t('Zadaci') : t('Učitavanje')
  const action = level === 2 ? t('Prikažite mapu') : level === 0 && !compact ? t('Podignite listu do pola') : t('Prikažite celu listu')
  const list = !remote && !pane && level === 0 && first ? t('Lista') : undefined
  const title = list && first ? list + ' · ' + first.total.toLocaleString(localeTags[language]) : count
  const label = <T tone="action" style={s.count} accessibilityLiveRegion="polite">{title}</T>
  if (remote || pane) return <View style={s.remoteHeader} onLayout={e => measure(e.nativeEvent.layout.height)}>{label}</View>
  return <Touch quiet style={s.header} onLayout={e => measure(e.nativeEvent.layout.height)}
    onPress={() => setLevel(compact && level === 0 ? 2 : nextLevel(level))} testID="results-handle"
    accessibilityLabel={(list ? list + '. ' : '') + count + '. ' + action}
    accessibilityHint={level === 0 ? t('Podignite listu da vratite donju navigaciju.') : undefined}>
    <View style={s.notch} testID="sheet-grip" />
    <View style={s.summary}>
      {level !== 2 && <View style={s.balance} />}
      {label}
      {level !== 2 && <CaretUpIcon weight="bold" color={color.green} size={16} />}
    </View>
  </Touch>
}

function MapShortcut({ layout, setLevel, bottom }: Pick<Props,'layout'|'setLevel'> & { bottom:number }) {
  const t = useT()
  const visibility = useAnimatedStyle(() => ({ display: mapShortcutOpacity(layout.get()) ? 'flex' : 'none' }))
  return <Animated.View pointerEvents="box-none" style={[s.shortcut,{bottom:bottom+shortcut.gap},visibility]}>
    <Touch quiet testID="results-map" accessibilityLabel={t('Prikažite mapu')} style={s.mapTarget} onPress={() => setLevel(0)}>
      <View style={s.map}>
        <MapTrifoldIcon color={color.paper} size={23} weight="bold" />
      </View>
    </Touch>
  </Animated.View>
}

function NoResults({ results, filters, edit, clearMatch, exitGroup }: Props) {
  const t = useT()
  const { result } = results
  if (results.pending) return null
  if (result.isError) return <Empty title={t('Podaci nisu učitani')} detail={explain(t, result.error)}
    action={t('Pokušajte ponovo')} onPress={() => void result.refetch({ cancelRefetch: false })} />
  if (exitGroup) return <Empty art="tasks" title={t('U ovoj grupi više nema otvorenih zadataka.')}
    action={t('Prikažite sve rezultate')} onPress={exitGroup} />
  if (filters.forMe) return <View style={{ alignItems: 'center' }}>
    <Empty title={t('Nema zadataka za ovaj izbor.')}
      detail={t('Ovde vidite zadatke drugih korisnika koji odgovaraju vašem radnom profilu.')} />
    <View style={s.links}>
      <LinkButton label={t('Svi zadaci')} onPress={clearMatch} />
      <LinkButton label={t('Radni profil')} onPress={() => router.push('/radni-profil')} />
    </View>
  </View>
  return <Empty art={filters.mode === 'REMOTE' ? 'remote' : 'tasks'} title={t('Nema zadataka za ovaj izbor.')}
    action={t('Izmenite filtere')} onPress={edit} />
}

function key(item: JobCardData) { return item.id }
const preserve = { minIndexForVisible: 0 }
// Gorhom 5.2.14 skips setToPosition(0) on first layout and resize.
// A subpixel inset keeps the same list mounted and its scroll unlocked.
const fixed = ['99.999%', '99.999%', '99.999%']

export function ResultsList(props: Props) {
  const t = useT()
  const reduced = useReducedMotion()
  const { results: { items, result }, level, hidden, stops, listOnly: remote, setLevel, rail, layout, offset, pane, compact } = props
  // Gorhom's index effect may still see the previous native snap points.
  // Keep all three slots across resizes. A short phone has no middle stop.
  const points = useMemo(() => pane ? fixed : compact ? [stops[0], stops[0], stops[2]] : stops, [pane, compact, stops])
  const list = useRef<{ scrollToOffset(options: { offset: number; animated: boolean }): void } | null>(null)
  const barMotion = useAnimatedStyle(() => ({ transform: [{ translateY: layout.get().summary }] }))
  const listMotion = useAnimatedStyle(() => ({ transform: [{ translateY: layout.get().list }] }))
  const scroll = useAnimatedScrollHandler(event => {
    offset.set(Math.max(0, event.contentOffset.y))
  })
  useLayoutEffect(() => {
    offset.set(0)
  }, [offset, props.revision, remote])
  const settled = useCallback((index: Level) => {
    if (pane) return
    // A map shortcut can be pressed deep in the list. Wait until it has
    // folded away before resetting the cards, avoiding a visible jump.
    if (index !== 2 && offset.get() > 0) {
      list.current?.scrollToOffset({ offset: 0, animated: false })
      offset.set(0)
    }
    setLevel(index)
  }, [offset, setLevel, pane])
  const motion = useMemo(() => ({ layout, offset, height: props.summary, settled }),
    [layout, offset, props.summary, settled])
  const load = () => {
    if (props.active && !hidden && (level === 2 || remote || pane) && result.hasNextPage && !result.isFetching) {
      void result.fetchNextPage({ cancelRefetch: false })
    }
  }
  const { measureCard } = props
  const renderCard = useCallback(({ item, index }: { item: JobCardData; index: number }) => {
    const card = <JobCard job={item} />
    return index === 0 && !remote ?
      <View onLayout={event => measureCard(Math.ceil(event.nativeEvent.layout.height))}>{card}</View> : card
  }, [remote, measureCard])
  // Keep the viewport fixed while the overlaid grip and the quick filters
  // follow the scroll. Reserve both heights exactly once, including loading.
  const lead = rail + props.summary
  const paddingTop = lead + 5
  const viewport = remote ? Math.max(1, stops[2] - props.extra) : stops[2]
  const cards = {
    data: items, renderItem: renderCard, keyExtractor: key, maintainVisibleContentPosition: preserve,
    // If the user read the column, keep the list open when folding the screen.
    onScrollBeginDrag: pane && level !== 2 ? () => setLevel(2) : undefined,
    showsVerticalScrollIndicator: false,
    // Gorhom 5.2 passes arrays to the two-argument StyleSheet.compose.
    contentContainerStyle: { ...s.body, ...(pane > 0 ? s.column : {}),
      paddingTop, paddingBottom: remote || pane ? 23 : props.extra + (items.length ? shortcut.footer : 23),
      minHeight: !pane && items.length ? viewport + lead : undefined,
    },
    initialNumToRender: 4, maxToRenderPerBatch: 5, windowSize: 5,
    onEndReached: result.isError ? undefined : load, onEndReachedThreshold: .4,
    ListEmptyComponent: <NoResults {...props} />,
    ListHeaderComponent: items.length && (props.exitGroup || result.isRefetchError) ? <View>
      {props.exitGroup && <Touch style={s.group} onPress={props.exitGroup}>
        <XIcon color={color.green} size={17} />
        <T tone="detail" ink={color.green} style={{ flexShrink: 1 }}>{t('Prikažite sve rezultate')}</T>
      </Touch>}
      {result.isRefetchError && <>
        <Notice text={explain(t, result.error)} />
        <LinkButton style={{ alignSelf:'center' }} label={t('Pokušajte ponovo')} disabled={result.isFetching}
          onPress={() => void result.refetch({cancelRefetch:false})} />
      </>}
    </View> : undefined,
    ListFooterComponent: result.isFetchingNextPage ? <Loading /> :
      items.length && result.hasNextPage ? <View style={s.more}>
        {result.isFetchNextPageError && <Notice text={explain(t, result.error)} />}
        <LinkButton style={{ alignSelf: 'center' }} label={result.isFetchNextPageError ? t('Pokušajte ponovo') :
          t('Prikažite još zadataka')} onPress={load} disabled={result.isFetching} />
      </View> : undefined,
  }
  const loading = props.results.pending && !items.length
  const content = <>
    <Animated.View pointerEvents={remote || pane ? 'none' : 'auto'} style={[s.bar, !remote && !pane && level !== 2 && s.rounded, barMotion]}>
      <Summary {...props} />
    </Animated.View>
    <Animated.View style={[s.fill, listMotion]}>
      {loading ? <View style={[s.initial, { paddingTop }]}>
        {props.active && !hidden && (remote || !!pane || level > 0) && <ListLoading count={2} variant="tasks" />}
      </View> : <Reveal key={props.revision} style={s.fill}>
        {remote ? <Animated.FlatList<JobCardData> {...cards} onScroll={scroll} scrollEventThrottle={16} /> :
          <BottomSheetFlatList<JobCardData> {...cards} ref={node => { list.current = node }}
            scrollEventsHandlersHook={useListScroll} />}
      </Reveal>}
    </Animated.View>
  </>
  if (remote) return <View style={[s.remote, {
    bottom: props.safe + props.extra, height: viewport,
  }]}>
    {content}
  </View>
  return <ListMotion.Provider value={motion}>
    <Animated.View style={[StyleSheet.absoluteFill, {
      transitionProperty: 'opacity', transitionDuration: reduced ? 0 : 120, opacity: hidden ? 0 : 1,
    }]} pointerEvents={hidden ? 'none' : 'box-none'}
      accessibilityElementsHidden={hidden} importantForAccessibility={hidden ? 'no-hide-descendants' : 'auto'}>
      {/* Keep the scrollable mounted across a fold. One fixed detent makes
          the column scroll normally without switching gesture containers. */}
      <View pointerEvents="box-none" style={{
        position: 'absolute', left: 0, width: pane || '100%', top: pane ? props.paneTop : 0,
        bottom: props.safe + (pane ? props.extra : 0), overflow: pane ? 'hidden' : 'visible',
      }}>
        <BottomSheet index={level} snapPoints={points} enableDynamicSizing={false} enablePanDownToClose={false}
          animatedPosition={props.position} enableOverDrag={false} animateOnMount={false}
          handleComponent={null} gestureEventsHandlersHook={useSheetPan} accessible={false}
          backgroundStyle={pane || level === 2 ? s.flat : s.lift}
          animationConfigs={reduced || pane ? { duration: 0 } : { overshootClamping: true, dampingRatio: .8 }}>
          {content}
        </BottomSheet>
      </View>
      <View pointerEvents="none" style={[s.systemBar, { height: props.safe }]} />
      {!pane && level === 2 && !hidden && props.active && items.length > 0 &&
        <MapShortcut layout={layout} setLevel={setLevel} bottom={props.safe+props.extra} />}
    </Animated.View>
  </ListMotion.Provider>
}

const s = StyleSheet.create({
  bar: { position: 'absolute', top: 0, left: 0, right: 0, zIndex: 1, backgroundColor: color.paper },
  rounded: { borderTopLeftRadius: 26, borderTopRightRadius: 26 },
  header: { minHeight: 52, alignItems: 'center', justifyContent: 'center', paddingTop: 6,
    paddingBottom: 5, paddingHorizontal: 16, gap: 6 },
  shortcut: { position:'absolute', left:'50%', marginLeft:-shortcut.target/2, width:shortcut.target, height:shortcut.target },
  mapTarget: { width:shortcut.target, height:shortcut.target, alignItems:'center', justifyContent:'center' },
  map: { width:40, height:40, borderRadius:20, alignItems:'center', justifyContent:'center',
    backgroundColor:color.green, boxShadow:'0px 3px 9px rgba(9,53,38,.2)' },
  remoteHeader: { minHeight: 48, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 17 },
  systemBar: { position: 'absolute', bottom: 0, left: 0, right: 0, backgroundColor: color.paper },
  notch: { width: 37, height: 4, backgroundColor: color.strongLine, borderRadius: 5 },
  count: { flexShrink: 1, textAlign: 'center', fontVariant: ['tabular-nums'] },
  balance:{ width:16 },
  summary: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7 },
  links: { flexDirection: 'row', justifyContent: 'center', flexWrap: 'wrap', columnGap: 19 },
  group: { flexDirection: 'row', gap: 5, minHeight: 48, alignItems: 'center' },
  remote: { position: 'absolute', left: 0, right: 0, overflow: 'hidden', backgroundColor: color.paper },
  fill: { flex: 1 },
  initial: { flex: 1, paddingHorizontal: 18 },
  body: { gap: 14, paddingHorizontal: 18, maxWidth: 720, width: '100%', alignSelf: 'center' },
  column: { paddingHorizontal: 10 },
  more: { paddingTop: 13 },
  flat: { borderRadius: 0, backgroundColor: color.paper },
  lift: { borderTopLeftRadius: 26, borderTopRightRadius: 26, borderRadius: 0, backgroundColor: color.paper,
    boxShadow: '0px -2px 8px rgba(25,43,36,.105)' },
})
