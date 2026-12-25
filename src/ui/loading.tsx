import { useEffect, type ReactNode } from 'react'
import { StyleSheet, View, type DimensionValue, type LayoutChangeEvent, type StyleProp, type ViewStyle } from 'react-native'
import Animated, {
  cancelAnimation, Easing, FadeInDown, useAnimatedStyle, useReducedMotion, useSharedValue, withRepeat, withTiming,
} from 'react-native-reanimated'
import { useT } from '@/i18n'
import { card, color } from './theme'

const settle = FadeInDown.withInitialValues({opacity:0,transform:[{translateY:6}]}).duration(190).easing(Easing.bezier(.19,.8,.27,1))

/** Mount on the first response, never on each row recycled by a list. */
export function Reveal({ children, style, onLayout }: {
  children: ReactNode; style?: StyleProp<ViewStyle>; onLayout?: (event:LayoutChangeEvent)=>void
}) {
  const reduce = useReducedMotion()
  return <Animated.View entering={reduce ? undefined : settle} style={style} onLayout={onLayout}>{children}</Animated.View>
}

function Line({ width, height = 14 }: { width: DimensionValue; height?: number }) {
  return <View style={[s.line,{ width,height }]} />
}

function Shapes({ kind }: {kind:'tasks'|'messages'|'detail'|'chat'}) {
  if (kind === 'messages') return <View style={s.row}>
    <Line width={46} height={46} />
    <View style={s.col}><Line width="67%" height={16} /><Line width="94%" /><Line width="39%" height={11} /></View>
  </View>
  if (kind === 'chat') return <View style={{ paddingVertical:10,gap:18 }}>
    <View style={[s.bubble, {alignSelf:'flex-end'}]}><Line width="90%" /><Line width="68%" /></View>
    <View style={{gap:10}}><Line width={32} height={32} /><Line width="83%" /><Line width="66%" /></View>
  </View>
  return <View style={kind === 'tasks' ? [card,s.task] : s.detail}>
    <View style={{ gap:9 }}>
      <Line width="94%" height={kind === 'tasks' ? 17 : 23} />
      <Line width="57%" height={kind === 'tasks' ? 17 : 23} />
    </View>
    {(['63%','76%','54%'] as const).map((width,i) => <View key={width} style={s.inline}>
      <Line width={23} height={23} /><Line width={width} height={i === 0 ? 17 : 14} />
    </View>)}
    <View style={[s.inline,{borderTopWidth:StyleSheet.hairlineWidth,borderColor:color.line,paddingTop:14}]}>
      <Line width={41} height={41} />
      <View style={s.col}><Line width="72%" /><Line width="51%" height={12} /></View>
    </View>
    {kind === 'detail' && <View style={{gap:12}}>
      <Line width="70%"/><Line width="95%"/><Line width="84%"/><Line width="90%"/>
      <Line width="100%" height={154} />
    </View>}
  </View>
}

/** One UI-thread opacity, independent of page size or network activity. */
export function ListLoading({ count = 2, variant = 'tasks' }: {
  count?: number; variant?: 'tasks' | 'messages' | 'detail' | 'chat'
}) {
  const t = useT()
  const reduce = useReducedMotion()
  const opacity = useSharedValue(1)
  useEffect(() => {
    if (reduce) { opacity.set(1); return }
    opacity.set(withRepeat(withTiming(.54, { duration:920, easing:Easing.inOut(Easing.sin) }), -1, true))
    return () => cancelAnimation(opacity)
  }, [reduce,opacity])
  const pulse = useAnimatedStyle(() => ({ opacity:opacity.get() }))
  return <Animated.View accessible accessibilityLabel={t('Učitavanje')} accessibilityState={{busy:true}}
    accessibilityRole="progressbar" pointerEvents="none" style={[{gap:13, width:'100%'},pulse]}>
    {Array.from({length:count},(_,i) => <Shapes key={i} kind={variant} />)}
  </Animated.View>
}

const s = StyleSheet.create({
  task:{ padding:18, gap:14 },
  inline:{ flexDirection:'row', alignItems:'center', gap:12 },
  row:{ paddingVertical:13, flexDirection:'row', alignItems:'center', gap:14 },
  col:{ flex:1, gap:9 },
  line:{ backgroundColor:'#E7ECE9', borderRadius:21 },
  detail:{ paddingVertical:15,gap:22 },
  bubble:{ backgroundColor:color.wash,width:'76%',borderRadius:21,padding:19,gap:10 },
})
