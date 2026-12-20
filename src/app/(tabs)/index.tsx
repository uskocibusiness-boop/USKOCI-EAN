import { useEffect } from 'react'
import { ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Screen } from '@/ui/page'
import { MainHeader } from '@/ui/main-header'
import { T, Touch } from '@/ui/controls'
import { lift } from '@/ui/theme'

export default function Home() {
  const t = useT()
  const { width, fontScale } = useWindowDimensions()
  const { intent, consume } = useAccount()
  useEffect(() => {
    if (!intent) return
    const frame = requestAnimationFrame(() => {
      consume()
      router.push(intent === 'NEED' ? '/nova' : '/zadaci')
    })
    return () => cancelAnimationFrame(frame)
  }, [intent, consume])
  const narrow = width < 355
  const stack = fontScale > 1.45
  return <Screen tab wash scroll={false} header={<MainHeader />}>
    <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingBottom: 24, gap: 22 }}>
      <View style={[s.launch, stack && { flexDirection: 'column' }]}>
        {(['publish', 'money'] as const).map(name => {
          const post = name === 'publish'
          const label = post ? t('Objavi zadatak') : t('Uskoči i zaradi')
          return <Touch key={name} accessibilityLabel={label} testID={post ? 'home-post' : 'home-earn'}
            style={[s.door, stack ? { flexDirection: 'row' } : { flex: 1, minHeight: narrow ? 137 : 154 }]}
            onPress={() => router.push(post ? '/nova' : '/zadaci')}>
            <Art name={name} size={narrow ? 47 : 53} />
            <T tone="section" style={{ textAlign: 'center', fontSize: narrow ? 18 : 21, lineHeight: narrow ? 23 : 27,
              flexShrink: 1 }}>{stack ? label : label.replace(' ', '\n')}</T>
          </Touch>
        })}
      </View>
    </ScrollView>
  </Screen>
}
const s = StyleSheet.create({
  launch: { flexDirection: 'row', gap: 13, paddingHorizontal: 19, paddingTop: 11, maxWidth: 700, alignSelf: 'center', width: '100%' },
  door: { ...lift, paddingVertical: 15, paddingHorizontal: 9, borderColor: '#E1E6E3', gap: 8, alignItems: 'center', justifyContent: 'center' },
})
