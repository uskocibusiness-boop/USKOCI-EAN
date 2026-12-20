import { useEffect, useMemo, useState } from 'react'
import { AppState, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused, useLocalSearchParams } from 'expo-router'
import { PlusIcon } from 'phosphor-react-native'
import { accountId } from '@/account/logic'
import { back, Retry } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { useRead } from '@/data/requests'
import { useLocale } from '@/i18n'
import { instantMillis, localDateTime, localDayRange, markets } from '@/region'
import { IconButton, LinkButton, Row, T } from '@/ui/controls'
import { Empty, Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { Agenda } from './agenda.tsx'
import { Calendar, Legend, Periods } from './calendar.tsx'
import { longDay, periodGrid, validDate, type Period } from './dates.ts'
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

function Planner() {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const { width, fontScale } = useWindowDimensions()
  const compact = width / Math.max(1, fontScale) < 350
  const focused = useIsFocused()
  const today = useToday(markets[account.profile.market].timeZone)
  const [selection, setDay] = useState<string>()
  const day = selection ?? today
  const [mode, change] = useState<Period>('WEEK')
  const [picker, show] = useState<'ACTIVE' | 'FLEXIBLE'>()
  const grid = useMemo(() => periodGrid(day, mode, language), [day, mode, language])
  const marks = useRead<ScheduleDays>('schedule.days', { date: grid.start }, focused, 0)
  const edit = (item: Scheduled) => {
    show(undefined)
    const chosen = picker === 'ACTIVE' && !item.entry ? '&date=' + day : ''
    router.push('/raspored?agreementId=' + item.id + chosen)
  }
  const goToday = <LinkButton label={t('Danas')} onPress={() => setDay(undefined)} testID="schedule-today" />
  return <Screen title={t('Moj raspored')} onBack={back} testID="schedule"
    end={<View style={s.tools}>
      {!compact && goToday}
      <IconButton icon={PlusIcon} label={t('Dodajte lični unos')} ink={color.green}
        onPress={() => show('ACTIVE')} testID="schedule-add" />
    </View>} style={s.body}>
    <View>
      <Periods mode={mode} onChange={change} />
      <Calendar day={day} mode={mode} grid={grid} today={today} onStep={setDay} onSelect={setDay}
        marks={marks.isError ? undefined : marks.data?.days} />
      <View style={s.guide}>
        <Legend />
        {compact && goToday}
      </View>
    </View>
    {marks.isError ? <Retry error={marks.error} reload={() => void marks.refetch()} />
      : !!marks.data?.flexible && <View style={s.flexible}>
        <Row art="clock" label={t('Bez tačnog termina') + ' · ' + marks.data.flexible}
          testID="schedule-flexible" onPress={() => show('FLEXIBLE')} />
      </View>}
    {mode !== 'DAY' && <T accessibilityRole="header" tone="section">{longDay(day, language)}</T>}
    <Agenda scope="DAY" day={day} onEdit={edit} />
    <Row art="document" label={t('Završeni dogovori')} onPress={() => router.push('/(tabs)/dogovori?view=previous')} />
    {picker && <Sheet visible title={picker === 'ACTIVE' ? t('Izaberite dogovor') : t('Bez tačnog termina')}
      onClose={() => show(undefined)} testID="schedule-agreements">
      <Legend />
      <Agenda scope={picker} day={day} onEdit={edit} onLeave={() => show(undefined)} />
    </Sheet>}
  </Screen>
}

export function ScheduleScreen() {
  const { agreementId, date } = useLocalSearchParams<{ agreementId?: string; date?: string }>()
  const { t } = useLocale()
  if (agreementId === undefined) return <Planner />
  const id = accountId(agreementId)
  if (!id) return <Screen onBack={back} title={t('Moj raspored')}><Empty title={t('Ovaj sadržaj više nije dostupan.')} /></Screen>
  return <EditEntry key={id} id={id} day={validDate(date) ? date : undefined} />
}

const s = StyleSheet.create({
  body: { paddingTop: 0 },
  guide: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 5 },
  tools: { flexDirection: 'row', alignItems: 'center', gap: 4 },
  flexible: { backgroundColor: color.wash, borderRadius: 17, paddingHorizontal: 13 },
})
