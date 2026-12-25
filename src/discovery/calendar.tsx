import { useMemo, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { CaretLeftIcon, CaretRightIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import { localDateTime, markets, type Language } from '@/region'
import { Chip, IconButton, LinkButton, T, Touch } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { CalendarHeading, DayNumber, monthLayout } from '@/ui/day-number'
import { dateLabel, firstDay, monthGrid, span, type DateSpan } from './dates.ts'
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
  const [open, setOpen] = useState(!!filters.dates)
  const { dates } = filters
  return <View style={s.section}>
    <View style={s.chips}>
      {([undefined, 'TODAY', 'TOMORROW', 'WEEKEND'] as const).map(day => <Chip key={day ?? 'any'}
        label={when({ ...filters, day, dates: undefined }, language, t)} selected={filters.day === day && !dates}
        onPress={() => {
          setOpen(false)
          update({ ...filters, day, dates: undefined })
        }} />)}
    </View>
    <LinkButton testID="filter-calendar" label={open ? t('Zatvorite kalendar') : t('Izaberite datume')}
      onPress={() => setOpen(!open)} />
    {open && <Reveal>
      <DateRangePicker value={dates} today={today} minDate={today} showSelection={false}
        onChange={next => update({ ...filters, day: undefined, dates: next })} />
    </Reveal>}
  </View>
}

type DateRangeProps = {
  value?: DateSpan
  onChange: (value: DateSpan) => void
  today: string
  minDate?: string
  maxDate?: string
  showSelection?: boolean
}

// Civil dates only. One tap is already a usable day. A second tap extends it in either direction.
export function DateRangePicker({ value: dates, onChange, today, minDate, maxDate, showSelection = true }: DateRangeProps) {
  const { t, language } = useLocale()
  const [cursor, setMonth] = useState(() => firstDay(dates?.fromDate ?? today))
  const [pending, start] = useState<string>()
  const first = minDate && firstDay(minDate)
  const last = maxDate && firstDay(maxDate)
  const month = first && cursor < first ? first : last && cursor > last ? last : cursor
  const grid = useMemo(() => monthGrid(month, language), [month, language])
  const previous = grid.previous && (!first || grid.previous >= first) ? grid.previous : undefined
  const next = grid.next && (!last || grid.next <= last) ? grid.next : undefined
  const allowed = (date: string) => (!minDate || date >= minDate) && (!maxDate || date <= maxDate)
  // A cleared value must not extend the previous selection on the next tap.
  const anchor = pending && allowed(pending) && dates?.fromDate === pending && dates.toDate === pending ? pending : undefined
  return <View>
    {showSelection && <View testID="date-range-selection" style={s.selection} accessible accessibilityLiveRegion="polite">
      {!dates ? <T tone="detail" style={s.label} muted>{t('Bilo kada')}</T> :
        dates.fromDate === dates.toDate ? <T tone="detail" style={s.label}>{dateLabel(dates, language)}</T> :
          <>
            <T tone="detail" style={s.label}>{t('Od')} {dateLabel(span(dates.fromDate), language)}</T>
            <T tone="detail" style={s.label}>{t('Do')} {dateLabel(span(dates.toDate), language)}</T>
          </>}
    </View>}
    <View style={s.title}>
      <IconButton label={t('Prethodni mesec')} icon={CaretLeftIcon} plain
        disabled={!previous} onPress={() => { if (previous) setMonth(previous) }} />
      <CalendarHeading title={grid.title} style={s.heading} />
      <IconButton label={t('Sledeći mesec')} icon={CaretRightIcon} plain disabled={!next}
        onPress={() => { if (next) setMonth(next) }} />
    </View>
    <View style={s.cells}>
      {grid.week.map((day, i) => <View key={i} style={[s.cell, s.dayName]}>
        <T muted tone="small" style={s.text} maxFontSizeMultiplier={1.25}>{day}</T>
      </View>)}
      {grid.cells.map((date, i) => {
        if (!date) return <View key={i} style={s.cell} />
        const edge = date === dates?.fromDate || date === dates?.toDate
        const disabled = !allowed(date)
        const inside = !!dates && date >= dates.fromDate && date <= dates.toDate
        return <Touch key={date} quiet style={[s.cell, s.date]}
          accessibilityLabel={(date===today ? t('Danas') + ', ' : '') + dateLabel(span(date), language)} accessibilityState={{ selected: inside }}
          disabled={disabled} onPress={() => {
            if (disabled) return
            onChange(span(anchor ?? date, date))
            start(anchor ? undefined : date)
          }} testID={'calendar-' + date}>
          {inside && dates.fromDate !== dates.toDate && <View pointerEvents="none"
            style={[StyleSheet.absoluteFill,s.inside,date === dates.fromDate && s.begin,date === dates.toDate && s.end]} />}
          <DayNumber date={date} today={today} selected={edge} inRange={inside} />
        </Touch>
      })}
    </View>
    {anchor && <T tone="small" muted style={s.hint}>{t('Za period izaberite još jedan datum.')}</T>}
  </View>
}

const s = StyleSheet.create({
  section: { gap: 4, paddingBottom: 8 },
  selection: { flexDirection: 'row', flexWrap: 'wrap', columnGap: 14, rowGap: 3, paddingVertical: 4 },
  label: { maxWidth: '100%' },
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: 7 },
  ...monthLayout,
  heading: { textAlign: 'center', flex: 1 },
  inside: { top: 6, bottom: 6, backgroundColor: color.tint },
  begin: { left:'50%' },
  end: { right:'50%' },
  text: { textAlign: 'center' },
  hint: { paddingVertical: 9 },
})
