import { useRef, useState } from 'react'
import { ActivityIndicator, StyleSheet, View, useWindowDimensions } from 'react-native'
import { Image } from 'expo-image'
import { build } from '@/data/client'
import { TranslateIcon } from 'phosphor-react-native'
import { languageNames } from '@/region'
import { useLocale } from '@/i18n'
import { Art, Logo } from '@/ui/art'
import { Button, T, Touch } from '@/ui/controls'
import { Screen } from '@/ui/page'
import { providerOptions, type Provider } from './providers'
import { color, lift } from '@/ui/theme'

const options = providerOptions(build.target, build.signIn)
const symbols = {
  apple: require('../../assets/auth/apple.png'),
  google: require('../../assets/auth/google.png'),
}

export function Welcome({ signIn, signUp, languagePicker }: {
  signIn: () => void; signUp: () => void; languagePicker: () => void
}) {
  const { t, language } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const [opening, setOpening] = useState<Provider>()
  const [message, tell] = useState('')
  const busy = useRef(false)
  async function signInWith(provider:Provider) {
    if (busy.current) return
    if (!build.signIn?.[provider]) {
      tell(t('U probnoj verziji prijavite se e-poštom.'))
      return
    }
    busy.current = true
    setOpening(provider)
    tell('')
    try {
      const { providerLogin } = await import('./provider-login')
      await providerLogin(provider)
    } catch {
      tell(t('Prijava nije uspela. Pokušajte ponovo ili se prijavite e-poštom.'))
    } finally {
      setOpening(undefined)
      busy.current = false
    }
  }
  const tight = height < 770 || width < 355 || fontScale > 1.2
  const side = Math.round(Math.min((width - 80) / 2, tight ? 98 : 130))
  const stack = fontScale > 1.45 || width < 310
  return <Screen wash testID="welcome" style={s.center}>
    <View style={[s.content, { paddingVertical: tight ? 6 : 12 }]}>
      <Touch disabled={!!opening} onPress={languagePicker} style={s.language} testID="welcome-language" accessibilityLabel={t('Jezik aplikacije')}>
        <TranslateIcon size={19} color={color.secondary} /><T tone="small" muted>{languageNames[language]}</T>
      </Touch>
      <View style={[lift, s.panel, { paddingVertical: tight ? 19 : 26 }]}>
        <Logo width={Math.min(width * .51, 226)} target />
        <T tone="title" style={[s.title, tight && { fontSize: 23, lineHeight: 30 }]}>
          {t('Vaš partner za')}{'\n'}{t('svaki zadatak')}
        </T>
        <View style={[s.choices, { marginTop: tight ? 18 : 30, flexDirection: stack ? 'column' : 'row' }]}>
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
      <Button label={t('Prijavite se')} disabled={!!opening} onPress={signIn} style={{ marginTop: 7 }} testID="welcome-login" />
      <Button label={t('Napravite nalog')} disabled={!!opening} onPress={signUp} variant="secondary" testID="welcome-new" />
      {!!options.length && <>
        <View style={s.line}><View style={s.rule}/><T tone="small" muted>{t('Ili nastavite preko')}</T><View style={s.rule}/></View>
        <View style={s.social}>{options.map(provider =>
          <Touch key={provider} testID={'welcome-'+provider} disabled={!!opening}
            accessibilityLabel={t('Prijavite se putem naloga {provider}',{provider:provider==='apple'?'Apple':'Google'})}
            accessibilityHint={build.signIn?.[provider]?undefined:t('U probnoj verziji prijavite se e-poštom.')}
            onPress={()=>void signInWith(provider)} style={[s.network,provider==='apple'&&s.apple]}>
            {opening===provider ? <ActivityIndicator color={provider==='apple'?color.paper:color.green}/> :
              <Image source={symbols[provider]} style={s.brand} contentFit="contain" accessible={false}/>}
          </Touch>)}
        </View>
        {!!message && <T muted tone="small" accessibilityLiveRegion="polite" style={s.message}>{message}</T>}
      </>}
    </View>
  </Screen>
}
const s = StyleSheet.create({
  center: { justifyContent: 'center', paddingTop: 0, paddingBottom: 0 },
  content: { gap: 13, width: '100%', maxWidth: 445, alignSelf: 'center' },
  panel: { alignItems: 'center', paddingHorizontal: 12, borderRadius: 24 },
  rule:{height:StyleSheet.hairlineWidth, flex:1, backgroundColor:color.strongLine},
  line:{flexDirection:'row', alignItems:'center', gap:15, paddingHorizontal:12, marginTop:4},
  social:{flexDirection:'row',justifyContent:'center',gap:24,paddingBottom:4},
  brand:{width:48,height:48},
  network:{width:48,height:48,borderRadius:24,alignItems:'center',justifyContent:'center',backgroundColor:color.paper},
  apple:{backgroundColor:'#000000'},
  message:{textAlign:'center',marginBottom:8},
  title: { textAlign: 'center', marginTop: 19, fontSize: 27, lineHeight: 35 },
  choices: { alignItems: 'flex-start', justifyContent: 'center', alignSelf: 'stretch', gap: 3 },
  choice: { gap: 9, alignItems: 'center', alignSelf: 'stretch', paddingVertical: 5 },
  language: { flexDirection: 'row', minHeight: 45, alignItems: 'center', justifyContent: 'center', gap: 7, alignSelf: 'flex-end', paddingHorizontal: 4 },
})
