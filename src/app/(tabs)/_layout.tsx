import { useState, type ComponentProps } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { Tabs } from 'expo-router'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { ChatCenteredDotsIcon, HandshakeIcon, HouseIcon, ListChecksIcon, type Icon } from 'phosphor-react-native'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { useT } from '@/i18n'
import Animated, { useAnimatedReaction, useAnimatedStyle, useReducedMotion } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { MapTabsProvider, useMapTabs } from '@/ui/map-tabs'

const icons: Record<string, Icon> = {
  index: HouseIcon, zadaci: ListChecksIcon, dogovori: HandshakeIcon, poruke: ChatCenteredDotsIcon,
}
type BarProps = Parameters<NonNullable<ComponentProps<typeof Tabs>['tabBar']>>[0]

function TabBar({ state, emitter, navigateToTab }: BarProps) {
  const { bottom } = useSafeAreaInsets()
  const { width } = useWindowDimensions()
  const t = useT()
  const { hidden,height,measure } = useMapTabs()
  const onMap = state.routes[state.index]?.name === 'zadaci'
  const [offscreen, hide] = useState(false)
  const reduce = useReducedMotion()
  useAnimatedReaction(() => onMap && hidden.get()>=.99, (current,previous) => {
    if (current !== previous) scheduleOnRN(hide,current)
  },[onMap,hidden])
  const shift = useAnimatedStyle(() => {
    const part = onMap ? hidden.get() : 0
    return { transform:[{ translateY: (height+1) * (reduce ? Number(part>=.99) : part) }] }
  },[height,onMap,reduce,hidden])
  const inaccessible = onMap && offscreen
  const labels: Record<string, string> = {
    index: t('Početna'), zadaci: t('Zadaci'), dogovori: t('Dogovori'), poruke: t('Poruke'),
  }
  return <Animated.View testID="navigation" pointerEvents={inaccessible ? 'none' : 'auto'}
    accessibilityElementsHidden={inaccessible} importantForAccessibility={inaccessible ? 'no-hide-descendants' : 'auto'}
    style={[{backgroundColor:color.paper,paddingBottom:Math.max(4,bottom)},onMap && s.overlay,shift]}>
    <View style={s.tabs} accessibilityRole="tablist" onLayout={event => measure(event.nativeEvent.layout.height)}>
      {state.routes.map((route, i) => {
        const selected = state.index === i
        const Mark = icons[route.name]
        const label = labels[route.name]
        const ink = selected ? color.green : color.secondary
        return <Touch key={route.key} style={s.tab} testID={'tab-' + route.name} accessibilityLabel={label}
          accessibilityRole="tab" accessibilityState={{ selected }}
          onPress={() => {
            const event = emitter.emit({ type: 'tabPress', target: route.key, canPreventDefault: true })
            if (!selected && !event.defaultPrevented) navigateToTab(route.key)
          }}>
          <Mark size={24} color={ink} weight={selected ? 'bold' : 'regular'} />
          <T tone={selected ? 'label' : 'small'} ink={ink} maxFontSizeMultiplier={1.35}
            style={{ fontSize: width < 360 ? 11 : 13, textAlign: 'center' }}>{label}</T>
          <View style={[s.indicator, selected && { backgroundColor: ink }]} />
        </Touch>
      })}
    </View>
  </Animated.View>
}

export default function MainTabs() {
  return <MapTabsProvider><Tabs tabBar={props => <TabBar {...props} />} backBehavior="history"
    screenOptions={{ headerShown: false, sceneStyle: { backgroundColor: color.paper } }}>
    <Tabs.Screen name="index" />
    <Tabs.Screen name="zadaci" />
    <Tabs.Screen name="dogovori" />
    <Tabs.Screen name="poruke" />
  </Tabs></MapTabsProvider>
}
const s = StyleSheet.create({
  overlay:{position:'absolute',bottom:0,left:0,right:0,zIndex:50},
  tabs: { marginHorizontal: 11, borderWidth: 1, borderColor: '#E5E9E6', borderRadius: 21, backgroundColor: color.paper,
    flexDirection: 'row', paddingHorizontal: 1 },
  tab: { flex: 1, alignItems: 'center', minHeight: 69, paddingTop: 10, paddingBottom: 5, gap: 5 },
  indicator: { width: 19, height: 3, marginTop: 'auto', borderRadius: 3 },
})
