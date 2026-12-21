import { View } from 'react-native'
import { T } from './controls'
import { color } from './theme'

export function initials(name: string) {
  if (!name.trim()) return 'U'
  const parts = name.trim().split(/\s+/u)
  return Array.from(parts[0])[0]?.toUpperCase() +
    (parts.length > 1 ? Array.from(parts.at(-1)!)[0]?.toUpperCase() : '') || 'U'
}

export function Avatar({ name, size = 44, ring }: { name: string; size?: number; ring?: boolean }) {
  return <View accessible={false} style={{ width: size, height: size, flexShrink: 0, borderRadius: size / 2,
    borderColor: color.green, borderWidth: ring ? 1.7 : 0, backgroundColor: color.tint,
    alignItems: 'center', justifyContent: 'center' }}>
    <T tone="label" maxFontSizeMultiplier={1.15} ink={color.green}
      style={{ fontSize: size * .355, lineHeight: Math.ceil(size * .54) }}>{initials(name)}</T>
  </View>
}
