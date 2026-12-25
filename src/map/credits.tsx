import { useEffect, useState } from 'react'
import { useIsFocused } from 'expo-router'
import Animated, { FadeOut, useReducedMotion } from 'react-native-reanimated'
import type { VisibleFrame } from './geometry.ts'
import { Linking, Pressable, StyleSheet, Text, View } from 'react-native'
import { InfoIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { placeAttribution } from '@/places'
import { neighborhoodAttribution as rgz } from '@/places/anchor'
import { Sheet } from '@/ui/page'
import { color, font, type } from '@/ui/theme'

const sources = [
  ['© OpenStreetMap · ODbL', 'https://www.openstreetmap.org/copyright'],
  ['© OpenMapTiles · CC BY', 'https://openmaptiles.org/'],
  ['OpenFreeMap', 'https://openfreemap.org/'],
  [placeAttribution.source + ' · ' + placeAttribution.license,placeAttribution.url],
  [rgz.source + ' · ' + rgz.dataset + ' · ' + rgz.asOf, rgz.url],
  [rgz.license,rgz.licenseUrl],
] as const

export function Credits({ visible,browse,floor,browsed }: {
  visible:VisibleFrame|null; browse:boolean; floor?:number; browsed?:boolean
}) {
  const focused = useIsFocused()
  const reduce = useReducedMotion()
  const [elapsed, condense] = useState(false)
  const compact = browse && (elapsed || browsed)
  const covered = browse && floor != null && !!visible && visible.bottom > floor + 1
  const shown = !!visible && focused && !covered
  // The provider notice belongs to the map, never to the moving task sheet.
  // Keep the source links accessible even after the full credit has faded.
  useEffect(() => {
    if (!browse || !shown || compact) return
    const timer = setTimeout(() => condense(true),5200)
    return () => clearTimeout(timer)
  },[browse,shown,compact])
  const t = useT()
  const [open, setOpen] = useState(false)
  const [failed, setFailed] = useState<string | null>(null)
  const close = () => { setOpen(false); setFailed(null) }
  if (!visible) return null
  const {left,bottom,width} = visible
  return <>
    <Pressable accessibilityRole="button" accessibilityLabel={t('Izvori mape')}
      accessibilityHint="OpenStreetMap, OpenMapTiles, OpenFreeMap"
      pointerEvents={covered ? 'none' : 'auto'} accessible={!covered}
      accessibilityElementsHidden={covered} importantForAccessibility={covered?'no-hide-descendants':'auto'}
      style={[styles.target,covered && styles.hidden,{left:left+9,maxWidth:Math.max(46,width-76)},
        browse ? {bottom:(floor ?? bottom)+11,justifyContent:'center',paddingBottom:0} : {bottom:bottom+2}]}
      onPress={() => setOpen(true)} testID="map-credits">
      <View style={[styles.row,browse && styles.corner]}>
        {browse && <InfoIcon color={color.ink} size={20} />}
        {!compact && <Animated.Text exiting={reduce ? undefined : FadeOut.duration(135)}
          style={styles.label} maxFontSizeMultiplier={1.25}>© OpenStreetMap · © OpenMapTiles</Animated.Text>}
        {!browse && <InfoIcon color={color.secondary} size={14} />}
      </View>
    </Pressable>
    <Sheet visible={open} title={t('Izvori mape')} onClose={close}>
      {sources.map(([name, url]) =>
        <Pressable key={name} accessibilityRole="link" style={styles.link} onPress={() => {
          setFailed(null)
          void Linking.openURL(url).catch(() => setFailed(url))
        }}>
          <Text style={[type.action, { color: color.green }]}>{name}</Text>
        </Pressable>)}
      <Text style={type.detail}>{rgz.changes + '. Izbor naziva i šifara naselja i opština. Početni prikazi mape prema podacima od 22.12.2026. izvedeni su iz geometrije ulica i zaokruženi.'}</Text>
      {failed && <Text selectable style={type.detail}>{failed}</Text>}
    </Sheet>
  </>
}

const styles = StyleSheet.create({
  target: { position: 'absolute', minHeight: 46, minWidth:46, alignItems:'flex-start', justifyContent: 'flex-end', paddingBottom: 5 },
  row: {
    flexDirection: 'row', alignItems: 'center', paddingHorizontal: 6, paddingVertical: 3, gap: 4,
    borderRadius: 7, backgroundColor: 'rgba(255,255,255,0.91)',
  },
  hidden:{ opacity:0 },
  corner:{ borderRadius:18, paddingHorizontal:7, gap:5, paddingVertical:7, marginLeft:6 },
  label: { fontFamily: font.medium, fontSize: 11, lineHeight: 15, color: color.secondary, flexShrink: 1 },
  link: { minHeight: 48, justifyContent: 'center' },
})
