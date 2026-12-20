import { useEffect } from 'react'
import { StyleSheet, View } from 'react-native'
import Animated, { cancelAnimation, Easing, useAnimatedStyle, useReducedMotion, useSharedValue,
  withRepeat, withTiming, type SharedValue } from 'react-native-reanimated'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { color } from '@/ui/theme'

function Dot({ phase, start }: {phase: SharedValue<number>; start:number}) {
  const animated=useAnimatedStyle(()=>{
    const position=(phase.get()-start+1)%1
    const lift=position < .48 ? Math.sin(position*Math.PI/.48) : 0
    return {opacity:.42+.58*lift,transform:[{translateY:-3.5*lift}]}
  })
  return <Animated.View style={[s.dot,animated]}/>
}

export function PendingAnswer() {
  const t=useT()
  const phase=useSharedValue(0)
  const reduced=useReducedMotion()
  useEffect(()=>{
    if(reduced) {phase.set(0);return}
    phase.set(withRepeat(withTiming(1,{duration:1050,easing:Easing.linear}),-1,false))
    return ()=>cancelAnimation(phase)
  },[reduced,phase])
  return <View style={s.row} accessible accessibilityLabel={t('Čekanje odgovora…')}
    accessibilityLiveRegion="polite" accessibilityState={{busy:true}}>
    <Art name="symbol" size={31}/>
    <View style={s.dots}>{[0,.14,.28].map(start=><Dot key={start} phase={phase} start={start}/>)}</View>
  </View>
}
const s=StyleSheet.create({
  row:{flexDirection:'row',alignItems:'center',gap:12,minHeight:40},
  dots:{flexDirection:'row',gap:5,alignItems:'center',paddingVertical:12},
  dot:{width:7,height:7,borderRadius:4,backgroundColor:color.green},
})
