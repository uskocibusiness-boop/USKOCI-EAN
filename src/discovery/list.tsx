import { createContext, useCallback, useContext, type ReactNode } from 'react'
import { FlatList, StyleSheet, View } from 'react-native'
import BottomSheet, { BottomSheetFlatList } from '@gorhom/bottom-sheet'
import Animated, { useReducedMotion, type SharedValue } from 'react-native-reanimated'
import { router } from 'expo-router'
import { CaretDownIcon, CaretUpIcon, XIcon } from 'phosphor-react-native'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { JobCard } from '@/jobs/card'
import type { JobCardData } from '@/jobs/models'
import { LinkButton, Notice, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading } from '@/ui/page'
import { color } from '@/ui/theme'
import type { Filters } from './filters.ts'
import type { useResults } from './queries.ts'
import { nextLevel, type Level } from './results.ts'

type Props = {
  filters: Filters
  listOnly: boolean
  results: ReturnType<typeof useResults>
  level: Level
  setLevel: (level: Level) => void
  stops: [number, number, number]
  safe: number
  extra: number
  position: SharedValue<number>
  measure: (height: number) => void
  measureCard: (height: number) => void
  hidden: boolean
  edit: () => void
  exitGroup?: () => void
  clearMatch: () => void
  active: boolean
  revision: number
}

const Header = createContext<ReactNode>(null)
function Handle() { return useContext(Header) }

function Summary({ listOnly: remote, level, setLevel, measure, results }: Props) {
  const { t, language } = useLocale()
  const { first, result } = results
  const count = first ? countText('task', first.total, language) : result.isError ? t('Zadaci') : t('Učitavanje')
  const action = level === 2 ? t('Prikažite mapu') : level === 0 ? t('Podignite listu do pola') : t('Prikažite celu listu')
  const label = <T tone="action" style={s.count} accessibilityLiveRegion="polite">{count}</T>
  if (remote) return <View style={s.remoteHeader}>{label}</View>
  const Direction = level === 2 ? CaretDownIcon : CaretUpIcon
  return <Touch quiet style={s.header} onLayout={e => measure(Math.ceil(e.nativeEvent.layout.height))}
    onPress={() => setLevel(nextLevel(level))} testID="results-handle"
    accessibilityLabel={count + '. ' + action}
    accessibilityHint={level === 0 ? t('Podignite listu da vratite donju navigaciju.') : undefined}>
    <View style={s.notch} testID="sheet-grip" />
    <View style={s.summary}>
      <View style={s.balance} />
      {label}
      <Direction weight="bold" color={color.green} size={16} />
    </View>
  </Touch>
}

function NoResults({ results, filters, edit, clearMatch, exitGroup }: Props) {
  const t = useT()
  const { result } = results
  if (result.isPending) return null
  if (result.isError) return <Empty title={t('Podaci nisu učitani')} detail={explain(t, result.error)}
    action={t('Pokušajte ponovo')} onPress={() => void result.refetch({ cancelRefetch: false })} />
  if (exitGroup) return <Empty art="tasks" title={t('U ovoj grupi više nema otvorenih zadataka.')}
    action={t('Prikažite sve rezultate')} onPress={exitGroup} />
  if (filters.forMe) return <View style={{ alignItems: 'center' }}>
    <Empty art="tool" title={t('Nema zadataka za ovaj izbor.')} />
    <View style={s.links}>
      <LinkButton label={t('Svi zadaci')} onPress={clearMatch} />
      <LinkButton label={t('Radni profil')} onPress={() => router.push('/radni-profil')} />
    </View>
  </View>
  return <Empty art={filters.mode === 'REMOTE' ? 'remote' : 'tasks'} title={t('Nema zadataka za ovaj izbor.')}
    action={t('Izmenite filtere')} onPress={edit} />
}

function key(item: JobCardData) { return item.id }

export function ResultsList(props: Props) {
  const t = useT()
  const reduced = useReducedMotion()
  const { results: { items, result }, level, hidden, stops, listOnly: remote, setLevel } = props
  const load = () => {
    if (props.active && !hidden && (level === 2 || remote) && result.hasNextPage && !result.isFetching) {
      void result.fetchNextPage({ cancelRefetch: false })
    }
  }
  const { measureCard } = props
  const renderCard = useCallback(({ item, index }: { item: JobCardData; index: number }) => {
    const card = <JobCard job={item} />
    return index === 0 && !remote ?
      <View onLayout={event => measureCard(Math.ceil(event.nativeEvent.layout.height))}>{card}</View> : card
  }, [remote, measureCard])
  const cards = {
    data: items, renderItem: renderCard, keyExtractor: key,
    showsVerticalScrollIndicator: false,
    contentContainerStyle: [s.body, !remote && { paddingBottom: 23 + props.extra }], initialNumToRender: 4, maxToRenderPerBatch: 5, windowSize: 5,
    onEndReached: result.isError ? undefined : load, onEndReachedThreshold: .4,
    ListEmptyComponent: <NoResults {...props} />,
    ListHeaderComponent: items.length && (props.exitGroup || result.isRefetchError) ? <View>
      {props.exitGroup && <Touch style={s.group} onPress={props.exitGroup}>
        <XIcon color={color.green} size={17} />
        <T tone="detail" ink={color.green} style={{ flexShrink: 1 }}>{t('Prikažite sve rezultate')}</T>
      </Touch>}
      {result.isRefetchError && <Notice text={explain(t, result.error)} />}
    </View> : undefined,
    ListFooterComponent: result.isFetchingNextPage ? <Loading /> :
      items.length && result.hasNextPage ? <View style={s.more}>
        {result.isFetchNextPageError && <Notice text={explain(t, result.error)} />}
        <LinkButton style={{ alignSelf: 'center' }} label={result.isFetchNextPageError ? t('Pokušajte ponovo') :
          t('Prikažite još zadataka')} onPress={load} disabled={result.isFetching} />
      </View> : undefined,
  }
  const loading = result.isPending && !items.length
  const content = loading ? <View style={s.initial}>
    {props.active && !hidden && <ListLoading count={2} variant="tasks" />}
  </View> : <Reveal key={props.revision} style={s.fill}>
    {remote ? <FlatList {...cards} /> : <BottomSheetFlatList<JobCardData> {...cards} />}
  </Reveal>
  if (remote) return <View style={[s.remote, {
    bottom: props.safe + props.extra, height: Math.max(1, stops[2] - props.extra),
  }]}>
    <Summary {...props} />
    {content}
  </View>
  return <Header.Provider value={<Summary {...props} />}>
    <Animated.View style={[StyleSheet.absoluteFill, {
      transitionProperty: 'opacity', transitionDuration: reduced ? 0 : 120, opacity: hidden ? 0 : 1,
    }]} pointerEvents={hidden ? 'none' : 'box-none'}
      accessibilityElementsHidden={hidden} importantForAccessibility={hidden ? 'no-hide-descendants' : 'auto'}>
      <View pointerEvents="box-none" style={[StyleSheet.absoluteFill, { bottom: props.safe }]}>
        <BottomSheet index={level} snapPoints={stops} enableDynamicSizing={false} enablePanDownToClose={false}
          animatedPosition={props.position} enableOverDrag={false} animateOnMount={false}
          onChange={index => { if (index === 0 || index === 1 || index === 2) setLevel(index) }}
          handleComponent={Handle} accessible={false} backgroundStyle={level === 2 ? s.flat : s.lift}
          animationConfigs={reduced ? { duration: 0 } : { overshootClamping: true, dampingRatio: .8 }}>
          {content}
        </BottomSheet>
      </View>
      <View pointerEvents="none" style={[s.systemBar, { height: props.safe }]} />
    </Animated.View>
  </Header.Provider>
}

const s = StyleSheet.create({
  header: { minHeight: 62, alignItems: 'center', justifyContent: 'center', paddingTop: 9,
    paddingBottom: 7, paddingHorizontal: 17, gap: 9 },
  remoteHeader: { minHeight: 48, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 17 },
  systemBar: { position: 'absolute', bottom: 0, left: 0, right: 0, backgroundColor: color.paper },
  notch: { width: 37, height: 4, backgroundColor: color.strongLine, borderRadius: 5 },
  count: { flexShrink: 1, textAlign: 'center', fontVariant: ['tabular-nums'] },
  balance:{ width:16 },
  summary: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7 },
  links: { flexDirection: 'row', justifyContent: 'center', flexWrap: 'wrap', columnGap: 19 },
  group: { flexDirection: 'row', gap: 5, minHeight: 44, alignItems: 'center' },
  remote: { position: 'absolute', paddingTop: 9, left: 0, right: 0, backgroundColor: color.paper },
  fill: { flex: 1 },
  initial: { flex: 1, paddingHorizontal: 18, paddingTop: 7 },
  body: { gap: 14, paddingHorizontal: 18, paddingTop: 7, paddingBottom: 23, maxWidth: 720, width: '100%', alignSelf: 'center' },
  more: { paddingTop: 13 },
  flat: { borderRadius: 0, backgroundColor: color.paper },
  lift: { borderTopLeftRadius: 26, borderTopRightRadius: 26, borderRadius: 0, backgroundColor: color.paper,
    boxShadow: '0px -2px 8px rgba(25,43,36,.105)' },
})
