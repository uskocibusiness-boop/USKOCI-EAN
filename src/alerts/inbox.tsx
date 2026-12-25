import { useRef, useState } from 'react'
import { ActivityIndicator, FlatList, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useInfiniteQuery, useQueryClient } from '@tanstack/react-query'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import { CaretRightIcon, GearSixIcon, ChatCircleIcon, ListChecksIcon, PaperPlaneTiltIcon, WalletIcon, HandshakeIcon,
  CalendarBlankIcon, QuestionIcon, StarIcon, ClockIcon, LifebuoyIcon, UserCircleIcon, type Icon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { back, useVisit } from '@/account/shared'
import { explain } from '@/data/errors'
import { commit, read } from '@/data/rpc'
import { useLocale } from '@/i18n'
import { ListLoading, Reveal } from '@/ui/loading'
import { localeTags } from '@/region'
import { useResults } from '@/messages/use-results'
import { IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { countMark } from './activity'
import { DeviceAlerts } from './device'
import { inboxCopy, inboxCounterpart } from './entry'
import { openAlert, refreshInbox, retryAlert } from './runtime'
import { nextAlertPage, type AlertCursor, type AlertItem, type AlertKind, type AlertPage } from './routes'

const subjects: Record<AlertKind,Icon> = {
  MESSAGE:ChatCircleIcon, TASK_MATCH:ListChecksIcon, APPLICATION:PaperPlaneTiltIcon, OFFER:WalletIcon,
  SELECTION:HandshakeIcon, AGREEMENT:CalendarBlankIcon, QUESTION:QuestionIcon, REVIEW:StarIcon,
  REMINDER:ClockIcon, SUPPORT:LifebuoyIcon, ACCOUNT:UserCircleIcon,
}

export function AlertsScreen() {
  const { language,t } = useLocale()
  const { account } = useAccount()
  const { status,retryKey } = useLocalSearchParams<{ status?: string;retryKey?:string }>()
  const cache = useQueryClient()
  const resume = status==='retry' ? retryAlert(cache,account.userId,retryKey) : undefined
  const visit = useVisit()
  const focused = useIsFocused()
  const active = useRef(false)
  const [pending,setPending] = useState<string>()
  const [failure,setFailure] = useState<{id?:string;error:unknown}>()
  const query = useInfiniteQuery({
    queryKey: ['alerts.list',account.userId],
    enabled: focused && status !== 'unavailable',
    initialPageParam: {} as AlertCursor,
    queryFn: ({ pageParam,signal }) => read<AlertPage>('alerts.list',{ ...pageParam,limit: 25 },signal),
    getNextPageParam: nextAlertPage,
    staleTime: 0,
  })
  const items = query.data?.pages.flatMap(p => p.items) ?? []
  // The header can be offscreen. Keep an opening error with its row while it exists.
  const failedRow = failure?.id && failure.id!==resume ? items.find(item=>item.id===failure.id) : undefined
  const message = explain(t,failure?.error)
  const notice = failedRow ? undefined : message
  const unread = query.data?.pages[0]?.unread ?? 0
  const { width,fontScale } = useWindowDimensions()
  const tight = width < 360 || fontScale > 1.25
  const { refresh,refreshing } = useResults(query,account.userId,items.length)
  const date = new Intl.DateTimeFormat(localeTags[language],{
    day: 'numeric',month: 'short',hour: '2-digit',minute: '2-digit',
  })

  async function select(id: string,all = false) {
    if (active.current) return
    active.current = true
    const current = visit()
    setPending(all ? 'all' : id)
    setFailure(undefined)
    try {
      if (all) {
        await commit('alerts.readAll',{ id })
        refreshInbox(cache,account.userId)
      } else await openAlert(id,account.userId,current,cache)
    } catch (error) {
      if (current()) {
        refreshInbox(cache,account.userId,error)
        setFailure({id:all ? undefined : id,error})
      }
    } finally {
      active.current = false
      setPending(undefined)
    }
  }
  function pull() {
    if (!focused || active.current || refreshing || query.isFetching) return
    setFailure(undefined)
    void cache.invalidateQueries({ queryKey:['alerts.unread',{navigation:true}],exact:true },{ cancelRefetch:false })
    void refresh()
  }
  function entry({ item }: { item: AlertItem }) {
    // Only this event carries the task's public budget where a bid could be
    // expected. Keep the shared safety checks for both the title and place.
    const incoming = item.kind === 'APPLICATION' && item.summary?.cue === 'APPLICATION'
    const { title:headline,detail,partialUnread } = inboxCopy(incoming ?
      { ...item,summary:{ ...item.summary,amount:undefined } } : item,language)
    const person = inboxCounterpart(item)
    const title = incoming ? [t('Nova prijava'),person].filter(Boolean).join(' · ') : headline
    const name = incoming ? undefined : person
    const Mark = subjects[item.kind]
    const time = date.format(new Date(item.createdAt))
    const state = item.read ? '' : [t('Nepročitano'),partialUnread].filter(Boolean).join(' ')
    const opening = pending === item.id
    const issue = failedRow?.id===item.id ? message : undefined
    return <Touch style={[s.row,tight && s.tight]} quiet disabled={!!pending} dimWhenDisabled={false}
      accessibilityState={{busy:opening}} onPress={() => void select(item.id)}
      accessibilityLabel={[title,detail,name,state,time,issue].filter(Boolean).join(', ')} testID={'alert-' + item.kind}>
      <View style={[s.symbol,!item.read && {backgroundColor:color.tint}]}>
        <Mark size={22} color={item.read ? color.secondary : color.green}/>
      </View>
      <View style={s.copy}>
        <T tone="action" muted={item.read}>{title}</T>
        {!!issue && <T tone="small" accessibilityLiveRegion="polite" ink={color.danger}>{issue}</T>}
        {detail ? <T tone="detail" muted={item.read}>{detail}</T> : null}
        <View style={s.meta}>
          {name && <T tone="small" muted style={s.caption}>{name}</T>}
          <T tone="small" muted style={s.caption}>{time}</T>
        </View>
      </View>
      <View style={[s.indicator,item.kind === 'MESSAGE' && item.count > 1 && s.group]}
        accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {opening ? <ActivityIndicator size="small" color={color.green}/> :
          item.read ? <CaretRightIcon color={color.secondary} size={17}/> :
          partialUnread ? <View style={s.badge}>
            <T tone="label" ink={color.paper} maxFontSizeMultiplier={1.2}>{countMark(partialUnread)}</T>
          </View> : <View style={s.dot}/>}
      </View>
    </Touch>
  }
  const title = t('Obaveštenja')
  const retry = t('Pokušajte ponovo')
  if (status === 'unavailable') return <Screen title={title} onBack={back}>
    <Empty title={t('Ovaj sadržaj više nije dostupan.')} action={t('Nazad')} onPress={back} />
  </Screen>
  return <Screen title={title} onBack={back} scroll={false} testID="alerts"
    end={<IconButton icon={GearSixIcon} label={t('Podešavanja obaveštenja')}
      onPress={() => router.push('/podesavanja/obavestenja')} />}>
    {resume && <View style={[s.header,{paddingHorizontal:tight?14:20,paddingBottom:12}]}>
      <Notice kind="info" text={notice ?? t('Proverite vezu i pokušajte ponovo.')} />
      <LinkButton testID="alert-retry" label={retry} disabled={!!pending} onPress={()=>void select(resume)}/>
    </View>}
    {resume && (query.isPending || query.isError) ? null : query.isPending ? <ListLoading count={3} variant="messages" /> :
      query.isError && !query.isFetchNextPageError ? <Empty title={t('Proverite vezu i pokušajte ponovo.')}
        action={retry} onPress={() => void query.refetch()} /> :
      <Reveal style={{flex:1}}><FlatList data={items} renderItem={entry} keyExtractor={item => item.id}
        contentContainerStyle={[s.list,tight && s.narrow]} ItemSeparatorComponent={Rule}
        refreshing={refreshing} onRefresh={pull}
        ListHeaderComponent={<View style={s.header}>
          <DeviceAlerts compact />
          {!resume && !retryKey && status === 'retry' && <Notice kind="info" text={t('Izaberite obaveštenje da pokušate ponovo.')} />}
          {!resume && <Notice text={notice} />}
          {unread > 0 && items[0] && <LinkButton label={t('Označite sve kao pročitano')} disabled={!!pending}
            onPress={() => void select(items[0].id,true)} testID="alerts-read-all" />}
        </View>}
        ListEmptyComponent={<Empty title={t('Još nema obaveštenja')}
          detail={t('Ovde ćete videti novosti o zadacima, prijavama i dogovorima.')} />}
        ListFooterComponent={query.isFetchingNextPage ? <Loading /> : query.hasNextPage ?
          <LinkButton label={query.isFetchNextPageError ? retry : t('Prikažite ranija obaveštenja')}
            onPress={() => void query.fetchNextPage()} /> : undefined} /></Reveal>}
  </Screen>
}

const s = StyleSheet.create({
  list: { paddingHorizontal: 20, paddingBottom: 24, flexGrow: 1, maxWidth: 720, width: '100%', alignSelf: 'center' },
  narrow: { paddingHorizontal: 14 },
  header: { gap: 10 },
  symbol: { width:40,height:40,borderRadius:20,alignItems:'center',justifyContent:'center',backgroundColor:color.wash },
  row: { flexDirection: 'row', alignItems: 'center', minHeight: 74, gap: 14, paddingVertical: 13 },
  tight: { gap: 8 },
  copy: { flex: 1, minWidth: 0, gap: 4 },
  meta: { flexDirection:'row', flexWrap:'wrap', alignItems:'baseline', justifyContent:'space-between', columnGap:10 },
  caption: { maxWidth:'100%' },
  indicator: { width:24, minHeight:26, alignItems:'center', justifyContent:'center' },
  group: { width:42 },
  badge: { backgroundColor:color.green,borderRadius:16,minWidth:26,minHeight:26,
    alignItems:'center',justifyContent:'center',paddingHorizontal:4 },
  dot: { width: 9,height: 9,borderRadius: 5,backgroundColor: color.green },
})
