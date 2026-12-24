import { useRef, useState, type ReactNode } from 'react'
import { ActivityIndicator, StyleSheet, View, useWindowDimensions } from 'react-native'
import Animated from 'react-native-reanimated'
import Svg, { Defs, Image as SvgImage, Mask, Rect } from 'react-native-svg'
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

const options = providerOptions(build.target, build.signIn).filter(provider => build.signIn?.[provider] === true)
const providerNames = {google:'Google', apple:'Apple'}
const symbols = {
  apple: require('../../assets/auth/apple.png'),
  google: require('../../assets/auth/google.png'),
}

export function AccessHeader({ back, disabled, standalone, testID }: {
  back: () => void; disabled: boolean; standalone?: boolean; testID?: string
}) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { margin } = entryLayout(width,height,fontScale)
  return <View style={[s.header,s.tools,{paddingHorizontal:margin}]}>
    <IconButton plain testID={testID} disabled={disabled} label={t('Nazad')} icon={ArrowLeftIcon} onPress={back}/>
    {!standalone && <>
      <Logo width={Math.max(70,Math.min(142,width-2*margin-108))}/>
      <View style={{width:48}}/>
    </>}
  </View>
}

export function AccessTitle({ title }: { title: string }) {
  const { width, height, fontScale } = useWindowDimensions()
  const { compact } = entryLayout(width, height, fontScale)
  return <View style={{ alignItems: 'center', gap: compact ? 10 : 20, marginBottom: 6 }}>
    <Logo width={compact ? 136 : 168} />
    <T tone="display" accessibilityRole="header" style={{ textAlign: 'center' }}>{title}</T>
  </View>
}

export function Welcome({ signIn, signUp, disabled, children }: {
  signIn: () => void; signUp: () => void; disabled: boolean; children?: ReactNode
}) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { compact, stacked, artwork, slogan, leading, logo, space, gap, choicesWidth } = entryLayout(width,height,fontScale)
  const short = compact && options.length > 0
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
    <Animated.View style={[s.actions,short && s.shortActions,actionMotion]}>
      <Button label={t('Prijavi se')} disabled={disabled} onPress={signIn} style={[s.pill,short && s.shortPill]} testID="welcome-login"/>
      <Touch accessibilityLabel={t('Napravi nalog')} disabled={disabled}
        onPress={signUp} style={[s.secondary,short && s.shortPill]} testID="welcome-new">
        <T tone="action" ink={color.green} style={s.center}>{t('Napravi nalog')}</T>
      </Touch>
      {children}
    </Animated.View>
  </>
}

function ProviderMark({ provider }: { provider: Provider }) {
  if (provider === 'google') return <View style={s.mark}>
    <Image source={symbols.google} style={s.googleMark} contentFit="contain" accessible={false}/>
  </View>
  // The bundled Apple tile has a white logo on black. Its luminance gives
  // the original silhouette on the light button, including the clear space.
  return <Svg width={44} height={44} viewBox="12 4 108 108" accessible={false}>
    <Defs>
      <Mask id="apple" maskType="luminance" maskUnits="userSpaceOnUse" x={0} y={0} width={132} height={132}>
        <SvgImage href={symbols.apple} width={132} height={132}/>
      </Mask>
    </Defs>
    <Rect width={132} height={132} fill="#000" mask="url(#apple)"/>
  </Svg>
}

export function ProviderButtons({ disabled, onBusy, helpOnFailure }: {
  disabled: boolean; onBusy: (busy:boolean) => boolean; helpOnFailure: boolean
}) {
  const { t } = useLocale()
  const { width, height, fontScale } = useWindowDimensions()
  const { compact } = entryLayout(width,height,fontScale)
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
  return <View style={[s.providers,compact && s.shortProviders]}>
    <View style={s.divider} testID="welcome-or">
      <View style={s.line}/>
      <T tone={compact?'small':'detail'} muted>{t('ili')}</T>
      <View style={s.line}/>
    </View>
    <View style={s.social}>{options.map(provider =>
      <Touch key={provider} testID={'welcome-'+provider} disabled={disabled || !!opening}
        accessibilityLabel={t('Prijavite se putem naloga {provider}',{provider:providerNames[provider]})}
        accessibilityState={{busy:opening===provider}}
        onPress={()=>void signInWith(provider)} style={[s.network,compact && s.shortNetwork]}>
        {opening===provider ? <ActivityIndicator color={color.green}/> : <ProviderMark provider={provider}/>}
      </Touch>
    )}</View>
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
  shortActions: { gap:6 },
  pill: { borderRadius:28 },
  shortPill: { minHeight:48,paddingVertical:11 },
  secondary: { minHeight:53,borderRadius:28,borderWidth:1.3,borderColor:color.green,alignItems:'center',
    justifyContent:'center',paddingVertical:12,paddingHorizontal:16 },
  providers: { gap:12,paddingTop:4 },
  shortProviders: { gap:6,paddingTop:0 },
  divider: { flexDirection:'row',alignItems:'center',gap:12 },
  line: { height:1,flex:1,backgroundColor:color.line },
  social: { flexDirection:'row',flexWrap:'wrap',justifyContent:'center',gap:12 },
  network: { width:56,height:56,borderRadius:13,alignItems:'center',justifyContent:'center',
    backgroundColor:color.paper,borderWidth:1.2,borderColor:color.line },
  shortNetwork: { width:48,height:48,borderRadius:12 },
  mark: { width:28,height:28,overflow:'hidden',alignItems:'center',justifyContent:'center' },
  googleMark: { width:44,height:44,flexShrink:0 },
  shrink: { flexShrink:1 },
  stack: { flexDirection:'column',alignSelf:'stretch' },
  equal: { flex:1 },
})
