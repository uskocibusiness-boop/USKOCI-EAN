import { useEffect } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { T, Touch } from './controls'
import { color } from './theme'

export function SwitchTabs({ first,second,active,change,prefix,compact }: {
  first:string; second:string; active:boolean; change:(first:boolean)=>void; prefix:string; compact?:boolean
}) {
  const reduced = useReducedMotion()
  const { width: screen } = useWindowDimensions()
  const offset = useSharedValue(active ? 0 : 1)
  const width = useSharedValue(0)
  useEffect(() => {
    const destination = active ? 0 : 1
    offset.set(reduced ? destination : withTiming(destination, {
      duration: 208, easing: Easing.bezier(.2,.87,.23,1),
    }))
  },[active,reduced,offset])
  const indicator = useAnimatedStyle(() => ({
    opacity: width.get() > 0 ? 1 : 0,
    transform: [{translateX:offset.get()*width.get()}],
  }))
  return <View style={s.line} accessibilityRole="tablist" onLayout={e => width.set(e.nativeEvent.layout.width/2)}>
    {[first,second].map((label,i) => {
      const selected = active === (i===0)
      return <Touch key={i} quiet testID={prefix+(i===0?'-current':'-previous')} accessibilityRole="tab"
        accessibilityState={{selected}} onPress={() => { if (!selected) change(i===0) }} style={s.tab}>
        <T tone="action" maxFontSizeMultiplier={compact ? Math.max(1,(screen - 84) / 213) : Math.max(1.3,screen / 230)}
          ink={selected?color.green:color.secondary} style={s.text}>{label}</T>
      </Touch>
    })}
    <Animated.View pointerEvents="none" style={[s.marker,indicator]} />
  </View>
}
const s=StyleSheet.create({
  line:{flexDirection:'row',borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  tab:{flex:1,minHeight:49,alignItems:'center',justifyContent:'center',paddingHorizontal:2,paddingVertical:10},
  text:{textAlign:'center',flexShrink:1},
  marker:{position:'absolute',bottom:0,left:'7%',width:'36%',height:3,borderRadius:2,backgroundColor:color.green},
})
