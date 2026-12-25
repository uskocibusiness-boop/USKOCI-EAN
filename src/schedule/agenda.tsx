import { useEffect, useMemo, useState } from 'react'
import { ActivityIndicator, AppState, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { CaretRightIcon, LockSimpleIcon } from '@/ui/icons'
import { Portrait, Retry } from '@/account/shared'
import { explain } from '@/data/errors'
import { usePages } from '@/data/pages'
import { useLocale } from '@/i18n'
import { agreementState, amountText, priceUnit } from '@/jobs/format'
import { placeById, placeName } from '@/places'
import { Art } from '@/ui/art'
import { LinkButton, Notice, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Rule } from '@/ui/page'
import { card, color } from '@/ui/theme'
import { useConversation } from './conversation.ts'
import { dayText, intervalText, longDay, validDate } from './dates.ts'
import { planDay, type DayItem } from './day-plan.ts'
import { canEdit, type ScheduleRow, type Scheduled, type Scope } from './models.ts'

// Update only when a real slot begins or ends, or when the app comes back.
// The containing calendar handles the next local midnight independently.
function useDayPlan(items: ScheduleRow[], day: string | undefined, complete: boolean) {
  const focused = useIsFocused()
  const [revision, tick] = useState(0)
  const plan = useMemo(() => day ? planDay(items, day, Date.now(), complete) : undefined,
    [items, day, complete, focused, revision])
  const boundary = plan?.refreshAt
  useEffect(() => {
    if (!focused || !day) return
    const refresh = () => tick(value => value + 1)
    const timer = boundary !== undefined && AppState.currentState === 'active'
      ? setTimeout(refresh, Math.max(0, boundary - Date.now()) + 50) : undefined
    const listener = AppState.addEventListener('change', state => {
      if (state === 'active') refresh()
      else clearTimeout(timer)
    })
    return () => { clearTimeout(timer); listener.remove() }
  }, [focused, day, boundary, revision])
  return plan
}

export function Summary({ item, day, plan }: { item: Scheduled; day?: string; plan?: DayItem }) {
  const { t, language } = useLocale()
  const place = item.placeId && placeById(item.placeId)
  const city = item.mode === 'REMOTE' ? t('Na daljinu') : place ? placeName(place, language) : item.placeName
  const context = [item.person, city].filter(Boolean).join(' · ')
  const role = item.owner ? t('Vaš zadatak') : t('Uskačete')
  const title = item.title || t('Dogovor')
  const standard = item.startsAt
    ? intervalText(item.startsAt, item.endsAt, item.zone, language, day)
    : item.state === 'CANCELLED' ? t('Otkazan')
    : validDate(item.flexibleDate) ? t('{date} · po dogovoru', { date: dayText(item.flexibleDate, language) })
    : t('Bez tačnog termina')
  const privateSlot = plan?.primary === 'personal' ? item.entry : null
  const clock = privateSlot ? privateSlot.startsAt
    ? intervalText(privateSlot.startsAt, privateSlot.endsAt, item.zone, language, day)
    : t('Lični unos') : standard
  return <View style={s.summary}>
    <View style={s.line}>
      {privateSlot ? <LockSimpleIcon size={19} color={color.green} /> : <Art name={plan ? 'clock' : 'calendar'} size={23} />}
      <T style={s.grow} tone={plan ? 'price' : 'detail'}>{clock}</T>
    </View>
    {(plan?.focus || plan?.overlap || privateSlot?.startsAt || item.state !== 'ACTIVE') && <View style={s.flags}>
      {plan?.focus && <T tone="label" style={s.focus} ink={color.green}>
        {plan.focus === 'NOW' ? t('U toku') : t('Sledeće')}
      </T>}
      {plan?.overlap && <T tone="label" style={s.overlap} ink={color.amber}>{t('U isto vreme')}</T>}
      {!!privateSlot?.startsAt && <T tone="small" muted>{t('Lični unos')}</T>}
      {item.state !== 'ACTIVE' && <T tone="small" muted>{agreementState(item.state, item.owner, t)}</T>}
    </View>}
    <T tone="card" accessibilityLabel={title + ', ' + role}>{title}</T>
    {!!context && <View style={s.line}>
      {!!item.person && <Portrait name={item.person} avatarId={item.avatarId} size={28} />}
      <T style={s.grow} tone="detail" muted>{context}</T>
    </View>}
    {privateSlot && <View style={s.line}>
      <Art name="calendar" size={21} />
      <T style={s.grow} muted tone="detail">{item.startsAt ? t('Dogovoreno') + ' · ' : ''}{standard}</T>
    </View>}
    <View style={s.line}>
      <Art name="money" size={22} />
      <T tone="action" style={s.grow}>{amountText(item, language, t)} <T muted tone="small">
        {priceUnit(item.basis, t)}{item.amount != null && ' · ' + t('predlog')}
      </T></T>
    </View>
  </View>
}

type Chat = ReturnType<typeof useConversation>

function AgendaCard({ item, day, plan, pick, edit, onLeave, chat }: {
  item: Scheduled; day?: string; plan?: DayItem; pick: boolean; edit: (item: Scheduled) => void
  onLeave?: () => void; chat: Chat
}) {
  const { t, language } = useLocale()
  const { entry } = item
  const open = () => { onLeave?.(); router.push('/dogovor/' + item.id) }
  const duplicate = entry?.startsAt && entry.startsAt === item.startsAt && entry.endsAt === item.endsAt
  const personal = entry && !duplicate && plan?.primary !== 'personal' && (entry.startsAt
    ? intervalText(entry.startsAt, entry.endsAt, item.zone, language, day)
    : dayText(entry.date, language))
  const reminder = entry?.remindAt && !entry.processedAt && canEdit(item)
    ? intervalText(entry.remindAt, null, item.zone, language, day) : null
  const message = !item.restricted && !!item.person
  const pending = chat.pending === item.id
  const editable = !!entry || canEdit(item)
  return <View style={[card, s.card]}>
    <Touch onPress={pick ? () => edit(item) : open} quiet testID={'schedule-item-' + item.id} style={s.main}
      accessibilityHint={pick ? t('Lični unos') : t('Otvorite dogovor')}>
      <View style={[s.edge, { backgroundColor: item.owner ? color.orange : color.green }]} />
      <Summary item={item} day={day} plan={plan} />
      <CaretRightIcon color={color.secondary} size={18} />
    </Touch>
    {!pick && (editable || message) && <>
      <Rule />
      <View style={s.actions}>
        {editable && <Touch onPress={() => edit(item)} quiet style={s.action} testID={'schedule-edit-' + item.id}>
          <LockSimpleIcon color={color.green} size={19} />
          <T style={s.shrink} tone="detail" ink={color.green}>{entry ? t('Lični unos') : t('Dodajte lični unos')}</T>
        </Touch>}
        {message && <Touch quiet disabled={!!chat.pending} accessibilityLabel={t('Privatan razgovor')}
          style={s.action} onPress={() => void chat.open(item)} testID={'schedule-chat-' + item.id}>
          {pending ? <ActivityIndicator color={color.green} size="small" /> : <Art name="chat" size={23} />}
          <T style={s.shrink} tone="detail" ink={color.green}>{t('Poruke')}</T>
        </Touch>}
      </View>
      {(!!personal || !!entry?.note || !!reminder) && <Touch quiet onPress={() => edit(item)} style={s.personal}
        accessibilityHint={t('Lični unos')}>
        {!!personal && <T tone="detail">{personal}</T>}
        {!!entry?.note && <T muted numberOfLines={3} tone="detail">{entry.note}</T>}
        {!!reminder && <T muted tone="small">{t('Podsetnik')} · {reminder}</T>}
      </Touch>}
      {chat.failure?.id === item.id && <Notice text={explain(t, chat.failure.error)} />}
    </>}
  </View>
}

export function Agenda({ scope, day, onEdit, onLeave, nextDay, onJump, covered }: {
  scope: Scope; day: string; onEdit: (item: Scheduled) => void; onLeave?: () => void
  covered?: boolean; nextDay?: string; onJump?: (day: string) => void
}) {
  const { t, language } = useLocale()
  const daily = scope === 'DAY'
  const query = usePages<ScheduleRow>('schedule.list', daily ? { scope, date: day } : { scope },
    last => ({ after: last.cursor, afterId: last.id }), { staleTime: 0 })
  const failed = query.isError && !query.isFetchNextPageError
  const chat = useConversation(failed || covered ? [] : query.items, onLeave)
  const plan = useDayPlan(query.items, daily ? day : undefined, !query.hasNextPage)
  if (failed) return <Retry error={query.error} reload={() => void query.refetch()} />
  if (query.isPending) return <ListLoading variant="messages" count={2} />
  if (!query.items.length && !daily) return <Empty art="calendar" title={scope === 'FLEXIBLE'
    ? t('Svi dogovori imaju termin.') : t('Nema aktivnih dogovora.')} />
  const jump = plan && !plan.upcoming && !query.hasNextPage && nextDay && onJump
    ? <Touch quiet style={s.jump} onPress={() => onJump(nextDay)} testID="schedule-jump">
      <Art name="calendar" size={37} />
      <View style={s.grow}>
        <T tone="small" muted>{t('Sledeći dan sa unosom')}</T>
        <T tone="action" ink={color.green}>{longDay(nextDay,language)}</T>
      </View>
      <CaretRightIcon size={19} color={color.green} />
    </Touch> : null
  return <Reveal style={s.list}>
    {!query.items.length && (jump ? <T tone="detail" muted>{t('Za ovaj dan nema unosa.')}</T>
      : <View style={s.empty}>
        <Art name="calendar" size={50} />
        <T style={s.grow} tone="body" muted>{t('Za ovaj dan nema unosa.')}</T>
      </View>)}
    {jump}
    {plan ? plan.rows.map(row => <AgendaCard key={row.item.id} day={day}
      item={row.item} plan={row} pick={false} edit={onEdit} chat={chat} />)
      : query.items.map(item => <AgendaCard key={item.id} item={item}
        pick={scope === 'ACTIVE'} edit={onEdit} onLeave={onLeave} chat={chat} />)}
    {query.isFetchNextPageError ? <LinkButton label={t('Pokušajte ponovo')}
      onPress={() => void query.fetchNextPage()} /> : query.hasNextPage && <LinkButton
      label={query.isFetchingNextPage ? t('Učitavanje') : t('Prikažite još')}
      disabled={query.isFetching} onPress={query.more} />}
  </Reveal>
}

const s = StyleSheet.create({
  list: { gap: 13 },
  card: { paddingHorizontal: 14 },
  main: { flexDirection: 'row', gap: 11, alignItems: 'center', paddingVertical: 15 },
  edge: { alignSelf: 'stretch', width: 4, borderRadius: 4 },
  summary: { flexGrow: 1, flexShrink: 1, gap: 7 },
  line: { flexDirection: 'row', gap: 9, alignItems: 'center' },
  grow: { flex: 1 },
  shrink: { flexShrink: 1 },
  flags: { flexDirection:'row', alignItems:'center', flexWrap:'wrap', gap:6 },
  focus: { borderRadius:10, paddingVertical:3, paddingHorizontal:9, backgroundColor:color.tint, overflow:'hidden' },
  overlap: { borderRadius:10, paddingVertical:3, paddingHorizontal:9, backgroundColor:color.warm, overflow:'hidden' },
  actions: { flexDirection:'row', flexWrap:'wrap', alignItems:'center', justifyContent:'space-between', columnGap:8 },
  action: { flexDirection:'row', minHeight:48, gap:7, maxWidth:'100%', alignItems:'center', paddingVertical:6 },
  personal: { gap: 5, paddingBottom: 13 },
  empty: { flexDirection:'row', gap:15, alignItems:'center', paddingVertical:12 },
  jump: { flexDirection:'row', alignItems:'center', gap:12, borderRadius:18, paddingVertical:12, paddingHorizontal:13,
    backgroundColor:color.tint },
})
