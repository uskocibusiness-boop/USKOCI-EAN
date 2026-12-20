import { useRef, useState } from 'react'
import { ActivityIndicator, FlatList, StyleSheet, View } from 'react-native'
import { useInfiniteQuery, useQueryClient } from '@tanstack/react-query'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import { GearSixIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { back, useVisit } from '@/account/shared'
import { explain } from '@/data/errors'
import { commit, read } from '@/data/rpc'
import { useLocale, type Translator } from '@/i18n'
import { localeTags } from '@/region'
import { Art, type Subject } from '@/ui/art'
import { IconButton, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { DeviceAlerts } from './device'
import { openAlert } from './runtime'
import type { AlertItem, AlertKind, AlertPage } from './routes'

function label(kind: AlertKind,t: Translator): [Subject,string] {
  switch (kind) {
    case 'MESSAGE': return ['chat',t('Nova poruka')]
    case 'TASK_MATCH': return ['tasks',t('Zadatak za vas')]
    case 'APPLICATION': return ['applications',t('Novosti o prijavi')]
    case 'OFFER': return ['money',t('Novosti o ponudi')]
    case 'SELECTION': return ['agreements',t('Dogovor je potvrđen')]
    case 'AGREEMENT': return ['agreements',t('Novosti o dogovoru')]
    case 'QUESTION': return ['chat',t('Javno pitanje ili odgovor')]
    case 'REVIEW': return ['people',t('Novosti o oceni')]
    case 'REMINDER': return ['clock',t('Podsetnik za dogovor')]
    case 'SUPPORT': return ['support',t('Odgovor podrške')]
    case 'ACCOUNT': return ['document',t('Novosti o nalogu')]
  }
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
    initialPageParam: undefined as string | undefined,
    queryFn: ({ pageParam,signal }) => read<AlertPage>('alerts.list',{ before: pageParam,limit: 25 },signal),
    getNextPageParam: last => last.hasMore ? last.items.at(-1)?.id : undefined,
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
      void cache.invalidateQueries({ predicate: q => String(q.queryKey[0]).startsWith('alerts.') })
    } catch (error) {
      if (current()) setFailure(error)
    } finally {
      active.current = false
      setPending(undefined)
    }
  }
  function entry({ item }: { item: AlertItem }) {
    const [art,text] = label(item.kind,t)
    const time = date.format(new Date(item.createdAt))
    const state = item.read ? '' : t('Nepročitano')
    return <Touch style={s.row} quiet disabled={!!pending} onPress={() => void select(item.id)}
      accessibilityLabel={[state,text,time].filter(Boolean).join(', ')} testID={'alert-' + item.kind}>
      <Art name={art} size={36} />
      <View style={s.copy}>
        <T tone={item.read ? 'body' : 'action'} muted={item.read}>{text}</T>
        <T tone="small" muted>{time}</T>
      </View>
      {pending === item.id ? <ActivityIndicator color={color.green} /> : !item.read && <View style={s.dot} />}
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
    {query.isPending ? <Loading /> :
      query.isError && !query.isFetchNextPageError ? <Empty title={t('Proverite vezu i pokušajte ponovo.')}
        action={retry} onPress={() => void query.refetch()} /> :
      <FlatList data={items} renderItem={entry} keyExtractor={item => item.id}
        contentContainerStyle={s.list} ItemSeparatorComponent={Rule}
        refreshing={query.isRefetching} onRefresh={() => { setFailure(undefined); void query.refetch() }}
        ListHeaderComponent={<View style={s.header}>
          <DeviceAlerts compact />
          {status === 'retry' && <Notice kind="info" text={t('Izaberite obaveštenje da pokušate ponovo.')} />}
          <Notice text={explain(t,failure)} />
          {unread > 0 && items[0] && <LinkButton label={t('Označite sve kao pročitano')} disabled={!!pending}
            onPress={() => void select(items[0].id,true)} testID="alerts-read-all" />}
        </View>}
        ListEmptyComponent={<Empty art="chat" title={t('Još nema obaveštenja')}
          detail={t('Ovde ćete videti novosti o zadacima, prijavama i dogovorima.')} />}
        ListFooterComponent={query.isFetchingNextPage ? <Loading /> : query.hasNextPage ?
          <LinkButton label={query.isFetchNextPageError ? retry : t('Prikažite ranija obaveštenja')}
            onPress={() => void query.fetchNextPage()} /> : undefined} />}
  </Screen>
}

const s = StyleSheet.create({
  list: { paddingHorizontal: 20, paddingBottom: 24, flexGrow: 1, maxWidth: 720, width: '100%', alignSelf: 'center' },
  header: { gap: 10 },
  row: { flexDirection: 'row', alignItems: 'center', minHeight: 74, gap: 14, paddingVertical: 13 },
  copy: { flex: 1, gap: 4 },
  dot: { width: 9,height: 9,borderRadius: 5,backgroundColor: color.green },
})
