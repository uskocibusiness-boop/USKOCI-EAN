import { useMemo, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { CaretLeftIcon, CaretRightIcon } from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useLocale, type Translator } from '@/i18n'
import { localDateTime, markets, type Language } from '@/region'
import { Chip, IconButton, LinkButton, T, Touch } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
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
      <View style={s.month}>
        <IconButton label={t('Prethodni mesec')} icon={CaretLeftIcon} plain
          disabled={!grid.previous || grid.previous < firstDay(today)} onPress={() => { if (grid.previous) setMonth(grid.previous) }} />
        <T tone="action" accessibilityLiveRegion="polite" style={s.title}>{grid.title}</T>
        <IconButton label={t('Sledeći mesec')} icon={CaretRightIcon} plain disabled={!grid.next}
          onPress={() => { if (grid.next) setMonth(grid.next) }} />
      </View>
      <View style={s.days}>
        {grid.week.map((day, i) => <View key={i} style={s.cell}>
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
            <View style={[s.day, date === today && s.today, edge && s.edge]}>
              <T tone={date === today || edge ? 'action' : 'detail'} ink={edge ? color.paper : inside || date === today ?
                color.green : color.ink} style={s.text} maxFontSizeMultiplier={1.4}>{Number(date.slice(-2))}</T>
            </View>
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
  month: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 9 },
  title: { textAlign: 'center', flexShrink: 1 },
  days: { flexDirection: 'row', flexWrap: 'wrap', marginHorizontal: -6, rowGap: 4 },
  cell: { width: '14.28571%', alignItems: 'center', justifyContent: 'center', minHeight: 29 },
  date: { minHeight: 44 },
  day: { minHeight: 40, minWidth: '100%', justifyContent: 'center', borderWidth:1, borderColor:'transparent', borderRadius:999 },
  today: { borderColor:color.green },
  inside: { top:2, bottom:2, backgroundColor: color.tint },
  begin: { left:'50%' },
  end: { right:'50%' },
  edge: { backgroundColor: color.green },
  text: { textAlign: 'center' },
  hint: { paddingVertical: 9 },
})
