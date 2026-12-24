import { useRef, useState, type ReactNode } from 'react'
import { ActivityIndicator, Platform, StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated from 'react-native-reanimated'
import { useIntroReveal } from '@/entry/intro'
import { Image } from 'expo-image'
import { build } from '@/data/client'
import { ArrowLeftIcon } from '@/ui/icons'
import { useLocale } from '@/i18n'
import { entryLayout } from '@/entry/layout'
import { Art, Logo } from '@/ui/art'
import { Button, IconButton, T, Touch } from '@/ui/controls'
import { providerOptions, type Provider } from './providers'
import { AccessHelp } from './access-help'
import { color } from '@/ui/theme'

const options = providerOptions(build.target, build.signIn)
const unavailable = options.filter(provider => build.signIn?.[provider] !== true)
const providerNames = {google:'Google', apple:'Apple'}
const symbols = {
  apple: require('../../assets/auth/apple.png'),
  google: require('../../assets/auth/google.png'),
}

export function AccessHeader({ back, disabled }: { back: () => void; disabled: boolean }) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { margin } = entryLayout(width,height,fontScale)
  return <View style={[s.header,s.tools,{paddingHorizontal:margin}]}>
    <IconButton plain disabled={disabled} label={t('Nazad')} icon={ArrowLeftIcon} onPress={back}/>
    <Logo width={Math.max(70,Math.min(142,width-2*margin-104))}/>
    <View style={{width:48}}/>
  </View>
}

export function Welcome({ signIn, signUp, disabled, children }: {
  signIn: () => void; signUp: () => void; disabled: boolean; children?: ReactNode
}) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { compact, stacked, artwork, slogan, leading, logo, space, gap, choicesWidth } = entryLayout(width,height,fontScale)
  const titleMotion = useIntroReveal('title')
  const choiceMotion = useIntroReveal('choices')
  const actionMotion = useIntroReveal('actions')
  return <>
    <View style={s.intro}>
      <Logo width={logo} target/>
      <Animated.View style={[{marginTop:space},titleMotion]}>
        <T testID="welcome-title" tone="title" accessibilityRole="header"
          style={[s.center,{fontSize:slogan,lineHeight:leading}]}>
          {t('Vaš partner za')}{'\n'}{t('svaki zadatak')}
        </T>
      </Animated.View>
      <Animated.View style={[s.choices,{marginTop:gap},stacked ? s.stack : {width:choicesWidth},choiceMotion]}>
        {(['publish','money'] as const).map(name =>
          <View key={name} testID={'welcome-art-'+name} style={[s.choice,stacked ? s.shortChoice : s.equal]}>
            <Art name={name} size={stacked ? 54 : artwork}/>
            <T tone="action" style={[stacked ? s.shrink : s.center,compact && s.smallLabel]}>
              {name === 'publish' ? t('Objavi zadatak') : t('Uskoči i zaradi')}
            </T>
          </View>)}
      </Animated.View>
    </View>
    <Animated.View style={[s.actions,actionMotion]}>
      <Button label={t('Prijavi se')} disabled={disabled} onPress={signIn} style={s.pill} testID="welcome-login"/>
      <Touch accessibilityLabel={t('Napravi nalog')} disabled={disabled}
        onPress={signUp} style={s.secondary} testID="welcome-new">
        <T tone="action" ink={color.green} style={s.center}>{t('Napravi nalog')}</T>
      </Touch>
      {children}
    </Animated.View>
  </>
}

export function ProviderButtons({ disabled, onBusy, helpOnFailure }: {
  disabled: boolean; onBusy: (busy:boolean) => boolean; helpOnFailure: boolean
}) {
  const { t } = useLocale()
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
  const missing=unavailable[0]
  const heading=unavailable.length===options.length
    ? t('Prijavite se e-poštom.')+'\n'+t('Google i Apple još nisu dostupni.')
    : missing ? t('Prijava preko naloga {provider} još nije dostupna.',{provider:providerNames[missing]})
      : undefined
  return <View style={s.providers}>
    {heading && <T tone="small" muted style={s.center}>{heading}</T>}
    <View style={s.social}>{options.map(provider => {
      const apple = provider === 'apple'
      const name = providerNames[provider]
      const supported = build.signIn?.[provider] === true
      const mark=<View style={[s.mark,!supported && s.badge]}>
        <Image source={symbols[provider]} style={apple ? s.appleMark : s.googleMark} contentFit="contain" accessible={false}/>
      </View>
      if (!supported) return <View key={provider} testID={'welcome-'+provider} accessible
        accessibilityRole="button" accessibilityState={{disabled:true}}
        accessibilityLabel={t('Prijava preko naloga {provider} još nije dostupna.',{provider:name})}
        accessibilityHint={t('Prijavite se e-poštom.')}
        style={[s.network,s.unavailable]}>
        {mark}
        <T tone="action" muted style={s.shrink}>{name}</T>
      </View>
      return <Touch key={provider} testID={'welcome-'+provider} disabled={disabled || !!opening}
        accessibilityLabel={t('Prijavite se putem naloga {provider}',{provider:name})}
        accessibilityState={{busy:opening===provider}}
        onPress={()=>void signInWith(provider)} style={[s.network,apple && s.apple]}>
        {opening===provider ? <ActivityIndicator color={apple ? color.paper : color.green}/> : mark}
        <T tone="action" style={[s.shrink,s.center,apple ? s.appleText : s.googleText]}>
          {t('Nastavi uz {provider}',{provider:name})}
        </T>
      </Touch>
    })}</View>
    {failed && <T ink={color.danger} tone="detail" accessibilityLiveRegion="polite" style={s.center}>
      {t('Prijava nije uspela. Pokušajte ponovo ili se prijavite e-poštom.')}
    </T>}
    {failed && helpOnFailure && <AccessHelp disabled={disabled} />}
  </View>
}

const s = StyleSheet.create({
  header: { alignSelf:'center',width:'100%',maxWidth:510,alignItems:'center' },
  tools: { minHeight:60,flexDirection:'row',justifyContent:'space-between' },
  center: { textAlign:'center' },
  intro: { flexGrow:1,maxHeight:650,justifyContent:'center',alignItems:'center' },
  smallLabel: { fontSize:14,lineHeight:20 },
  choices: { flexDirection:'row',justifyContent:'center',alignSelf:'center',gap:12 },
  choice: { gap:6,alignItems:'center',alignSelf:'stretch' },
  shortChoice: { flexDirection:'row',gap:14,paddingHorizontal:6 },
  actions: { gap:8 },
  pill: { borderRadius:28 },
  secondary: { minHeight:53,borderRadius:28,borderWidth:1.3,borderColor:color.green,alignItems:'center',
    justifyContent:'center',paddingVertical:12,paddingHorizontal:16 },
  providers: { gap:8 },
  social: { gap:8 },
  network: { flexDirection:'row',gap:Platform.OS==='ios'?9:7,minHeight:50,paddingVertical:9,
    paddingHorizontal:Platform.OS==='ios'?16:12,borderRadius:28,alignItems:'center',justifyContent:'center',
    backgroundColor:color.paper,borderWidth:1,borderColor:'#747775' },
  googleText: { fontFamily:'GoogleSans-Medium',fontSize:14,lineHeight:20,letterSpacing:0,color:'#1F1F1F' },
  appleText: { color:color.paper,fontFamily:Platform.OS==='ios'?'System':'sans-serif-medium' },
  unavailable: { backgroundColor:color.wash,borderColor:color.line },
  apple: { backgroundColor:'#000',borderColor:'#000' },
  mark: { width:26,height:26,overflow:'hidden',alignItems:'center',justifyContent:'center' },
  badge: { borderRadius:13 },
  appleMark: { width:44,height:44,flexShrink:0,top:2 },
  googleMark: { width:40,height:40,flexShrink:0 },
  shrink: { flexShrink:1 },
  stack: { flexDirection:'column',alignSelf:'stretch' },
  equal: { flex:1 },
})
