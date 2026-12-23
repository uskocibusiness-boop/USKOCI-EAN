import { useEffect, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import Animated, { cancelAnimation, Easing, useAnimatedStyle, useReducedMotion, useSharedValue,
  withRepeat, withTiming, type SharedValue } from 'react-native-reanimated'
import { useT } from '@/i18n'
import { AssistantFace } from '@/ui/assistant'
import { T } from '@/ui/controls'
import { color } from '@/ui/theme'

function Dot({ phase, start }: {phase: SharedValue<number>; start:number}) {
  const animated=useAnimatedStyle(()=>{
    const position=(phase.get()-start+1)%1
    const lift=position < .48 ? Math.sin(position*Math.PI/.48) : 0
    return {opacity:.42+.58*lift,transform:[{translateY:-3.5*lift}]}
  })
  return <Animated.View style={[s.dot,animated]}/>
}

export function AnswerFace({ work, fresh, typing }: {work:boolean; fresh:boolean; typing:boolean}) {
  const reduced=useReducedMotion()
  const [smile,show]=useState(fresh && !reduced)
  useEffect(()=>{
    if(!smile) return
    const timer=setTimeout(()=>show(false),900)
    return ()=>clearTimeout(timer)
  },[smile])
  return <AssistantFace work={work} pose={typing?'attention':smile && fresh?'smile':'normal'} />
}

export function PendingAnswer({work,fresh,preview,onGrow}:{
  work:boolean;fresh:boolean;preview?:string;onGrow?:(animated:boolean)=>void
}) {
  const t=useT()
  const phase=useSharedValue(0)
  const reduced=useReducedMotion()
  const [pose,show]=useState<'smile'|'wink'|'normal'>('smile')
  useEffect(()=>{
    if (!fresh || reduced) return
    const wink=setTimeout(()=>show('wink'),460)
    const open=setTimeout(()=>show('normal'),720)
    return ()=>{clearTimeout(wink);clearTimeout(open)}
  },[fresh,reduced])
  useEffect(()=>{
    if(reduced || preview) {phase.set(0);return}
    phase.set(withRepeat(withTiming(1,{duration:1050,easing:Easing.linear}),-1,false))
    return ()=>cancelAnimation(phase)
  },[reduced,phase,preview])
  // The stream already sends checked, cumulative text. A reveal timer
  // would hide received words until the receipt replaces this row.
  if (preview) return <View testID="interview-preview" style={s.question} onLayout={()=>onGrow?.(false)}>
    <AssistantFace work={work} pose={fresh && !reduced?pose:'normal'}/>
    <T style={{flex:1,lineHeight:24}} accessibilityLiveRegion="none">{preview}</T>
  </View>
  return <View style={s.row} accessible accessibilityLabel={t('Čekanje odgovora…')}
    accessibilityLiveRegion="polite" accessibilityState={{busy:true}}>
    <AssistantFace work={work} pose={fresh && !reduced?pose:'normal'}/>
    <View style={s.dots}>{[0,.14,.28].map(start=><Dot key={start} phase={phase} start={start}/>)}</View>
  </View>
}
const s=StyleSheet.create({
  // Match the saved reply's 46 dp menu, 10 dp gap and -11 dp margin.
  question:{flexDirection:'row',alignItems:'flex-start',gap:10,paddingRight:45,marginTop:-4},
  row:{flexDirection:'row',alignItems:'center',gap:12,minHeight:40},
  dots:{flexDirection:'row',gap:5,alignItems:'center',paddingVertical:12},
  dot:{width:7,height:7,borderRadius:4,backgroundColor:color.green},
})
