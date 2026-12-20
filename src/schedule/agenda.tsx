import { StyleSheet, View } from 'react-native'
import { router } from 'expo-router'
import { CaretRightIcon, LockSimpleIcon } from 'phosphor-react-native'
import { Portrait, Retry } from '@/account/shared'
import { usePages } from '@/data/pages'
import { useLocale, useT } from '@/i18n'
import { agreementState, amountText, priceUnit } from '@/jobs/format'
import { placeById, placeName } from '@/places'
import { Art } from '@/ui/art'
import { LinkButton, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Rule } from '@/ui/page'
import { card, color } from '@/ui/theme'
import { dayText, intervalText, validDate } from './dates.ts'
import { canEdit, type ScheduleRow, type Scheduled, type Scope } from './models.ts'

export function Summary({ item, day }: { item: Scheduled; day?: string }) {
  const { t, language } = useLocale()
  const place = item.placeId && placeById(item.placeId)
  const city = item.mode === 'REMOTE' ? t('Na daljinu') : place ? placeName(place, language) : item.placeName
  const context = [item.person, city].filter(Boolean).join(' · ')
  const role = item.owner ? t('Vaš zadatak') : t('Uskačete')
  const title = item.title || t('Dogovor')
  const schedule = item.startsAt && item.endsAt
    ? intervalText(item.startsAt, item.endsAt, item.zone, language, day)
    : item.state === 'CANCELLED' ? t('Otkazan')
    : validDate(item.flexibleDate) ? t('{date} · po dogovoru', { date: dayText(item.flexibleDate, language) })
    : t('Bez tačnog termina')
  return <View style={s.summary}>
    {item.state !== 'ACTIVE' && <T tone="small" muted>{agreementState(item.state, item.owner, t)}</T>}
    <T tone="card" accessibilityLabel={title + ', ' + role}>{title}</T>
    {!!context && <View style={s.line}>
      {!!item.person && <Portrait name={item.person} avatarId={item.avatarId} size={30} />}
      <T style={s.grow} tone="detail" muted>{context}</T>
    </View>}
    <View style={s.line}>
      <Art name="calendar" size={22} />
      <T tone="detail" style={s.grow}>{schedule}</T>
    </View>
    <View style={s.line}>
      <Art name="money" size={22} />
      <T tone="action" style={s.grow}>{amountText(item, language, t)} <T muted tone="small">{priceUnit(item.basis, t)}</T></T>
    </View>
  </View>
}

function AgendaCard({ item, day, pick, edit, onLeave }: {
  item: Scheduled; day?: string; pick: boolean; edit: (item: Scheduled) => void; onLeave?: () => void
}) {
  const { t, language } = useLocale()
  const { entry } = item
  const open = () => { onLeave?.(); router.push('/dogovor/' + item.id) }
  const personal = entry && (entry.startsAt
    ? intervalText(entry.startsAt, entry.endsAt, item.zone, language, day)
    : dayText(entry.date, language))
  return <View style={[card, s.card]}>
    <Touch onPress={pick ? () => edit(item) : open} quiet testID={'schedule-item-' + item.id} style={s.main}
      accessibilityHint={item.owner ? t('Vaš zadatak') : t('Uskačete')}>
      <View style={[s.edge, { backgroundColor: item.owner ? color.orange : color.green }]} />
      <Summary item={item} day={day} />
      <CaretRightIcon color={color.secondary} size={18} />
    </Touch>
    {!pick && (entry || canEdit(item)) && <>
      <Rule />
      <Touch onPress={() => edit(item)} quiet style={s.private} testID={'schedule-edit-' + item.id}>
        <View style={s.line}>
          <LockSimpleIcon color={color.green} size={19} />
          <T tone="action" style={s.grow} ink={color.green}>
            {entry ? t('Lični unos') : t('Dodajte lični unos')}
          </T>
          <CaretRightIcon color={color.green} size={17} />
        </View>
        {!!personal && <T tone="detail">{personal}</T>}
        {!!entry?.note && <T muted numberOfLines={3} tone="detail">{entry.note}</T>}
      </Touch>
    </>}
  </View>
}

export function Agenda({ scope, day, onEdit, onLeave }: {
  scope: Scope; day: string; onEdit: (item: Scheduled) => void; onLeave?: () => void
}) {
  const t = useT()
  const query = usePages<ScheduleRow>('schedule.list', scope === 'DAY' ? { scope, date: day } : { scope },
    last => ({ after: last.cursor, afterId: last.id }), { staleTime: 0 })
  if (query.isError) return <Retry error={query.error} reload={() => void query.refetch()} />
  if (query.isPending) return <ListLoading variant="messages" count={2} />
  if (!query.items.length) return <Empty art="calendar" title={scope === 'DAY'
    ? t('Za ovaj dan nema unosa.') : scope === 'FLEXIBLE' ? t('Svi dogovori imaju termin.') : t('Nema aktivnih dogovora.')} />
  return <Reveal style={s.list}>
    {query.items.map(item => <AgendaCard key={item.id} day={scope === 'DAY' ? day : undefined}
      item={item} pick={scope === 'ACTIVE'} edit={onEdit} onLeave={onLeave} />)}
    {query.hasNextPage && <LinkButton label={query.isFetchingNextPage ? t('Učitavanje') : t('Prikažite još')}
      disabled={query.isFetching} onPress={query.more} />}
  </Reveal>
}

const s = StyleSheet.create({
  list: { gap: 14 },
  card: { paddingHorizontal: 14 },
  main: { flexDirection: 'row', gap: 11, alignItems: 'center', paddingVertical: 16 },
  edge: { alignSelf: 'stretch', width: 4, borderRadius: 4 },
  summary: { flexGrow: 1, flexShrink: 1, gap: 7 },
  line: { flexDirection: 'row', gap: 9, alignItems: 'center' },
  grow: { flex: 1 },
  private: { gap: 5, paddingVertical: 12 },
})
