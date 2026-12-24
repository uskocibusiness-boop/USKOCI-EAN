import { useEffect, useRef, useState } from 'react'
import { Modal, Pressable, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { router, useIsFocused } from 'expo-router'
import {
  ArrowLeftIcon, BellIcon, CaretRightIcon, MagnifyingGlassIcon, XIcon, GearSixIcon, SignOutIcon,
  BriefcaseIcon, ListChecksIcon, PaperPlaneTiltIcon, CalendarBlankIcon,
} from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { Portrait } from '@/account/shared'
import { useRead } from '@/data/requests'
import { Logo } from './art'
import { IconButton, Notice, Row, T, Touch } from './controls'
import { Rule } from './page'
import { SearchBar } from './search'
import { color } from './theme'

type Search = {
  open:boolean; toggle:(open:boolean)=>void; value:string; onChange:(value:string)=>void; hint:string; testID:string
}

export function MainHeader({ title, search }: { title?:string; search?:Search }) {
  if (!title) return <HomeHeader />
  if (search?.open) return <HeaderSearch search={search} />
  return <View style={s.header} testID="section-header">
    <T tone="title" accessibilityRole="header" style={s.grow} numberOfLines={1}
      adjustsFontSizeToFit minimumFontScale={.7} maxFontSizeMultiplier={1.6}>{title}</T>
    {search && <IconButton label={search.hint} icon={MagnifyingGlassIcon} size={25} plain testID="open-search" style={s.action}
      onPress={() => search.toggle(true)}/>}
  </View>
}

function HeaderSearch({ search }: { search:Search }) {
  const t = useT()
  const {width,fontScale} = useWindowDimensions()
  const {left,right} = useSafeAreaInsets()
  // Allow for the back action and the field's inset and magnifier.
  const textWidth = Math.min(760,width-2*Math.max(left,right))-120
  return <View style={[s.header,s.search]} testID="section-search">
    <IconButton label={t('Nazad')} testID="close-search" icon={ArrowLeftIcon} plain style={s.action}
      onPress={() => { search.onChange('');search.toggle(false) }}/>
    <View style={s.grow}><SearchBar text={search.value} change={search.onChange} testID={search.testID}
      hint={textWidth<160*fontScale ? t('Traži') : search.hint} autoFocus /></View>
  </View>
}

function HomeHeader() {
  const { account } = useAccount()
  const {top,bottom,left,right} = useSafeAreaInsets()
  const reduce = useReducedMotion()
  const active = useIsFocused()
  const inbox = useRead<{ unread: number }>('alerts.unread', {navigation:true}, active, 60_000)
  const { width, fontScale } = useWindowDimensions()
  const t = useT()
  const [visible, open] = useState(false)
  const [error, setError] = useState<string>()
  const closing = useRef(false)
  const progress = useSharedValue(0)
  const shade = useAnimatedStyle(() => ({opacity:progress.get()}))
  const pop = useAnimatedStyle(() => ({
    transform:[{translateY:-10*(1-progress.get())},{scale:.956+.044*progress.get()}],
  }))
  useEffect(() => {
    if (!active) open(false)
    if (!visible || !active) {
      progress.set(0)
      closing.current = false
    } else progress.set(reduce?1:withTiming(1,{duration:176,easing:Easing.out(Easing.cubic)}))
  },[active,visible,reduce,progress])
  function dismissed() { open(false) }
  function close() {
    if (closing.current) return
    closing.current = true
    if (reduce) return dismissed()
    progress.set(withTiming(0,{duration:132,easing:Easing.in(Easing.quad)},done => {
      if (done) scheduleOnRN(dismissed)
    }))
  }
  function go(route: string) {
    if (closing.current) return
    open(false)
    router.push(route)
  }
  // Keep the full display name in the profile menu and the accessible label.
  const name = account.profile.name.trim()
  const shortName = name.split(/\s+/u,1)[0]
  // Screen already pads both edges by the larger safe inset. Reserve equal
  // slots so that name, badge, text zoom and a camera cutout never move the mark.
  const bar = Math.min(720,width-2*Math.max(left,right))
  const margin = bar < 300 ? 8 : bar < 360 ? 14 : 19
  const logo = Math.min(134,Math.round(bar/3),Math.max(60,bar-2*(margin+90)))
  const slot = {width:Math.min(100,Math.floor((bar-logo)/2-margin-4))}
  const compactMenu = bar / fontScale < 220
  const menuInset = (width-bar)/2 + (compactMenu ? 6 : 14)
  const unread = inbox.data?.unread ?? 0
  return <>
    <View testID="home-header" style={[s.homeBar,{width:bar,paddingHorizontal:margin}]}>
      <View style={[s.start,slot]}>
        <IconButton label={unread ? t('Obaveštenja')+', '+t('Nepročitano') : t('Obaveštenja')}
          testID="alerts" icon={BellIcon} plain size={26} style={s.homeBell} ink={color.green}
          onPress={() => go('/obavestenja')} badge={unread} />
      </View>
      <Logo target width={logo} />
      <Touch accessibilityLabel={[t('Meni profila'),name].filter(Boolean).join(', ')}
        accessibilityState={{expanded:visible}} testID="account-menu"
        onPress={() => { setError(undefined); open(true) }} style={[s.homeAccount,slot]}>
        <Portrait flat size={46} avatarId={account.profile.avatarId} name={name} />
        {!!shortName && <T tone="label" ink={color.green} testID="account-name" numberOfLines={1}
          adjustsFontSizeToFit minimumFontScale={.8} maxFontSizeMultiplier={bar<270 ? 1.1 : 1.25}
          ellipsizeMode="tail" style={s.shortName}>{shortName}</T>}
      </Touch>
    </View>
    <Modal visible={visible && active} transparent statusBarTranslucent navigationBarTranslucent
      animationType="none" onRequestClose={close}>
      <Animated.View style={[s.veil,shade,{paddingTop:top+8,paddingBottom:bottom+10,paddingHorizontal:menuInset}]}>
        <Pressable accessible={false} onPress={close} style={StyleSheet.absoluteFill}/>
        {visible && <Animated.View style={[s.menu,pop]}
          accessibilityViewIsModal onAccessibilityEscape={close} testID="profile-menu">
          <View style={s.menuTitle}>
            <T tone="section" accessibilityRole="header" style={{flex:1}}>{t('Meni profila')}</T>
            <IconButton plain icon={XIcon} label={t('Zatvorite')} onPress={close}/>
          </View>
          <ScrollView style={{flexShrink:1}} contentContainerStyle={[s.menuBody,compactMenu && s.menuCompact]} showsVerticalScrollIndicator={false}>
            <Touch quiet style={s.identity} onPress={() => go('/profil')} testID="profile-open"
              accessibilityLabel={t('Moj profil')} accessibilityHint={account.profile.name}>
              <Portrait flat size={56} avatarId={account.profile.avatarId} name={account.profile.name} />
              <View style={s.accountName}>
                <T tone="card">{account.profile.name}</T>
                <T tone="detail" ink={color.green}>{t('Moj profil')}</T>
              </View>
              <CaretRightIcon size={19} color={color.secondary} />
            </Touch>
            <Rule />
            <Row label={t('Radni profil')} icon={BriefcaseIcon} onPress={() => go('/radni-profil')} />
            <Row label={t('Moji zadaci')} icon={ListChecksIcon} onPress={() => go('/moji-zadaci')} />
            <Row label={t('Moje prijave')} icon={PaperPlaneTiltIcon} onPress={() => go('/moje-prijave')} />
            <Row label={t('Moj raspored')} icon={CalendarBlankIcon} onPress={() => go('/raspored')} />
            <Row label={t('Podešavanja')} testID="menu-settings" icon={GearSixIcon} onPress={() => go('/podesavanja')} />
            <Rule />
            <Row label={t('Odjavite se')} icon={SignOutIcon} testID="logout"
              onPress={() => void signOut().catch(err => setError(explain(t, err)))} />
            <Notice text={error} />
          </ScrollView>
        </Animated.View>}
      </Animated.View>
    </Modal>
  </>
}

const s = StyleSheet.create({
  homeBar:{alignSelf:'center',flexDirection:'row',alignItems:'center',justifyContent:'space-between',paddingVertical:4},
  // Keep the bell level with the logo while reserving room above it for 99+.
  start:{alignItems:'center',paddingBottom:14},
  homeBell:{width:56,height:56,paddingTop:14},
  homeAccount:{minHeight:48,flexDirection:'column',alignItems:'center',justifyContent:'center',gap:1},
  grow:{flex:1,minWidth:0},
  action:{width:48,height:48},
  search:{paddingLeft:6,gap:4},
  menuCompact:{paddingHorizontal:10},
  veil:{flex:1,backgroundColor:color.veil,alignItems:'flex-end'},
  menu:{width:'100%',transformOrigin:'right top',maxWidth:390,flexShrink:1,borderRadius:26,overflow:'hidden',backgroundColor:color.paper},
  menuTitle:{flexDirection:'row',alignItems:'center',paddingLeft:20,paddingRight:9,paddingVertical:7,gap:8},
  menuBody:{paddingHorizontal:20,paddingTop:4,paddingBottom:10},
  header:{width:'100%',maxWidth:760,alignSelf:'center',flexDirection:'row',alignItems:'center',
    minHeight:56,paddingVertical:4,paddingLeft:18,paddingRight:12,gap:8},
  shortName:{textAlign:'center',width:'100%',lineHeight:20},
  identity: { flexDirection: 'row', alignItems: 'center', gap: 14, paddingBottom: 16, paddingTop: 6 },
  accountName: { flex: 1, minWidth: 0, gap: 2 },
})
