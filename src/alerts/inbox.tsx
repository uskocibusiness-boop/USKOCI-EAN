import { useRef, useState } from 'react'
import { ActivityIndicator, FlatList, StyleSheet, View } from 'react-native'
import { useInfiniteQuery, useQueryClient } from '@tanstack/react-query'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import { GearSixIcon, ChatCircleIcon, ListChecksIcon, PaperPlaneTiltIcon, WalletIcon, HandshakeIcon,
  CalendarBlankIcon, QuestionIcon, StarIcon, ClockIcon, LifebuoyIcon, UserCircleIcon, type Icon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { back, useVisit } from '@/account/shared'
import { explain } from '@/data/errors'
import { commit, read } from '@/data/rpc'
import { useLocale } from '@/i18n'
import { ListLoading, Reveal } from '@/ui/loading'
import { localeTags } from '@/region'
import { IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { DeviceAlerts } from './device'
import { inboxCopy, inboxCounterpart } from './entry'
import { openAlert, refreshInbox } from './runtime'
import { nextAlertPage, type AlertCursor, type AlertItem, type AlertKind, type AlertPage } from './routes'

const subjects: Record<AlertKind,Icon> = {
  MESSAGE:ChatCircleIcon, TASK_MATCH:ListChecksIcon, APPLICATION:PaperPlaneTiltIcon, OFFER:WalletIcon,
  SELECTION:HandshakeIcon, AGREEMENT:CalendarBlankIcon, QUESTION:QuestionIcon, REVIEW:StarIcon,
  REMINDER:ClockIcon, SUPPORT:LifebuoyIcon, ACCOUNT:UserCircleIcon,
}

export function AlertsScreen() {
  const { language,t } = useLocale()
  const { account } = useAccount()
  const { status } = useLocalSearchParams<{ status?: string }>()
  const cache = useQueryClient()
  const visit = useVisit()
  const focused = useIsFocused()
  const active = useRef(false)
  const [pending,setPending] = useState<string>()
  const [failure,setFailure] = useState<unknown>()
  const query = useInfiniteQuery({
    queryKey: ['alerts.list',account.userId],
    enabled: focused && status !== 'unavailable',
    initialPageParam: {} as AlertCursor,
    queryFn: ({ pageParam,signal }) => read<AlertPage>('alerts.list',{ ...pageParam,limit: 25 },signal),
    getNextPageParam: nextAlertPage,
    staleTime: 0,
  })
  const items = query.data?.pages.flatMap(p => p.items) ?? []
  const unread = query.data?.pages[0]?.unread ?? 0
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
      if (all) await commit('alerts.readAll',{ id })
      else await openAlert(id,account.userId,current)
      refreshInbox(cache,account.userId)
    } catch (error) {
      if (current()) {
        refreshInbox(cache,account.userId,error)
        setFailure(error)
      }
    } finally {
      active.current = false
      setPending(undefined)
    }
  }
  function entry({ item }: { item: AlertItem }) {
    const { title,detail,partialUnread } = inboxCopy(item,language)
    const name = inboxCounterpart(item)
    const Mark = subjects[item.kind]
    const time = date.format(new Date(item.createdAt))
    const state = item.read ? '' : [t('Nepročitano'),partialUnread].filter(Boolean).join(' ')
    return <Touch style={s.row} quiet disabled={!!pending} onPress={() => void select(item.id)}
      accessibilityLabel={[title,detail,name,state,time].filter(Boolean).join(', ')} testID={'alert-' + item.kind}>
      <View style={[s.symbol,!item.read && {backgroundColor:color.tint}]}>
        <Mark size={22} color={item.read ? color.secondary : color.green}/>
      </View>
      <View style={s.copy}>
        <T tone={item.read ? 'body' : 'action'} muted={item.read}>{title}</T>
        {detail ? <T tone="detail" muted={item.read}>{detail}</T> : null}
        <T tone="small" muted>{name ? name + ' · ' + time : time}</T>
      </View>
      {pending === item.id ? <ActivityIndicator color={color.green} /> : !item.read && (partialUnread ?
        <View style={s.badge}><T tone="label" ink={color.paper}>{partialUnread}</T></View> :
        <View style={s.dot} />)}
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
    {query.isPending ? <ListLoading count={3} variant="messages" /> :
      query.isError && !query.isFetchNextPageError ? <Empty title={t('Proverite vezu i pokušajte ponovo.')}
        action={retry} onPress={() => void query.refetch()} /> :
      <Reveal style={{flex:1}}><FlatList data={items} renderItem={entry} keyExtractor={item => item.id}
        contentContainerStyle={s.list} ItemSeparatorComponent={Rule}
        refreshing={query.isRefetching} onRefresh={() => { setFailure(undefined); void query.refetch() }}
        ListHeaderComponent={<View style={s.header}>
          <DeviceAlerts compact />
          {status === 'retry' && <Notice kind="info" text={t('Izaberite obaveštenje da pokušate ponovo.')} />}
          <Notice text={explain(t,failure)} />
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
  header: { gap: 10 },
  symbol: { width:40,height:40,borderRadius:20,alignItems:'center',justifyContent:'center',backgroundColor:color.wash },
  row: { flexDirection: 'row', alignItems: 'center', minHeight: 74, gap: 14, paddingVertical: 13 },
  copy: { flex: 1, gap: 4 },
  badge: { backgroundColor:color.green,borderRadius:16,minWidth:26,minHeight:26,
    alignItems:'center',justifyContent:'center',paddingHorizontal:7 },
  dot: { width: 9,height: 9,borderRadius: 5,backgroundColor: color.green },
})
