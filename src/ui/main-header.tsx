import { useEffect, useRef, useState, useSyncExternalStore, type ReactNode } from 'react'
import { AccessibilityInfo, Modal, Pressable, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withSequence, withTiming } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { router, useIsFocused } from 'expo-router'
import {
  BellIcon, CaretRightIcon, XIcon, GearSixIcon,
  BriefcaseIcon, ListChecksIcon, PaperPlaneTiltIcon, CalendarBlankIcon,
} from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { Logout } from '@/account/logout'
import { Portrait } from '@/account/shared'
import { focusManager } from '@tanstack/react-query'
import { countMark } from '@/alerts/activity'
import { useRead } from '@/data/requests'
import { Logo } from './art'
import { IconButton, Row, T, Touch } from './controls'
import { Rule } from './page'
import { color } from './theme'

export function MainHeader({ title, actions }: { title?:string; actions?:ReactNode }) {
  if (!title) return <HomeHeader />
  return <View style={s.header} testID="section-header">
    <T tone="title" accessibilityRole="header" style={s.grow} numberOfLines={1}
      adjustsFontSizeToFit minimumFontScale={.7} maxFontSizeMultiplier={1.6}>{title}</T>
    {actions}
  </View>
}

const black = '#000000'

// The API counts unread groups up to 100. The first settled
// value on each visit is a baseline, including when Android resumes.
function useArrival(owner:string, visible:boolean, ready:boolean, unread:number) {
  const foreground = useSyncExternalStore(focusManager.subscribe, () => focusManager.isFocused())
  const seen = useRef<number | undefined>(undefined)
  const lift = useSharedValue(0)
  useEffect(() => {
    seen.current = undefined
    lift.set(0)
  },[owner,visible,foreground,lift])
  useEffect(() => {
    if (!visible || !foreground || !ready) return
    const before = seen.current
    seen.current = unread
    if (before == null || unread === before) return
    if (unread < before) { lift.set(0); return }
    // Read the current OS preference, even if it changed after launch.
    let live = true
    void AccessibilityInfo.isReduceMotionEnabled().then(reduced => {
      if (!live || reduced) return
      lift.set(withSequence(
        withTiming(1,{duration:62,easing:Easing.out(Easing.quad)}),
        withTiming(0,{duration:194,easing:Easing.out(Easing.cubic)}),
      ))
    },()=>{})
    return () => { live = false }
  },[owner,visible,foreground,ready,unread,lift])
  return useAnimatedStyle(() => {
    const part = lift.get()
    return {transform:[{translateX:-3*part},{translateY:4*part},{scale:1-.14*part}]}
  })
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
  const mark = countMark(unread)
  const arrival = useArrival(account.userId, active && !visible && inbox.isSuccess,
    inbox.fetchStatus === 'idle' && !inbox.isStale, unread)
  const diameter = fontScale > 1.1 ? 26 : 22
  return <>
    <View testID="home-header" style={[s.homeBar,{width:bar,paddingHorizontal:margin}]}>
      <View style={[s.start,slot]}>
        <Touch testID="alerts" style={s.homeBell} onPress={() => go('/obavestenja')}
          accessibilityLabel={mark ? t('Obaveštenja')+', '+t('Nepročitano')+' '+mark : t('Obaveštenja')}>
          <BellIcon size={26} color={black}/>
          {!!mark && <Animated.View testID="alerts-count" pointerEvents="none" accessibilityElementsHidden
            importantForAccessibility="no-hide-descendants" style={[s.count,arrival,
              {minWidth:diameter,height:diameter,right:mark.length===1 ? 8 : mark.length===2 ? 3 : 0}]}>
            <T tone="label" ink={color.paper} numberOfLines={1} maxFontSizeMultiplier={1.2} style={s.digits}>{mark}</T>
          </Animated.View>}
        </Touch>
      </View>
      <Logo target width={logo} />
      <Touch accessibilityLabel={[t('Meni profila'),name].filter(Boolean).join(', ')}
        accessibilityState={{expanded:visible}} testID="account-menu"
        onPress={() => open(true)} style={[s.homeAccount,slot]}>
        <View style={s.frame}>
          <Portrait flat size={46} avatarId={account.profile.avatarId} name={name} />
        </View>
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
            <Logout testID="logout" />
          </ScrollView>
        </Animated.View>}
      </Animated.View>
    </Modal>
  </>
}

const s = StyleSheet.create({
  homeBar:{alignSelf:'center',flexDirection:'row',alignItems:'center',justifyContent:'space-between',paddingVertical:4},
  start:{alignItems:'center',justifyContent:'center',minHeight:70},
  homeBell:{width:70,height:70,maxWidth:'100%',alignItems:'center',justifyContent:'center'},
  count:{position:'absolute',bottom:44,alignItems:'center',justifyContent:'center',paddingHorizontal:4,
    borderWidth:1.5,borderRadius:16,borderColor:color.paper,backgroundColor:color.destructive},
  digits:{fontSize:12,lineHeight:16,fontVariant:['tabular-nums']},
  frame:{borderWidth:1,borderRadius:24,borderColor:black},
  homeAccount:{minHeight:48,flexDirection:'column',alignItems:'center',justifyContent:'center',gap:1},
  grow:{flex:1,minWidth:0},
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
