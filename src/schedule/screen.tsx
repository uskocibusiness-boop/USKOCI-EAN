import { useEffect, useMemo, useState } from 'react'
import { AppState, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import { CaretRightIcon, PlusIcon } from '@/ui/icons'
import { accountId } from '@/account/logic'
import { back, Retry } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { useRead } from '@/data/requests'
import { useLocale } from '@/i18n'
import { instantMillis, localDateTime, localDayRange, markets, shiftLocalDate } from '@/region'
import { Art } from '@/ui/art'
import { IconButton, LinkButton, Row, T, Touch } from '@/ui/controls'
import { Empty, Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { Agenda } from './agenda.tsx'
import { Calendar, DatePicker, Legend, Periods } from './calendar.tsx'
import { periodGrid, selectedDay, validDate, type Period } from './dates.ts'
import { nextMarkedDay } from './day-plan.ts'
import { EditEntry } from './editor.tsx'
import type { ScheduleDays, Scheduled } from './models.ts'

function useToday(zone: string) {
  const focused = useIsFocused()
  const [day, setDay] = useState(() => localDateTime(Date.now(), zone).date)
  useEffect(() => {
    if (!focused) return
    let timer: ReturnType<typeof setTimeout>
    const refresh = () => {
      clearTimeout(timer)
      const now = Date.now()
      const today = localDateTime(now, zone).date
      setDay(today)
      const range = localDayRange(today, zone)
      if (range) timer = setTimeout(refresh, instantMillis(range.endsAt) - now + 100)
    }
    refresh()
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active') refresh()
      else clearTimeout(timer)
    })
    return () => { subscription.remove(); clearTimeout(timer) }
  }, [focused, zone])
  return day
}

function Planner({ initialDay }: { initialDay?: string }) {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const { width, fontScale } = useWindowDimensions()
  const compact = width / Math.max(1, fontScale) < 350
  const focused = useIsFocused()
  const today = useToday(markets[account.profile.market].timeZone)
  const [selection, setDay] = useState(initialDay)
  const day = selection ?? today
  const [mode, change] = useState<Period>(initialDay ? 'DAY' : 'WEEK')
  const [picker, show] = useState<'ACTIVE' | 'FLEXIBLE' | 'DATE'>()
  const grid = useMemo(() => periodGrid(day, mode, language), [day, mode, language])
  const marks = useRead<ScheduleDays>('schedule.days', { date: grid.start }, focused, 0)
  const days = marks.isError ? undefined : marks.data?.days
  const next = nextMarkedDay(days, day)
  const relative = day === today ? t('Danas') : day === shiftLocalDate(today,1) ? t('Sutra') : undefined
  const heading = selectedDay(day, today, language, relative)
  const select = (chosen: string) => setDay(chosen === today ? undefined : chosen)
  const edit = (item: Scheduled) => {
    show(undefined)
    const chosen = picker === 'ACTIVE' && !item.entry ? '&date=' + day : ''
    router.push('/raspored?agreementId=' + item.id + chosen)
  }
  const goToday = day !== today && <LinkButton label={t('Danas')} onPress={() => setDay(undefined)} testID="schedule-today" />
  return <Screen title={t('Moj raspored')} onBack={back} testID="schedule" arrived={!!days}
    end={<View style={s.tools}>
      {!compact && goToday}
      <IconButton icon={PlusIcon} label={t('Dodajte lični unos')} ink={color.green}
        onPress={() => show('ACTIVE')} testID="schedule-add" />
    </View>} style={s.body}>
    <View>
      <Periods mode={mode} onChange={change} />
      <Calendar day={day} mode={mode} grid={mode === 'DAY' ? { ...grid,title:heading } : grid}
        today={today} onStep={select} onSelect={select} marks={days}
        onPickDate={mode === 'MONTH' ? undefined : () => show('DATE')} />
      <View style={s.guide}>
        {(mode === 'DAY' ? !!days?.[day] : grid.dates.some(key => days?.[key])) && <Legend />}
        {compact && goToday}
      </View>
    </View>
    {marks.isError ? <Retry error={marks.error} reload={() => void marks.refetch()} />
      : !!marks.data?.flexible && <Touch quiet style={[s.flexible, compact && {gap:6}]} testID="schedule-flexible"
        onPress={() => show('FLEXIBLE')} accessibilityLabel={t('Bez tačnog termina') + ', ' + marks.data.flexible}>
        <Art name="clock" size={28} />
        <T style={s.grow}>{t('Bez tačnog termina')}</T>
        <View style={s.count}><T tone="action" ink={color.green}>{marks.data.flexible}</T></View>
        <CaretRightIcon color={color.secondary} size={17} />
      </Touch>}
    {mode !== 'DAY' && <T accessibilityRole="header" accessibilityLiveRegion="polite" tone="section">{heading}</T>}
    <Agenda key={today + day} scope="DAY" day={day} onEdit={edit} nextDay={next} onJump={select} covered={!!picker} />
    <Row art="document" label={t('Završeni dogovori')} onPress={() => router.push('/(tabs)/dogovori?view=previous')} />
    {picker === 'DATE' ? <DatePicker day={day} today={today} onClose={() => show(undefined)}
      onChange={value => { show(undefined); select(value) }} /> : <Sheet visible={!!picker} title={picker === 'ACTIVE' ? t('Izaberite dogovor') : t('Bez tačnog termina')}
      onClose={() => show(undefined)} testID="schedule-agreements">
      <Legend />
      {picker && <Agenda scope={picker} day={day} onEdit={edit} onLeave={() => show(undefined)} />}
    </Sheet>}
  </Screen>
}

export function ScheduleScreen() {
  const { agreementId, date } = useLocalSearchParams<{ agreementId?: string; date?: string }>()
  const { t } = useLocale()
  const day = validDate(date) ? date : undefined
  if (agreementId === undefined) return <Planner key={day} initialDay={day} />
  const id = accountId(agreementId)
  if (!id) return <Screen onBack={back} title={t('Moj raspored')}><Empty title={t('Ovaj sadržaj više nije dostupan.')} /></Screen>
  return <EditEntry key={id} id={id} day={day} />
}

const s = StyleSheet.create({
  body: { paddingTop: 0 },
  guide: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 5 },
  tools: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  grow: { flex:1 },
  flexible: { flexDirection:'row', gap:10, alignItems:'center', paddingVertical:10, paddingHorizontal:13,
    backgroundColor:color.wash, borderRadius:17 },
  count: { backgroundColor:color.tint, borderRadius:17, minWidth:30, minHeight:30,
    paddingHorizontal:8, alignItems:'center', justifyContent:'center' },
})
