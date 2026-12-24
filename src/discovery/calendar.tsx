import { useMemo, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { CaretLeftIcon, CaretRightIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import { localDateTime, markets, type Language } from '@/region'
import { Chip, IconButton, LinkButton, T, Touch } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { DayNumber, monthLayout } from '@/ui/day-number'
import { dateLabel, firstDay, monthGrid, span } from './dates.ts'
import type { Filters } from './filters.ts'

export function when(filters: Filters, language: Language, t: Translator) {
  if (filters.dates) return dateLabel(filters.dates, language)
  if (filters.day === 'TOMORROW') return t('Sutra')
  return filters.day === 'WEEKEND' ? t('Ovaj vikend') : filters.day === 'TODAY' ? t('Danas') : t('Bilo kada')
}

export function Dates({ filters, update }: { filters: Filters; update: (next: Filters) => void }) {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const zone = markets[filters.market ?? account.profile.market].timeZone
  const [today] = useState(() => localDateTime(Date.now(), zone).date)
  const initialMonth = firstDay(filters.dates && filters.dates.fromDate > today ? filters.dates.fromDate : today)
  const [month, setMonth] = useState(initialMonth)
  const [open, setOpen] = useState(!!filters.dates)
  const [anchor, start] = useState<string>()
  const grid = useMemo(() => monthGrid(month, language), [month, language])
  const { dates } = filters
  return <View style={s.section}>
    <View style={s.chips}>
      {([undefined, 'TODAY', 'TOMORROW', 'WEEKEND'] as const).map(day => <Chip key={day ?? 'any'}
        label={when({ ...filters, day, dates: undefined }, language, t)} selected={filters.day === day && !dates}
        onPress={() => {
          start(undefined)
          setOpen(false)
          update({ ...filters, day, dates: undefined })
        }} />)}
    </View>
    <LinkButton testID="filter-calendar" label={open ? t('Zatvorite kalendar') : t('Izaberite datume')}
      onPress={() => {
        start(undefined)
        if (!open) setMonth(initialMonth)
        setOpen(!open)
      }} />
    {open && <Reveal>
      <View style={s.title}>
        <IconButton label={t('Prethodni mesec')} icon={CaretLeftIcon} plain
          disabled={!grid.previous || grid.previous < firstDay(today)} onPress={() => { if (grid.previous) setMonth(grid.previous) }} />
        <T tone="card" accessibilityLiveRegion="polite" style={s.heading}>{grid.title}</T>
        <IconButton label={t('Sledeći mesec')} icon={CaretRightIcon} plain disabled={!grid.next}
          onPress={() => { if (grid.next) setMonth(grid.next) }} />
      </View>
      <View style={s.cells}>
        {grid.week.map((day, i) => <View key={i} style={[s.cell, s.dayName]}>
          <T muted tone="small" style={s.text} maxFontSizeMultiplier={1.25}>{day}</T>
        </View>)}
        {grid.cells.map((date, i) => {
          if (!date) return <View key={i} style={s.cell} />
          const edge = date === dates?.fromDate || date === dates?.toDate
          const inside = !!dates && date >= dates.fromDate && date <= dates.toDate
          return <Touch key={date} quiet style={[s.cell, s.date]}
            accessibilityLabel={(date===today ? t('Danas') + ', ' : '') + dateLabel(span(date), language)} accessibilityState={{ selected: inside }}
            disabled={date < today} onPress={() => {
              update({ ...filters, day: undefined, dates: span(anchor ?? date, date) })
              start(anchor ? undefined : date)
            }} testID={'calendar-' + date}>
            {inside && dates.fromDate !== dates.toDate && <View pointerEvents="none"
              style={[StyleSheet.absoluteFill,s.inside,date === dates.fromDate && s.begin,date === dates.toDate && s.end]} />}
            <DayNumber date={date} today={today} selected={edge} inRange={inside} />
          </Touch>
        })}
      </View>
      {anchor && <T tone="small" muted style={s.hint}>{t('Za period izaberite još jedan datum.')}</T>}
    </Reveal>}
  </View>
}

const s = StyleSheet.create({
  section: { gap: 4, paddingBottom: 8 },
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 7 },
  ...monthLayout,
  heading: { textAlign: 'center', flex: 1 },
  inside: { top: 6, bottom: 6, backgroundColor: color.tint },
  begin: { left:'50%' },
  end: { right:'50%' },
  text: { textAlign: 'center' },
  hint: { paddingVertical: 9 },
})
