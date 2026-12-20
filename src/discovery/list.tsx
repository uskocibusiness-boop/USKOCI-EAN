import { createContext, useContext, type ReactNode } from 'react'
import { ActivityIndicator, FlatList, StyleSheet, View } from 'react-native'
import BottomSheet, { BottomSheetFlatList } from '@gorhom/bottom-sheet'
import Animated, { useReducedMotion, type SharedValue } from 'react-native-reanimated'
import { router } from 'expo-router'
import { ArrowClockwiseIcon, MapTrifoldIcon, XIcon } from 'phosphor-react-native'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { JobCard } from '@/jobs/card'
import type { JobCardData } from '@/jobs/models'
import { IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading } from '@/ui/page'
import { color } from '@/ui/theme'
import { appliedOrder, type Filters } from './filters.ts'
import type { useResults } from './queries.ts'
import { nextLevel, type Level } from './results.ts'
import { orderName } from './sorting.tsx'

type Props = {
  filters: Filters
  results: ReturnType<typeof useResults>
  level: Level
  setLevel: (level: Level) => void
  stops: [number, number, number]
  safe: number
  extra: number
  position: SharedValue<number>
  measure: (height: number) => void
  hidden: boolean
  sort: () => void
  edit: () => void
  exitGroup?: () => void
  clearMatch: () => void
  active: boolean
  revision: number
}

const Header = createContext<ReactNode>(null)
function Handle() { return useContext(Header) }

function Summary({ filters, level, setLevel, measure, sort, results, exitGroup }: Props) {
  const { t, language } = useLocale()
  const { first, result } = results
  const remote = filters.mode === 'REMOTE'
  const count = first ? countText('task', first.total, language) : result.isError ? t('Zadaci') : t('Učitavanje')
  const action = level === 2 ? t('Prikažite mapu') : level === 0 ? t('Podignite listu do pola') : t('Prikažite celu listu')
  const mixed = first && first.onSite > 0 && first.total > first.onSite && !exitGroup && filters.mode === 'ALL'
  const summary = <View style={s.summary}>
    <View style={s.left}>
      {level === 2 && !remote && <MapTrifoldIcon size={20} color={color.green} />}
      <T tone="detail" style={{ flexShrink: 1 }}>{count}</T>
    </View>
    {mixed ? <T tone="small" muted>{t('Na mapi {n} · Na daljinu {remote}',
      { n: first.onSite, remote: first.total - first.onSite })}</T> :
      remote ? <T tone="small" muted>{t('Na daljinu')}</T> : null}
  </View>
  return <View style={s.header} onLayout={e => measure(Math.ceil(e.nativeEvent.layout.height))}>
    {!remote && <Touch quiet onPress={() => setLevel(nextLevel(level))} style={s.grip}
      accessible={false} importantForAccessibility="no" testID="sheet-grip">
      <View style={s.notch} />
    </Touch>}
    <View style={s.line}>
      {remote ? summary : <Touch quiet style={s.summary} onPress={() => setLevel(nextLevel(level))}
        accessibilityLabel={count + '. ' + action} testID="results-handle"
        accessibilityHint={level === 0 ? t('Podignite listu da vratite donju navigaciju.') : undefined}>{summary}</Touch>}
      <Touch quiet style={s.order} onPress={sort} testID="results-sort" accessibilityHint={t('Redosled zadataka')}>
        <T tone="detail" muted style={{ textAlign: 'right' }}>{orderName(appliedOrder(filters), t)}</T>
      </Touch>
      {result.isRefetching ? <View style={s.busy}><ActivityIndicator color={color.green} /></View> :
        <IconButton label={t('Osvežite zadatke')} plain icon={ArrowClockwiseIcon} size={21} testID="results-refresh"
          ink={color.green} disabled={result.isFetching} onPress={() => void result.refetch()} />}
    </View>
    {exitGroup && <Touch style={s.group} onPress={exitGroup}>
      <XIcon color={color.green} size={17} />
      <T tone="detail" ink={color.green} style={{ flexShrink: 1 }}>{t('Prikažite sve rezultate')}</T>
    </Touch>}
  </View>
}

function NoResults({ results, filters, edit, clearMatch, exitGroup }: Props) {
  const t = useT()
  const { result } = results
  if (result.isPending) return null
  if (result.isError) return <Empty title={t('Podaci nisu učitani')} detail={explain(t, result.error)}
    action={t('Pokušajte ponovo')} onPress={() => void result.refetch()} />
  if (exitGroup) return <Empty title={t('U ovoj grupi više nema otvorenih zadataka.')}
    action={t('Prikažite sve rezultate')} onPress={exitGroup} />
  if (filters.forMe) return <View style={{ alignItems: 'center' }}>
    <Empty art="tool" title={t('Nema zadataka za ovaj izbor.')}
      detail={t('Proverite radni profil ili isključite „Za mene“ da pogledate i druge zadatke.')}
      action={t('Isključite „Za mene“')} onPress={clearMatch} />
    <LinkButton label={t('Radni profil')} style={{ alignSelf: 'center' }} onPress={() => router.push('/radni-profil')} />
  </View>
  return <Empty art={filters.mode === 'REMOTE' ? 'remote' : 'tasks'} title={t('Nema zadataka za ovaj izbor.')}
    action={t('Izmenite filtere')} onPress={edit} />
}

function renderCard({ item }: { item: JobCardData }) { return <JobCard job={item} /> }
function key(item: JobCardData) { return item.id }

export function ResultsList(props: Props) {
  const t = useT()
  const reduced = useReducedMotion()
  const { results: { items, result }, level, hidden, stops, filters, setLevel } = props
  const remote = filters.mode === 'REMOTE'
  const load = () => {
    if (props.active && !hidden && (level === 2 || remote) && result.hasNextPage && !result.isFetching) {
      void result.fetchNextPage()
    }
  }
  const cards = {
    data: items, renderItem: renderCard, keyExtractor: key,
    showsVerticalScrollIndicator: false,
    contentContainerStyle: [s.body, !remote && { paddingBottom: 23 + props.extra }], initialNumToRender: 4, maxToRenderPerBatch: 5, windowSize: 5,
    onEndReached: result.isError ? undefined : load, onEndReachedThreshold: .4,
    ListEmptyComponent: <NoResults {...props} />,
    ListHeaderComponent: items.length && result.isRefetchError ? <Notice text={explain(t, result.error)} /> : undefined,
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
  header: { paddingBottom: 5, paddingHorizontal: 17 },
  grip: { height: 21, justifyContent: 'center', alignItems: 'center' },
  systemBar: { position: 'absolute', bottom: 0, left: 0, right: 0, backgroundColor: color.paper },
  notch: { width: 37, height: 4, backgroundColor: color.strongLine, borderRadius: 5, alignSelf: 'center' },
  line: { flexDirection: 'row', alignItems: 'center', gap: 5 },
  left: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  summary: { flex: 1, minHeight: 46, justifyContent: 'center', gap: 2 },
  order: { minHeight: 46, flexShrink: 1, maxWidth: '40%', justifyContent: 'center', paddingHorizontal: 3 },
  busy: { width: 46, height: 46, alignItems: 'center', justifyContent: 'center' },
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
