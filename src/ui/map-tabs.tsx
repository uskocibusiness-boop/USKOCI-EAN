import { createContext, useContext, useMemo, useState, type ReactNode } from 'react'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { useSharedValue, type SharedValue } from 'react-native-reanimated'

type TabSpace = { hidden:SharedValue<number>; height:number; measure:(height:number)=>void }
const MapTabs = createContext<TabSpace | null>(null)

export function MapTabsProvider({ children }:{ children:ReactNode }) {
  const { bottom } = useSafeAreaInsets()
  const hidden = useSharedValue(0)
  const [bar,measure] = useState(71)
  const height = bar+Math.max(4,bottom)
  const value = useMemo(() => ({ hidden,height,measure }),[height,hidden])
  return <MapTabs.Provider value={value}>{children}</MapTabs.Provider>
}

export function useMapTabs() {
  const value = useContext(MapTabs)
  if (!value) throw new Error('MapTabsProvider')
  return value
}
