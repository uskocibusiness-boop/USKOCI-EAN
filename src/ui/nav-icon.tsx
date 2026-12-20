import { memo, useEffect } from 'react'
import Svg, { Circle, G, Path, Rect } from 'react-native-svg'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { color } from './theme'

type NavProps = { name:string; selected:boolean }

function Destination({ name,selected }:NavProps) {
  const ink = selected ? color.green : '#53625D'
  const solid = selected ? ink : 'none'
  const inner = selected ? color.paper : ink
  switch (name) {
    case 'index':
      return <G stroke={ink} strokeWidth={1.9} strokeLinejoin="round" strokeLinecap="round">
        <Path d="M3.8 12.5c0-1.28.36-2.02 1.38-2.85l6.87-5.59a3 3 0 0 1 3.9 0l6.87 5.59c1.02.83 1.38 1.57 1.38 2.85v8.07c0 2.45-1.29 3.73-3.77 3.73H7.57c-2.48 0-3.77-1.28-3.77-3.73Z"
          fill={solid}/>
        <Path d="M10.8 24v-6.45a3.2 3.2 0 1 1 6.4 0V24" fill={color.paper} stroke={inner}/>
        {!selected && <Path d="M9.2 24.3h9.6"/>}
      </G>
    case 'zadaci':
      return <G stroke={ink} strokeLinecap="round" strokeLinejoin="round" strokeWidth={1.85}>
        <Path d="M9 4.7H8a3.6 3.6 0 0 0-3.6 3.6v13A3.65 3.65 0 0 0 8.05 25h11.9a3.65 3.65 0 0 0 3.65-3.7v-13A3.6 3.6 0 0 0 20 4.7h-1" fill={solid}/>
        <Rect x={9} y={2.7} width={10} height={4.5} rx={2.15} fill={color.paper} />
        <Path d="m8 12.9 1.6 1.55 3-3.15M16 13.1h3.75M8 19.1l1.6 1.55 3-3.15M16 19.3h3.75" stroke={inner} fill="none" strokeWidth={1.8}/>
      </G>
    case 'dogovori':
      return <G stroke={ink} strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round" fill="none">
        <Path d="m6.7 7 3.6-1.25a3.2 3.2 0 0 1 2.58.19L14 6.5M5 16.3l6.22 5.96c1.2 1.1 2.54 1.13 3.54-.04l.84-1m-2.34-2.1 2.15 1.96c1.46 1.28 3.54.5 3.83-1.42m-3.19-3.06 2.49 2.37c1.68 1.6 4.06-.32 2.86-2.18l-.26-.33-6.55-6.16-2.26 1.81c-2.37 1.78-5.16-.54-3.1-2.42l4.57-4.05c.92-.78 2.15-1.05 3.32-.67l4.48 1.51M21.25 16.4l2.02-1.77"/>
        <Path d="M3.35 5.88c.18-.78.77-1.11 1.51-.95l2.29.58c.86.21 1.08.84.9 1.58l-2.18 8.38c-.22.87-.82 1.11-1.57.94l-2.14-.58c-.77-.23-.98-.8-.83-1.53Z
          M24.65 5.88c-.18-.78-.77-1.11-1.51-.95l-2.29.58c-.86.21-1.08.84-.9 1.58l2.18 8.38c.22.87.82 1.11 1.57.94l2.14-.58c.77-.23.98-.8.83-1.53Z" fill={selected?ink:color.paper}/>
      </G>
    case 'poruke':
      return <G>
        <Path d="M14 3.6c6.9 0 11.25 3.72 11.25 9.42 0 5.77-4.59 9.55-11.25 9.55-1.31 0-2.64-.12-3.9-.42l-5.08 2.37c-.86.39-1.53-.17-1.29-1.09l1.16-4.55a8.68 8.68 0 0 1-2.14-5.86C2.75 7.32 7.1 3.6 14 3.6Z"
          stroke={ink} strokeWidth={1.9} strokeLinejoin="round" fill={solid}/>
        {[9,14,19].map(cx => <Circle key={cx} cx={cx} cy={13.2} r={1.4} fill={inner}/>)}
      </G>
    default: return null
  }
}

export const NavIcon = memo(function NavIcon({name,selected}:NavProps) {
  const reduce=useReducedMotion()
  const value=useSharedValue(selected?1:0)
  useEffect(() => {
    const next=selected?1:0
    value.set(reduce ? next : withTiming(next,{duration:165,easing:Easing.out(Easing.cubic)}))
  },[value,selected,reduce])
  const style=useAnimatedStyle(() => ({
    transform:[{scale:.96+.04*value.get()},{translateY:reduce?0:-value.get()}],
  }))
  return <Animated.View style={style} accessible={false} importantForAccessibility="no-hide-descendants">
    <Svg width={27} height={27} viewBox="0 0 28 28" accessible={false}>
      <Destination name={name} selected={selected}/>
    </Svg>
  </Animated.View>
})
