import { memo, useEffect, useRef, useState } from 'react'
import { AppState, StyleSheet, View } from 'react-native'
import { Image } from 'expo-image'
import { useIsFocused } from 'expo-router'
import LottieView from 'lottie-react-native'
import Animated, { cancelAnimation, Easing, FadeIn, useAnimatedProps, useAnimatedStyle, useReducedMotion, useSharedValue,
  withRepeat, withSequence, withTiming, type SharedValue } from 'react-native-reanimated'

const motion = require('../../assets/brand/assistant/assistant.lottie')
const posters = [
  require('../../assets/brand/assistant/task.png'),
  require('../../assets/brand/assistant/work.png'),
]
const portraits = [{
  normal: require('../../assets/brand/assistant/operator.png'),
  attention: require('../../assets/brand/assistant/attention.png'),
  wink: require('../../assets/brand/assistant/wink.png'),
  smile: require('../../assets/brand/assistant/smile.png'),
}, {
  normal: require('../../assets/brand/assistant/craft.png'),
  attention: require('../../assets/brand/assistant/craft-attention.png'),
  wink: require('../../assets/brand/assistant/craft-wink.png'),
  smile: require('../../assets/brand/assistant/craft-smile.png'),
}]
const Player = Animated.createAnimatedComponent(LottieView)
const arrive = FadeIn.duration(145).easing(Easing.out(Easing.cubic))

type HeroProps = { work?: boolean; height: number; paused?: boolean; level?: SharedValue<number> }

export const Assistant = memo(function Assistant({ work, height, paused, level }: HeroProps) {
  return level ? <ListeningFace work={work} height={height} level={level}/> :
    <Greeting work={work} height={height} paused={paused}/>
})

// Use the microphone's existing meter on the UI thread. The original Lottie
// voice segment looks straight ahead, so show the listening portrait instead.
function ListeningFace({work,height,level}:HeroProps & {level:SharedValue<number>}) {
  const reduced=useReducedMotion()
  const nod=useAnimatedStyle(()=>({transform:[{translateY:reduced?0:-2.5*level.get()}]}))
  return <Animated.View pointerEvents="none" style={[{height,justifyContent:'center'},nod]}>
    <AssistantFace work={work} pose="attention" size={height}/>
  </Animated.View>
}

// Both roles share the original embedded artwork. One 324-frame track per role, 30 fps.
function Greeting({ work, height, paused }: HeroProps) {
  const role = work ? 1 : 0
  const reduced = useReducedMotion()
  const focused = useIsFocused()
  const [active, foreground] = useState(AppState.currentState === 'active')
  const [state, load] = useState<'still'|'playing'|'failed'>('still')
  const frame = useSharedValue(0)
  const greeted = useRef(false)
  const play = state === 'playing' && !reduced && !paused && active && focused
  const props = useAnimatedProps(() => ({progress:(324 * role + frame.get()) / 648}))
  useEffect(() => {
    const sub = AppState.addEventListener('change', next => foreground(next === 'active'))
    return () => sub.remove()
  }, [])
  useEffect(() => {
    if (!play) return
    const idle = withRepeat(withTiming(159, {duration:3500,easing:Easing.linear}), -1, false)
    if (greeted.current) {
      frame.set(54)
      frame.set(idle)
    } else {
      greeted.current = true
      frame.set(withSequence(withTiming(54,{duration:1800,easing:Easing.linear}), idle))
    }
    return () => cancelAnimation(frame)
  }, [frame,play])
  return <View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants"
    style={{ height, width:height*936/984, alignSelf:'center' }} testID={work?'assistant-work':'assistant-task'}>
    {!reduced && state !== 'failed' && <Player style={StyleSheet.absoluteFill} testID="assistant-motion"
      source={motion} animatedProps={props} autoPlay={false} loop={false} resizeMode="contain"
      onAnimationLoaded={() => load('playing')} onAnimationFailure={() => load('failed')} />}
    {(state !== 'playing' || reduced) && <Image testID="assistant-poster" style={StyleSheet.absoluteFill}
      contentFit="contain" source={posters[role]} cachePolicy="memory"/>}
  </View>
}

type FaceProps = { work?:boolean; pose?:keyof typeof portraits[number]; size?:number }
export const AssistantFace = memo(function AssistantFace({ work, pose='normal', size=42 }: FaceProps) {
  const reduced = useReducedMotion()
  const current = reduced && (pose === 'wink' || pose === 'smile') ? 'normal' : pose
  return <Animated.View entering={!reduced && size>60 ? arrive : undefined} pointerEvents="none"
    testID={'assistant-'+current} accessibilityElementsHidden importantForAccessibility="no-hide-descendants"
    style={{width:size,height:size*.84}}>
    <Image source={portraits[work?1:0][current]} style={StyleSheet.absoluteFill} cachePolicy="memory" contentFit="contain" />
  </Animated.View>
})
