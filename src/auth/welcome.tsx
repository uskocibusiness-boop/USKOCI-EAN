import { useRef, useState } from 'react'
import { ActivityIndicator, StyleSheet, View, useWindowDimensions } from 'react-native'
import { Image } from 'expo-image'
import { build } from '@/data/client'
import { ArrowLeftIcon, TranslateIcon } from '@/ui/icons'
import { languageNames } from '@/region'
import { useLocale } from '@/i18n'
import { entryLayout } from '@/entry/layout'
import { Art, Logo } from '@/ui/art'
import { Button, IconButton, T, Touch } from '@/ui/controls'
import { providerOptions, type Provider } from './providers'
import { color } from '@/ui/theme'

const options = providerOptions(build.target, build.signIn)
const enabled = options.some(provider => build.signIn?.[provider] === true)
const symbols = {
  apple: require('../../assets/auth/apple.png'),
  google: require('../../assets/auth/google.png'),
}

export function AccessHeader({ back, languagePicker, signIn, disabled }: {
  back?: () => void; languagePicker?: () => void; signIn?: () => void; disabled: boolean
}) {
  const { t, language } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { logo, space, horizontal, margin } = entryLayout(width,height,fontScale)
  return <View style={[s.header,{paddingHorizontal:margin,paddingBottom:space}]}>
    <View style={s.tools}>
      {back && <IconButton plain disabled={disabled} label={t('Nazad')} icon={ArrowLeftIcon} onPress={back}/>}
      {signIn && <Touch disabled={disabled} onPress={signIn} style={s.language} testID="signup-login">
        <T tone="action" ink={color.green}>{t('Prijavi se')}</T>
      </Touch>}
      {languagePicker && <Touch disabled={disabled} onPress={languagePicker} style={s.language}
        testID="welcome-language" accessibilityLabel={t('Jezik aplikacije') + ', ' + languageNames[language]}>
        <TranslateIcon size={19} color={color.secondary} />
        {!horizontal && <T tone="small" muted>{languageNames[language]}</T>}
      </Touch>}
    </View>
    <View style={horizontal ? s.shortLogo : {marginTop:space}} pointerEvents="none">
      <Logo width={logo} target/>
    </View>
  </View>
}

export function Welcome({ signIn, signUp, disabled }: {
  signIn: () => void; signUp: () => void; disabled: boolean
}) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { compact, stacked, artwork } = entryLayout(width,height,fontScale)
  return <>
    <View style={[s.intro,{gap:compact ? 16 : 25}]}>
      <T tone="title" accessibilityRole="header" style={[s.center,compact && s.smallTitle]}>
        {t('Vaš partner za')}{'\n'}{t('svaki zadatak')}
      </T>
      <View style={[s.choices,stacked && s.stack]}>
        {(['publish','money'] as const).map(name =>
          <View key={name} style={[s.choice,!stacked && s.equal]}>
            <Art name={name} size={stacked ? 68 : artwork}/>
            <T tone="body" style={[s.center,compact && s.smallLabel]}>
              {name === 'publish' ? t('Objavi zadatak') : t('Uskoči i zaradi')}
            </T>
          </View>)}
      </View>
    </View>
    <View style={s.actions}>
      <Button label={t('Prijavi se')} disabled={disabled} onPress={signIn} style={s.pill} testID="welcome-login"/>
      <Touch accessibilityLabel={t('Napravi nalog')} disabled={disabled}
        onPress={signUp} style={s.secondary} testID="welcome-new">
        <T tone="action" ink={color.green} style={s.center}>{t('Napravi nalog')}</T>
      </Touch>
    </View>
  </>
}

export function ProviderButtons({ disabled, onBusy }: { disabled:boolean; onBusy:(busy:boolean)=>boolean }) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { stacked } = entryLayout(width,height,fontScale)
  const [opening, setOpening] = useState<Provider>()
  const [failed, setFailed] = useState(false)
  const busy = useRef(false)
  async function signInWith(provider:Provider) {
    if (disabled || busy.current || build.signIn?.[provider] !== true || !onBusy(true)) return
    busy.current = true
    setOpening(provider)
    setFailed(false)
    try {
      const { providerLogin } = await import('./provider-login')
      await providerLogin(provider)
    } catch {
      setFailed(true)
    } finally {
      setOpening(undefined)
      busy.current = false
      onBusy(false)
    }
  }
  if (!options.length) return null
  return <View style={s.providers}>
    <T tone="small" muted style={s.center}>
      {enabled ? t('Ili nastavite preko') : t('U probnoj verziji prijavite se e-poštom.')}
    </T>
    <View style={[s.social,stacked && s.stack]}>{options.map(provider => {
      const apple = provider === 'apple'
      const name = apple ? 'Apple' : 'Google'
      const supported = build.signIn?.[provider] === true
      return <Touch key={provider} testID={'welcome-'+provider} disabled={disabled || !!opening || !supported}
        accessibilityLabel={t('Prijavite se putem naloga {provider}',{provider:name})}
        accessibilityHint={supported ? undefined : t('U probnoj verziji prijavite se e-poštom.')}
        accessibilityState={{busy:opening===provider}}
        onPress={()=>void signInWith(provider)} style={[s.network,!stacked && s.equal,apple && s.apple]}>
        {opening===provider ? <ActivityIndicator color={apple ? color.paper : color.green}/> :
          <View style={s.mark}>
            <Image source={symbols[provider]} style={apple ? s.appleMark : s.googleMark} contentFit="contain" accessible={false}/>
          </View>}
        <T tone="action" ink={apple ? color.paper : color.ink}>{name}</T>
      </Touch>
    })}</View>
    {failed && <T ink={color.danger} tone="detail" accessibilityLiveRegion="polite" style={s.center}>
      {t('Prijava nije uspela. Pokušajte ponovo ili se prijavite e-poštom.')}
    </T>}
  </View>
}

const s = StyleSheet.create({
  header: { alignSelf:'center',width:'100%',maxWidth:510,alignItems:'center' },
  tools: { width:'100%',minHeight:48,flexDirection:'row',alignItems:'center' },
  shortLogo: { position:'absolute',top:4 },
  language: { flexDirection:'row',minHeight:46,minWidth:46,alignItems:'center',justifyContent:'center',
    gap:7,marginLeft:'auto',paddingHorizontal:4 },
  center: { textAlign:'center' },
  intro: { flexGrow:1,justifyContent:'center',alignItems:'center',paddingBottom:12 },
  smallTitle: { fontSize:23,lineHeight:29 },
  smallLabel: { fontSize:14,lineHeight:20 },
  choices: { flexDirection:'row',justifyContent:'center',alignSelf:'stretch',gap:12 },
  choice: { gap:8,alignItems:'center',alignSelf:'stretch' },
  actions: { gap:10 },
  pill: { borderRadius:28 },
  secondary: { minHeight:53,borderRadius:28,borderWidth:1.3,borderColor:color.green,alignItems:'center',
    justifyContent:'center',paddingVertical:12,paddingHorizontal:16 },
  providers: { gap:11,paddingTop:5 },
  social: { flexDirection:'row',gap:12,justifyContent:'center' },
  network: { flexDirection:'row',gap:9,minHeight:50,paddingVertical:9,paddingHorizontal:10,
    borderRadius:26,alignItems:'center',justifyContent:'center',backgroundColor:color.paper,borderWidth:1,borderColor:color.strongLine },
  apple: { backgroundColor:'#000',borderColor:'#000' },
  mark: { width:25,height:25,overflow:'hidden',alignItems:'center',justifyContent:'center' },
  appleMark: { width:48,height:48,flexShrink:0 },
  googleMark: { width:42,height:42,flexShrink:0 },
  stack: { flexDirection:'column' },
  equal: { flex:1 },
})
