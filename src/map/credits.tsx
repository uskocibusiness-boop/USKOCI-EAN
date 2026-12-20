import { useState } from 'react'
import { Linking, Pressable, StyleSheet, Text, View } from 'react-native'
import { InfoIcon } from 'phosphor-react-native'
import { useT } from '@/i18n'
import { Sheet } from '@/ui/page'
import { color, font, type } from '@/ui/theme'

const sources = [
  ['© OpenStreetMap · ODbL', 'https://www.openstreetmap.org/copyright'],
  ['© OpenMapTiles · CC BY', 'https://openmaptiles.org/docs/'],
  ['OpenFreeMap', 'https://openfreemap.org/'],
] as const

export function Credits({ left, bottom, width }: { left: number; bottom: number; width: number }) {
  const t = useT()
  const [open, setOpen] = useState(false)
  const [failed, setFailed] = useState<string | null>(null)
  const close = () => { setOpen(false); setFailed(null) }
  return <>
    <Pressable accessibilityRole="button" accessibilityLabel={t('Izvori mape')}
      accessibilityHint="OpenStreetMap, OpenMapTiles, OpenFreeMap"
      style={[styles.target, { left: left + 8, bottom: bottom + 2, maxWidth: Math.max(44, width - 76) }]}
      onPress={() => setOpen(true)} testID="map-credits">
      <View style={styles.row}>
        <Text style={styles.label} maxFontSizeMultiplier={1.25}>© OpenStreetMap · © OpenMapTiles</Text>
        <InfoIcon color={color.secondary} size={14} />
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
      {failed && <Text selectable style={type.detail}>{failed}</Text>}
    </Sheet>
  </>
}

const styles = StyleSheet.create({
  target: { position: 'absolute', minHeight: 44, justifyContent: 'flex-end', paddingBottom: 5 },
  row: {
    flexDirection: 'row', alignItems: 'center', paddingHorizontal: 6, paddingVertical: 3, gap: 4,
    borderRadius: 7, backgroundColor: 'rgba(255,255,255,0.91)',
  },
  label: { fontFamily: font.medium, fontSize: 11, lineHeight: 15, color: color.secondary, flexShrink: 1 },
  link: { minHeight: 48, justifyContent: 'center' },
})
