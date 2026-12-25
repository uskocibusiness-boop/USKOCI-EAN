import { useEffect, useState, type ComponentProps } from 'react'
import { AccessibilityInfo, Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { Tabs, useIsFocused } from 'expo-router'
import { ThreadCounts, useActivity } from '@/alerts/use-activity'
import { countMark } from '@/alerts/activity'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { NavIcon } from '@/ui/nav-icon'
import { navLayout } from '@/ui/nav-layout'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { useLocale } from '@/i18n'
import Animated, { Easing, FadeIn, useAnimatedReaction, useAnimatedStyle, useReducedMotion } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { MapTabsProvider, useMapTabs } from '@/ui/map-tabs'

type BarProps = Parameters<NonNullable<ComponentProps<typeof Tabs>['tabBar']>>[0]

const mark = FadeIn.duration(142).easing(Easing.out(Easing.cubic))

// Reanimated reports the launch preference. Observe a later change once
// for the bar, including when returning from the device settings.
function useTabReducedMotion() {
  const initial=useReducedMotion()
  const [reduced,setReduced]=useState(initial)
  useEffect(()=>{
    let pending=true
    const listener=AccessibilityInfo.addEventListener('reduceMotionChanged',value=>{
      pending=false
      setReduced(value)
    })
    void AccessibilityInfo.isReduceMotionEnabled().then(value=>{
      if (pending) setReduced(value)
    },()=>{})
    return ()=>{pending=false;listener.remove()}
  },[])
  return reduced
}

function TabBar({ state, emitter, navigateToTab, messages, decisions }: BarProps & {messages:number;decisions:number}) {
  const { bottom, left, right } = useSafeAreaInsets()
  const { width,fontScale } = useWindowDimensions()
  const {t,language} = useLocale()
  const sizing=navLayout(width-left-right,fontScale,language==='sr-Cyrl')
  const measured=language==='sr-Latn' || language==='sr-Cyrl'
  const { hidden,height,measure } = useMapTabs()
  const focused=state.routes[state.index]
  const onMap = focused?.name === 'zadaci'
  const [offscreen, hide] = useState(false)
  const reduce = useTabReducedMotion()
  useAnimatedReaction(() => onMap && hidden.get()>=.99, (current,previous) => {
    if (current !== previous) scheduleOnRN(hide,current)
  })
  const shift = useAnimatedStyle(() => {
    const part = onMap ? hidden.get() : 0
    return { transform:[{ translateY: (height+1) * (reduce ? Number(part>=.99) : part) }] }
  })
  const inaccessible = onMap && offscreen
  const labels: Record<string, string> = {
    index: t('Početna'), zadaci: t('Zadaci'), dogovori: t('Dogovori'), poruke: t('Poruke'),
  }
  return <Animated.View testID="navigation" pointerEvents={inaccessible ? 'none' : 'auto'}
    accessibilityElementsHidden={inaccessible} importantForAccessibility={inaccessible ? 'no-hide-descendants' : 'auto'}
    style={[{backgroundColor:color.paper,paddingBottom:Math.max(4,bottom),paddingLeft:left,paddingRight:right},onMap && s.overlay,shift]}>
    <View style={[s.tabs,{marginHorizontal:sizing.margin}]} accessibilityRole="tablist"
      onLayout={event => measure(event.nativeEvent.layout.height)}>
      {state.routes.map(route => {
        const selected = focused?.key === route.key
        const label = labels[route.name]
        const messageTab=route.name==='poruke'
        const badge=countMark(messageTab?messages:route.name==='dogovori'?decisions:0)
        const dot=sizing.compact && badge.length>2
        const spoken=badge ? label+', '+(messageTab?t('Nepročitane poruke'):t('Vaš odgovor'))+' '+badge : label
        const ink = selected ? color.green : color.secondary
        const weight = measured ? sizing.cells[route.name] : 0
        return <Touch key={route.key} quiet style={[s.tab,weight?{flexGrow:weight,flexBasis:0}:s.fit]}
          testID={'tab-' + route.name} accessibilityLabel={spoken}
          accessibilityRole="tab" accessibilityState={{ selected }}
          onPress={() => {
            const event = emitter.emit({ type: 'tabPress', target: route.key, canPreventDefault: true })
            if (!selected && !event.defaultPrevented) {
              // Release the search field before Android detaches the tab, even if the IME is hidden.
              Keyboard.dismiss()
              navigateToTab(route.key)
            }
          }}>
          <View>
            <NavIcon name={route.name} selected={selected}/>
            {!!badge && <Animated.View entering={reduce?undefined:mark} pointerEvents="none"
              accessibilityElementsHidden importantForAccessibility="no-hide-descendants"
              style={[s.badge,sizing.compact && s.tight,dot && s.dot]} testID={'activity-'+route.name}>
              {!dot && <T tone="label" ink={color.paper} maxFontSizeMultiplier={1.1} numberOfLines={1} style={s.number}>{badge}</T>}
            </Animated.View>}
          </View>
          <T tone={selected ? 'label' : 'small'} ink={ink} numberOfLines={1} adjustsFontSizeToFit
            minimumFontScale={measured ? .94 : .82} maxFontSizeMultiplier={sizing.maxScale} style={[s.label,{fontSize:sizing.labelSize}]}>{label}</T>
          <View style={s.indicator}>
            {selected && <Animated.View entering={reduce ? undefined : mark} style={s.current}/>}
          </View>
        </Touch>
      })}
    </View>
  </Animated.View>
}

export default function MainTabs() {
  const active=useIsFocused()
  const {byThread,messages,decisions}=useActivity(active)
  return <ThreadCounts.Provider value={byThread}>
    <MapTabsProvider><Tabs tabBar={props => <TabBar {...props} messages={messages} decisions={decisions}/>} backBehavior="history"
    screenOptions={{ headerShown: false, sceneStyle: { backgroundColor: color.paper } }}>
    <Tabs.Screen name="index" />
    <Tabs.Screen name="zadaci" />
    <Tabs.Screen name="dogovori" />
    <Tabs.Screen name="poruke" />
    </Tabs></MapTabsProvider>
  </ThreadCounts.Provider>
}
const s = StyleSheet.create({
  overlay:{position:'absolute',bottom:0,left:0,right:0,zIndex:50},
  tabs: { borderWidth: 1, borderColor: color.line, borderRadius: 21, backgroundColor: color.paper,
    flexDirection: 'row', paddingHorizontal: 1 },
  tab: { alignItems: 'center', minHeight: 69, paddingTop: 8, paddingBottom: 5, gap: 4 },
  badge:{position:'absolute',left:15,top:-6,minWidth:19,paddingHorizontal:4,
    backgroundColor:color.green,borderColor:color.paper,borderWidth:1.5,borderRadius:13,alignItems:'center'},
  tight:{left:13},
  dot:{left:18,top:-2,minWidth:12,height:12,paddingHorizontal:0},
  number:{fontSize:10,lineHeight:15,fontVariant:['tabular-nums']},
  fit:{flexGrow:1,flexShrink:1,flexBasis:'auto'},
  label:{textAlign:'center',maxWidth:'100%'},
  indicator:{width:20,height:3,marginTop:'auto',borderRadius:3},
  current:{flex:1,borderRadius:3,backgroundColor:color.green},
})
