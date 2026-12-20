import type { ComponentProps } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { Tabs } from 'expo-router'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { ChatCenteredDotsIcon, HandshakeIcon, HouseIcon, ListChecksIcon, type Icon } from 'phosphor-react-native'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { useT } from '@/i18n'

const icons: Record<string, Icon> = {
  index: HouseIcon, zadaci: ListChecksIcon, dogovori: HandshakeIcon, poruke: ChatCenteredDotsIcon,
}
type BarProps = Parameters<NonNullable<ComponentProps<typeof Tabs>['tabBar']>>[0]

function TabBar({ state, emitter, navigateToTab }: BarProps) {
  const { bottom } = useSafeAreaInsets()
  const { width } = useWindowDimensions()
  const t = useT()
  const labels: Record<string, string> = {
    index: t('Početna'), zadaci: t('Zadaci'), dogovori: t('Dogovori'), poruke: t('Poruke'),
  }
  return <View style={{ backgroundColor: color.paper, paddingBottom: Math.max(4, bottom) }}>
    <View style={s.tabs} accessibilityRole="tablist">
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
  </View>
}

export default function MainTabs() {
  return <Tabs tabBar={props => <TabBar {...props} />} backBehavior="history"
    screenOptions={{ headerShown: false, sceneStyle: { backgroundColor: color.paper } }}>
    <Tabs.Screen name="index" />
    <Tabs.Screen name="zadaci" />
    <Tabs.Screen name="dogovori" />
    <Tabs.Screen name="poruke" />
  </Tabs>
}
const s = StyleSheet.create({
  tabs: { marginHorizontal: 11, borderWidth: 1, borderColor: '#E5E9E6', borderRadius: 21, backgroundColor: color.paper,
    flexDirection: 'row', paddingHorizontal: 1 },
  tab: { flex: 1, alignItems: 'center', minHeight: 69, paddingTop: 10, paddingBottom: 5, gap: 5 },
  indicator: { width: 19, height: 3, marginTop: 'auto', borderRadius: 3 },
})
