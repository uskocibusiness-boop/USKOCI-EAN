import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { TranslateIcon } from 'phosphor-react-native'
import { languageNames } from '@/region'
import { useLocale } from '@/i18n'
import { Art, Logo } from '@/ui/art'
import { Button, T, Touch } from '@/ui/controls'
import { Screen } from '@/ui/page'
import { color, lift } from '@/ui/theme'
import type { Intent } from '@/data/models'

export function Welcome({ signIn, signUp, languagePicker }: {
  signIn: () => void; signUp: (intent: Intent | null) => void; languagePicker: () => void
}) {
  const { t, language } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const tight = height < 715 || width < 355
  const side = Math.round(Math.min((width - 80) / 2, tight ? 99 : 142))
  const stack = fontScale > 1.45 || width < 310
  return <Screen wash testID="welcome" style={s.center}>
    <View style={[s.content, { paddingVertical: tight ? 6 : 20 }]}>
      <View style={[lift, s.panel, { paddingVertical: tight ? 22 : 32 }]}>
        <Logo width={Math.min(width * .51, 226)} target />
        <T tone="title" style={[s.title, tight && { fontSize: 23, lineHeight: 30 }]}>
          {t('Vaš partner za')}{'\n'}{t('svaki zadatak')}
        </T>
        <View style={[s.choices, { marginTop: tight ? 22 : 38, flexDirection: stack ? 'column' : 'row' }]}>
          {(['NEED','WORKER'] as const).map(intent => {
            const need = intent === 'NEED'
            const label = need ? t('Objavi zadatak') : t('Uskoči i zaradi')
            return <Touch key={intent} testID={need ? 'welcome-post' : 'welcome-earn'}
              style={[s.choice, !stack && { flex: 1 }]} accessibilityLabel={label}
              accessibilityHint={need ? t('Pripremite objavu i izaberite ko će vam pomoći.') :
                t('Pronađite posao u blizini ili na daljinu.')} onPress={() => signUp(intent)}>
              <Art name={need ? 'publish' : 'money'} size={stack ? 72 : side} />
              <T tone="action" style={{ textAlign: 'center', fontSize: tight ? 14 : 16 }}>{label}</T>
            </Touch>
          })}
        </View>
      </View>
      <Button label={t('Prijavite se')} onPress={signIn} style={{ marginTop: 7 }} testID="welcome-login" />
      <Button label={t('Napravite nalog')} onPress={() => signUp(null)} variant="secondary" testID="welcome-new" />
      <Touch onPress={languagePicker} style={s.language} testID="welcome-language">
        <TranslateIcon size={20} color={color.secondary} /><T tone="small" muted>{languageNames[language]}</T>
      </Touch>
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
  language: { flexDirection: 'row', minHeight: 45, alignItems: 'center', justifyContent: 'center', gap: 7, alignSelf: 'center', paddingHorizontal: 10 },
})
