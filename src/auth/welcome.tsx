import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { TranslateIcon } from 'phosphor-react-native'
import { languageNames } from '@/region'
import { useLocale } from '@/i18n'
import { Art, Logo } from '@/ui/art'
import { Button, T, Touch } from '@/ui/controls'
import { Screen } from '@/ui/page'
import { color, lift } from '@/ui/theme'

export function Welcome({ signIn, signUp, languagePicker }: {
  signIn: () => void; signUp: () => void; languagePicker: () => void
}) {
  const { t, language } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const tight = height < 715 || width < 355
  const side = Math.round(Math.min((width - 80) / 2, tight ? 99 : 142))
  const stack = fontScale > 1.45 || width < 310
  return <Screen wash testID="welcome" style={s.center}>
    <View style={[s.content, { paddingVertical: tight ? 6 : 20 }]}>
      <Touch onPress={languagePicker} style={s.language} testID="welcome-language" accessibilityLabel={t('Jezik aplikacije')}>
        <TranslateIcon size={19} color={color.secondary} /><T tone="small" muted>{languageNames[language]}</T>
      </Touch>
      <View style={[lift, s.panel, { paddingVertical: tight ? 22 : 32 }]}>
        <Logo width={Math.min(width * .51, 226)} target />
        <T tone="title" style={[s.title, tight && { fontSize: 23, lineHeight: 30 }]}>
          {t('Vaš partner za')}{'\n'}{t('svaki zadatak')}
        </T>
        <View style={[s.choices, { marginTop: tight ? 22 : 38, flexDirection: stack ? 'column' : 'row' }]}>
          {(['publish','money'] as const).map(name => (
            <View key={name} style={[s.choice, !stack && { flex: 1 }]} pointerEvents="none">
              <Art name={name} size={stack ? 72 : side} />
              <T tone="body" style={{ textAlign: 'center', fontSize: tight ? 14 : 16 }}>
                {name === 'publish' ? t('Objavi zadatak') : t('Uskoči i zaradi')}
              </T>
            </View>
          ))}
        </View>
      </View>
      <Button label={t('Prijavite se')} onPress={signIn} style={{ marginTop: 7 }} testID="welcome-login" />
      <Button label={t('Napravite nalog')} onPress={signUp} variant="secondary" testID="welcome-new" />
    </View>
  </Screen>
}
const s = StyleSheet.create({
  center: { justifyContent: 'center', paddingTop: 0, paddingBottom: 0 },
  content: { gap: 13, width: '100%', maxWidth: 445, alignSelf: 'center' },
  panel: { alignItems: 'center', paddingHorizontal: 12, borderRadius: 24 },
  title: { textAlign: 'center', marginTop: 24, fontSize: 27, lineHeight: 35 },
  choices: { alignItems: 'flex-start', justifyContent: 'center', alignSelf: 'stretch', gap: 3 },
  choice: { gap: 9, alignItems: 'center', alignSelf: 'stretch', paddingVertical: 5 },
  language: { flexDirection: 'row', minHeight: 45, alignItems: 'center', justifyContent: 'center', gap: 7, alignSelf: 'flex-end', paddingHorizontal: 4 },
})
