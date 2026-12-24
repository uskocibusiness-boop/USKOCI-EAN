import { useState } from 'react'
import { FlatList, StyleSheet, View } from 'react-native'
import { useInfiniteQuery } from '@tanstack/react-query'
import { router, useLocalSearchParams } from 'expo-router'
import { back, Retry, useVisit } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { explain } from '@/data/errors'
import { useCommand } from '@/data/requests'
import { Failure, read } from '@/data/rpc'
import { useLocale, useT } from '@/i18n'
import { localeTags } from '@/region'
import { Art } from '@/ui/art'
import { Button, Chip, LinkButton, Notice, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { useAccessState, useExpired } from './access'
import { statusLabel, targetLabel, topicLabel } from './copy'
import { Editor } from './editor'
import { reportTarget, type Inbox, type Report, type Summary } from './model'

export function SupportScreen() {
  const t = useT()
  const target = reportTarget(useLocalSearchParams())
  const { account } = useAccount()
  if (!target) return <Screen title={t('Pomoć i podrška')} onBack={back}>
    <Empty title={t('Ovaj sadržaj više nije dostupan.')} action={t('Nazad')} onPress={back} />
  </Screen>
  return <PersonalInbox key={account.userId + JSON.stringify(target)} userId={account.userId} target={target} />
}

function PersonalInbox({ userId,target }: { userId: string; target: Report }) {
  const { t,language } = useLocale()
  const { enabled,focused,offline } = useAccessState()
  const visit = useVisit()
  const [office,change] = useState(false)
  const [compose,edit] = useState(!!target.topic)
  const claim = useCommand()
  const op = office ? 'support.queue' : 'support.inbox'
  const list = useInfiniteQuery({
    queryKey: [op,userId], initialPageParam: undefined as string | undefined,
    queryFn: ({ pageParam, signal }) => read<Inbox>(op,{ before: pageParam },signal),
    getNextPageParam: page => page.hasMore ? page.items.at(-1)?.id : undefined,
    enabled, retry: false, gcTime: 0, staleTime: 0,
    refetchInterval: enabled && office ? 60_000 : false,
  })
  const first = list.data?.pages[0]
  const expired = useExpired(first?.staffUntil)
  const date = new Intl.DateTimeFormat(localeTags[language],{
    day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit',
  })
  const open = async (item: Summary) => {
    const current = visit()
    if (claim.pending || !enabled) return
    if (item.canClaim) {
      const receipt = await claim.run('support.claim',{ caseId: item.id, version: item.version },['support.queue'])
      if (!receipt || !current() || receipt.id !== item.id) return
    }
    router.push('/podrska/' + item.id)
  }
  const row = ({ item }: { item: Summary }) => {
    const topic = [topicLabel(item.topic,t),item.targetKind && targetLabel(item.targetKind,t)].filter(Boolean).join(' · ')
    const progress = statusLabel(item.status,!office,t,item)
    const openLabel = item.canClaim ? t('Preuzmite predmet') : item.unread ? t('Nepročitano') : ''
    return <Touch style={s.row} quiet disabled={claim.pending} onPress={() => void open(item)}
      accessibilityLabel={[topic,item.number,progress,openLabel].filter(Boolean).join(', ')} testID="support-case">
      <View style={s.grow}>
        <T tone={item.unread ? 'action' : 'body'}>{topic}</T>
        <T tone="detail" ink={item.unread ? color.green : color.secondary}>{progress}</T>
        <T tone="small" muted>{item.number} · {date.format(new Date(item.updatedAt))}</T>
        {!!openLabel && item.canClaim && <T tone="action" ink={color.green}>{openLabel}</T>}
      </View>
      {item.unread && <View style={s.dot} />}
    </Touch>
  }

  const switchTo = (next: boolean) => { claim.clear(); change(next) }
  const unavailable = list.error instanceof Failure && list.error.code === 'UNAVAILABLE'
  const reload = () => { claim.clear(); void list.refetch() }
  const failure = list.isError && (!list.isFetchNextPageError || office)
  const empty = office ? t('Trenutno nema predmeta za pregled.') : t('Još nemate otvorenih predmeta.')
  return <Screen title={t('Pomoć i podrška')} onBack={back} scroll={false} testID="support-list">
    {offline ? <Empty title={t('Proverite vezu i pokušajte ponovo.')} /> :
      !enabled || list.isPending || (office && list.isRefetching) ? <Loading /> :
      (office && expired) || unavailable ? <Empty title={t('Ovaj sadržaj više nije dostupan.')}
        action={office ? t('Moji predmeti') : t('Nazad')} onPress={office ? () => switchTo(false) : back} /> :
      failure ? <Retry error={list.error} reload={reload} /> :
      <FlatList key={op} data={list.data?.pages.flatMap(p => p.items) ?? []} keyExtractor={item => item.id}
        renderItem={row} contentContainerStyle={s.list} ItemSeparatorComponent={Rule}
        refreshing={list.isRefetching} onRefresh={reload}
        ListHeaderComponent={<View style={s.header}>
          {first?.staff && !expired && <View style={s.tabs}>
            <Chip selected={!office} label={t('Moji predmeti')} onPress={() => switchTo(false)} disabled={claim.pending} />
            <Chip selected={office} label={t('Radni red')} onPress={() => switchTo(true)} disabled={claim.pending} />
          </View>}
          {office ? <T tone="detail" muted>{t('Preuzmite predmet da biste videli poruke. Pristup se evidentira.')}</T> : <>
            <View style={s.intro}>
              <Art name="support" size={64} />
              <T tone="detail" style={s.grow}>{t('Vaše poruke i fotografije vidi samo ovlašćena podrška.')}</T>
            </View>
            <Button label={t('Obratite se podršci')} onPress={() => edit(true)} testID="support-new" />
            <T tone="card" accessibilityRole="header">{t('Moji predmeti')}</T>
          </>}
          {!!claim.error && <><Notice text={explain(t,claim.error)} />
            <LinkButton label={t('Osvežite prikaz')} onPress={reload} /></>}
        </View>}
        ListEmptyComponent={<Empty title={empty} />}
        ListFooterComponent={list.isFetchingNextPage ? <Loading /> : list.hasNextPage ?
          <LinkButton label={list.isFetchNextPageError ? t('Pokušajte ponovo') : t('Prikažite ranije predmete')}
            onPress={() => void list.fetchNextPage()} /> : undefined} />}
    {focused && compose && <Editor draft={{ action: 'create', target }} blocked={!enabled}
      onClose={() => { edit(false); if (target.topic) back() }}
      onSent={id => {
        edit(false)
        if (target.topic) router.replace('/podrska/' + id)
        else router.push('/podrska/' + id)
      }} />}
  </Screen>
}

const s = StyleSheet.create({
  list: { paddingHorizontal: 20, paddingBottom: 26, flexGrow: 1, maxWidth: 720, width: '100%', alignSelf: 'center' },
  header: { gap: 16, paddingTop: 8 },
  tabs: { flexDirection: 'row', flexWrap: 'wrap', gap: 10 },
  intro: { flexDirection: 'row', alignItems: 'center', gap: 14 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 16, paddingVertical: 16 },
  grow: { flex: 1, gap: 4 },
  dot: { width: 9, height: 9, borderRadius: 5, backgroundColor: color.green },
})
