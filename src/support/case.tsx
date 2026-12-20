import { useEffect, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { useQuery } from '@tanstack/react-query'
import { useLocalSearchParams } from 'expo-router'
import { back, Retry } from '@/account/shared'
import { isUuid } from '@/alerts/routes'
import { useAccount } from '@/auth/account'
import { Failure } from '@/data/rpc'
import { useLocale, useT } from '@/i18n'
import { MediaPhoto, VoicePlayer } from '@/media'
import { localeTags } from '@/region'
import { Button, LinkButton, Notice, T } from '@/ui/controls'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { casePage, useAccessState, useExpired } from './access'
import { actionLabel, effectLabel, entryLabel, publicReasonLabel, reasonLabel, statusLabel, targetLabel, topicLabel } from './copy'
import { Editor } from './editor'
import { actions, type ActiveDraft, type Entry } from './model'

function Unavailable() {
  const t = useT()
  return <Screen title={t('Pomoć i podrška')} onBack={back}>
    <Empty title={t('Ovaj sadržaj više nije dostupan.')} action={t('Nazad')} onPress={back} />
  </Screen>
}

export function CaseScreen() {
  const { account } = useAccount()
  const { id } = useLocalSearchParams()
  return isUuid(id) ? <History key={account.userId + id} userId={account.userId} id={id} /> : <Unavailable />
}

function History({ id,userId }: { id: string; userId: string }) {
  const t = useT()
  const { enabled,focused,offline } = useAccessState()
  const [before,setBefore] = useState<number>()
  const [draft,edit] = useState<ActiveDraft>()
  const query = useQuery({
    queryKey: ['support.get',userId,id,before],
    queryFn: ({ signal }) => casePage(id,before,signal),
    enabled, gcTime: 0, staleTime: 0, retry: false,
    // The staff view grant lasts two minutes. Re-check while actually open.
    refetchInterval: state => enabled && state.state.data?.mine === false ? 75_000 : false,
  })
  const item = query.data
  const expired = useExpired(item?.staffUntil)
  const denied = expired || (query.error instanceof Failure && ['UNAVAILABLE','SESSION_EXPIRED'].includes(query.error.code))
  const staffVisible = !!item && !item.mine && enabled && !expired && !query.isError
  useEffect(() => {
    if (draft && (!focused || (!draft.item.mine && !staffVisible))) edit(undefined)
  },[draft,staffVisible,focused])
  const reload = () => { if (before != null) setBefore(undefined); else void query.refetch() }
  if (denied) return <Unavailable />
  const waiting = !enabled || !item || (!item.mine && query.isFetching)
  const latest = before == null
  const mayEdit = !!draft && focused && (draft.item.mine || staffVisible)
  const options = item && latest ? actions(item) : []
  return <Screen title={item && !waiting ? item.number : t('Pomoć i podrška')} onBack={back}
    testID="support-history" key={before ?? 'current'}>
    {offline ? <Empty title={t('Proverite vezu i pokušajte ponovo.')} /> :
      query.isError ? <Retry error={query.error} reload={reload} /> :
      waiting ? <Loading /> : <>
        <View style={s.group}>
          <T tone="card">{topicLabel(item.topic,t)}</T>
          <T tone="action" ink={color.green}>{statusLabel(item.status,item.mine,t)}</T>
          {item.targetKind && <T tone="detail" muted>{targetLabel(item.targetKind,t)}</T>}
          {item.notice && item.targetKind && <>
            <Notice kind={item.notice.active ? 'warning' : 'info'}
              text={item.notice.active ? effectLabel(item.targetKind,t) : t('Ograničenje je ukinuto.')} />
            <T tone="detail">{publicReasonLabel(item.notice.basis,t)}</T>
            {!!item.notice.excerpt && <T>{item.notice.excerpt}</T>}
          </>}
          {!item.mine && !!item.excerpt && <>
            <T tone="label" muted>{item.targetKind === 'ASSISTANT'
              ? t('Izvod iz odgovora pomoćnika') : t('Sadržaj u trenutku prijave')}</T>
            <T>{item.excerpt}</T>
          </>}
          {!item.mine && item.targetChanged && <Notice kind="warning"
            text={item.targetKind === 'ASSISTANT' ? t('Ovaj sadržaj više nije dostupan.')
              : t('Sadržaj se promenio. Ograničenje nije primenjeno.')} />}
          {!item.mine && item.evidence?.map(file => file.kind === 'MESSAGE_VOICE'
            ? <VoicePlayer key={file.id} mediaId={file.id} durationMs={file.durationMs} />
            : <MediaPhoto key={file.id} mediaId={file.id} label={t('Fotografija iz prijavljenog sadržaja')}
              fit="contain" style={s.photo} />)}
        </View>
        {!item.mine && <Notice kind="info" text={t('Pristup je zabeležen. Odgovor vidi podnosilac predmeta.')} />}
        {item.hasEarlier && item.events[0] &&
          <LinkButton label={t('Prikažite ranije poruke')} onPress={() => setBefore(item.events[0].version)} />}
        {item.events.map(event => <HistoryEvent key={event.id} event={event} mine={item.mine} notice={!!item.notice} />)}
        {!latest && <Button label={t('Povratak na najnovije poruke')} variant="soft" onPress={reload} />}
        {options.length > 0 && <Rule />}
        {options.map((action,index) => <Button key={action} label={actionLabel(action,t)}
          variant={index === 0 && action !== 'close' ? 'primary' : 'secondary'}
          testID={'support-' + action} disabled={query.isFetching}
          onPress={() => edit({ action, item: {
            id: item.id, version: item.version, mine: item.mine, topic: item.topic, targetKind: item.targetKind,
            isNotice: !!item.notice, canRestrict: item.canRestrict, ownPrivacy: item.ownPrivacy, targetChanged: item.targetChanged,
          } })} />)}
        {latest && <LinkButton label={t('Osvežite prikaz')} onPress={reload} disabled={query.isFetching} />}
      </>}
    {mayEdit && <Editor draft={draft}
      blocked={!enabled || query.isError || query.isFetching} stale={item?.version !== draft.item.version}
      onClose={() => { edit(undefined); reload() }}
      onSent={() => {
        edit(undefined)
        if (draft.action === 'close' && !draft.item.mine) back()
      }} />}
  </Screen>
}

function HistoryEvent({ event, mine, notice }: { event: Entry; mine: boolean; notice: boolean }) {
  const { language,t } = useLocale()
  const date = new Intl.DateTimeFormat(localeTags[language],{
    day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit',
  }).format(new Date(event.createdAt))
  return <View style={[s.entry,event.role === 'AGENT' && event.kind !== 'CLAIM' && s.staff]}>
    <T tone="label" muted>{date}</T>
    <T tone="action">{notice && event.kind === 'DECIDE'
      ? event.version === 1 ? t('Ograničenje je uvedeno.') :
        event.outcome === 'ACCEPTED' ? t('Ograničenje je ukinuto.') : t('Ograničenje ostaje.')
      : entryLabel(event,mine,t)}</T>
    {!!event.reason && !notice && <T tone="detail" ink={color.green}>{reasonLabel(event.reason,t)}</T>}
    {!!event.text && <T>{event.text}</T>}
    {event.mediaId && <MediaPhoto mediaId={event.mediaId} label={t('Fotografija uz poruku')}
      fit="contain" style={s.photo} />}
  </View>
}

const s = StyleSheet.create({
  group: { gap: 7, paddingBottom: 9 },
  entry: { gap: 6, paddingVertical: 8 },
  staff: { backgroundColor: color.tint, borderRadius: 18, paddingVertical: 16, paddingHorizontal: 16 },
  photo: { width: '100%', height: 295, borderRadius: 12, backgroundColor: color.wash },
})
