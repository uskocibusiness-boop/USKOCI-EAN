import { StyleSheet, View } from 'react-native'
import { T } from './controls'
import { color } from './theme'

type DayProps = {
  date: string
  today: string
  selected: boolean
  muted?: boolean
  inRange?: boolean
}

// The visible disc stays round even on a wide screen. Its parent owns the entire touch target.
export function DayNumber({ date, today, selected, muted, inRange }: DayProps) {
  const current = date === today
  return <View style={[s.disc, current && s.today, selected && s.selected]}>
    <T tone={current || selected ? 'action' : 'detail'} maxFontSizeMultiplier={1.35}
      ink={selected ? color.paper : current || inRange ? color.green : muted ? color.secondary : color.ink}>
      {Number(date.slice(-2))}
    </T>
  </View>
}

export const monthLayout = StyleSheet.create({
  title: { flexDirection: 'row', alignItems: 'center', gap: 4, marginVertical: 5 },
  cells: { flexDirection: 'row', flexWrap: 'wrap', marginHorizontal: -6, rowGap: 3 },
  cell: { width: '14.28571%', alignItems: 'center', justifyContent: 'center' },
  dayName: { minHeight: 27 },
  date: { minHeight: 48, paddingVertical: 1 },
})

const s = StyleSheet.create({
  disc: { width: 36, maxWidth: '96%', aspectRatio: 1, borderRadius: 18, alignItems: 'center',
    justifyContent: 'center', borderWidth: 1.5, borderColor: 'transparent' },
  today: { borderColor: color.green, backgroundColor: color.tint },
  selected: { backgroundColor: color.green },
})
