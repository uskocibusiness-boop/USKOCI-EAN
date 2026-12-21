import { useMemo, useState } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { GestureDetector, GestureHandlerRootView, usePanGesture } from 'react-native-gesture-handler'
import Animated, { useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { CaretDownIcon, CaretLeftIcon, CaretRightIcon } from '@/ui/icons'
import { useLocale, useT } from '@/i18n'
import { IconButton, LinkButton, T, Touch } from '@/ui/controls'
import { Reveal } from '@/ui/loading'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { dayText, movePeriod, periodGrid, stepBySwipe, type Period } from './dates.ts'
import type { ScheduleDays } from './models.ts'

export function Periods({ mode, onChange }: { mode: Period; onChange: (mode: Period) => void }) {
  const t = useT()
  const { width, fontScale } = useWindowDimensions()
  const compact = width / fontScale < 230
  return <View style={s.tabs}>
    {([['WEEK', t('Nedelja')], ['MONTH', t('Mesec')], ['DAY', t('Dan')]] as const).map(([value, title]) =>
      <Touch key={value} quiet accessibilityRole="tab" testID={'period-' + value}
        accessibilityState={{ selected: value === mode }} onPress={() => onChange(value)}
        style={[s.tab, compact ? s.byLabel : s.stretch, value === mode && s.active]}>
        <T tone={value === mode ? 'action' : 'detail'} muted={value !== mode}
          maxFontSizeMultiplier={compact ? Math.max(1.5,width/180) : undefined} style={s.center}>{title}</T>
      </Touch>)}
  </View>
}

type Grid = ReturnType<typeof periodGrid>
type Props = {
  day: string
  mode: Period
  today: string
  grid: Grid
  marks?: ScheduleDays['days']
  onPickDate?: () => void
  onStep: (value: string) => void
  onSelect: (value: string) => void
}

export function Calendar({ day, mode, grid, marks, today, onSelect, onStep, onPickDate }: Props) {
  const { language, t } = useLocale()
  const reduced = useReducedMotion()
  const drag = useSharedValue(0)
  const move = (direction: -1 | 1) => onStep(movePeriod(day, mode, direction))
  const swipe = usePanGesture({
    activeOffsetX: [-17, 17], failOffsetY: [-12, 12], maxPointers: 1,
    onUpdate: event => {
      'worklet'
      if (!reduced) drag.set(Math.max(-26, Math.min(26, event.translationX * .27)))
    },
    onDeactivate: event => {
      'worklet'
      drag.set(withTiming(0, { duration: reduced ? 0 : 155 }))
      if (event.canceled) return
      const direction = stepBySwipe(event.translationX, event.translationY, event.velocityX / 1000)
      if (direction) scheduleOnRN(move, direction)
    },
  })
  const animated = useAnimatedStyle(() => ({ transform: [{ translateX: drag.get() }] }))
  return <GestureDetector gesture={swipe} touchAction="pan-y">
    <Animated.View style={animated}>
      <View style={s.title}>
        <IconButton label={t('Prethodni period')} icon={CaretLeftIcon} plain testID="schedule-previous"
          onPress={() => move(-1)} />
        {onPickDate ? <Touch quiet style={[s.stretch,s.pickDate]} onPress={onPickDate} testID="schedule-pick-date"
          accessibilityLabel={grid.title + ', ' + t('Izaberite datum')}>
          <T tone="card" style={[s.center,s.shrink]} accessibilityLiveRegion="polite">{grid.title}</T>
          <CaretDownIcon color={color.green} size={15} />
        </Touch> : <T style={[s.stretch, s.center]} tone="card" accessibilityLiveRegion="polite">{grid.title}</T>}
        <IconButton label={t('Sledeći period')} icon={CaretRightIcon} plain testID="schedule-next"
          onPress={() => move(1)} />
      </View>
      {mode !== 'DAY' && <Reveal key={grid.start + mode} style={s.cells}>
        {grid.week.map((label, i) => <View key={i} style={[s.cell, s.dayName]}>
          <T tone={mode === 'WEEK' && grid.dates[i] === day ? 'label' : 'small'}
            ink={grid.dates[i] === today && mode === 'WEEK' ? color.green : color.secondary}
            maxFontSizeMultiplier={1.25} style={s.center}>{label}</T>
        </View>)}
        {grid.dates.map(date => {
          const mark = marks?.[date]
          const selected = date === day
          const outside = mode === 'MONTH' && date.slice(0, 7) !== day.slice(0, 7)
          const label = [dayText(date, language), date === today && t('Danas'),
            !!mark?.owner && (t('Moji zadaci') + ' ' + mark.owner),
            !!mark?.worker && (t('Uskačem') + ' ' + mark.worker)].filter(Boolean).join(', ')
          return <Touch key={date} quiet testID={'schedule-day-' + date} style={[s.cell, s.date]}
            accessibilityLabel={label} accessibilityState={{ selected }} onPress={() => onSelect(date)}>
            <View style={[s.circle, date === today && s.today, selected && s.selected]}>
              <T tone={date === today || selected ? 'action' : 'detail'} maxFontSizeMultiplier={1.35}
                ink={selected ? color.paper : outside ? color.secondary : color.ink}>{Number(date.slice(-2))}</T>
            </View>
            <View style={s.marks}>
              {!!mark?.owner && <View style={[s.dot, s.own]} />}
              {!!mark?.worker && <View style={s.dot} />}
            </View>
          </Touch>
        })}
      </Reveal>}
    </Animated.View>
  </GestureDetector>
}

export function Legend() {
  const t = useT()
  return <View style={s.legend}>
    <View style={s.key}><View style={[s.dot, s.own]} /><T tone="small" muted>{t('Moji zadaci')}</T></View>
    <View style={s.key}><View style={s.dot} /><T tone="small" muted>{t('Uskačem')}</T></View>
  </View>
}

export function DatePicker({ day, today, onChange, onClose }: {
  day: string; today: string; onChange: (value: string) => void; onClose: () => void
}) {
  const { language, t } = useLocale()
  const [cursor, setCursor] = useState(day)
  const grid = useMemo(() => periodGrid(cursor, 'MONTH', language), [cursor, language])
  return <Sheet visible unmountOnClose title={t('Izaberite datum')} onClose={onClose}>
    <GestureHandlerRootView style={{ flex: 0 }}>
      <Calendar day={cursor} mode="MONTH" today={today} grid={grid} onStep={setCursor} onSelect={onChange} />
    </GestureHandlerRootView>
    <LinkButton label={t('Danas')} onPress={() => onChange(today)} />
  </Sheet>
}

const s = StyleSheet.create({
  tabs: { flexDirection: 'row', borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: color.line },
  tab: { minHeight: 48, paddingVertical: 8, justifyContent: 'center', alignItems: 'center',
    borderBottomWidth: 3, borderBottomColor: 'transparent' },
  active: { borderBottomColor: color.green },
  byLabel: { flexGrow: 1, flexShrink: 1 },
  title: { flexDirection: 'row', alignItems: 'center', gap: 4, marginVertical: 5 },
  pickDate: { flexDirection: 'row', alignItems: 'center', justifyContent:'center', minHeight:46, gap:6 },
  shrink: { flexShrink:1 },
  center: { textAlign: 'center' },
  stretch: { flex: 1 },
  cells: { flexDirection: 'row', flexWrap: 'wrap', marginHorizontal: -6, rowGap: 3 },
  cell: { width: '14.28571%', alignItems: 'center', justifyContent: 'center' },
  dayName: { minHeight: 27 },
  date: { minHeight: 48, paddingVertical: 1 },
  circle: { minHeight: 36, width: '96%', maxWidth: 38, borderRadius: 25, alignItems: 'center',
    justifyContent: 'center', borderWidth: 1.5, borderColor: 'transparent' },
  today: { borderColor: color.green, backgroundColor:color.tint },
  selected: { backgroundColor: color.green },
  marks: { flexDirection: 'row', gap: 4, height: 10, alignItems: 'center' },
  dot: { width: 7, height: 7, borderRadius: 4, backgroundColor: color.green },
  own: { backgroundColor: color.orange, borderRadius: 1.5 },
  legend: { maxWidth: '100%', flexDirection: 'row', flexWrap: 'wrap', columnGap: 22, rowGap: 6, paddingTop: 10 },
  key: { flexDirection: 'row', gap: 7, alignItems: 'center' },
})
