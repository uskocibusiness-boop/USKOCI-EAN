import { useEffect, useRef, useState, type ReactNode } from 'react'
import { Modal, Pressable, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import Animated, { Easing, useAnimatedStyle, useReducedMotion, useSharedValue, withTiming } from 'react-native-reanimated'
import { scheduleOnRN } from 'react-native-worklets'
import { router, useIsFocused } from 'expo-router'
import {
  BellIcon, CaretRightIcon, MagnifyingGlassIcon, XIcon, GearSixIcon, SignOutIcon,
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

export function MainHeader({ title, tools, count, search }: {
  title?: string; tools?: ReactNode; count?: number
  search?: { open:boolean; toggle:(open:boolean)=>void; value:string; onChange:(value:string)=>void; hint:string; testID:string }
}) {
  const { account } = useAccount()
  const {top,bottom,left,right} = useSafeAreaInsets()
  const reduce = useReducedMotion()
  const active = useIsFocused()
  const inbox = useRead<{ unread: number }>('alerts.unread', {}, active && count === undefined, 60_000)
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
  const usable = width-left-right
  const nameWidth = Math.max(58, Math.min(84, usable-256))
  // Equal side slots keep the mark at the window midpoint, even with a
  // one-sided inset, a long name or a three-character notification badge.
  const home = !title
  const bar = Math.min(720,width-2*Math.max(left,right))
  const margin = bar < 360 ? 14 : 19
  const logo = Math.max(60,Math.min(134,Math.round(bar*.33),bar-2*(margin+55)))
  const stack = (bar-logo)/2-margin < 44+48*fontScale
  const portraitSize = home ? (stack ? 36 : 38) : 46
  const wrap = !!title && !!tools && (width<360 || fontScale>1.15)
  const menuInset = usable / fontScale < 200 ? 6 : 14
  const menuLeft = (home ? (width-bar)/2 : left) + menuInset
  const compact = !!title && !!search && usable - nameWidth - 132 < 128 * fontScale
  // Reserve both actions and the portrait while keeping a complete single-word heading.
  const titleScale = compact ? Math.max(1, (usable - nameWidth - 118) / 110) : undefined
  if (search?.open) return <View style={[s.header,s.compact]}>
    <View style={{flex:1}}><SearchBar text={search.value} change={search.onChange} testID={search.testID}
      hint={search.hint} autoFocus /></View>
    <IconButton label={t('Zatvorite')} testID="close-search" icon={XIcon} plain
      onPress={() => { search.onChange('');search.toggle(false) }}/>
  </View>
  const bell = <IconButton label={t('Obaveštenja')} testID="alerts" icon={BellIcon} plain size={25} style={home ? s.homeBell : undefined}
    onPress={() => go('/obavestenja')} badge={count ?? inbox.data?.unread ?? 0} />
  const profile = <Touch accessibilityLabel={[t('Meni profila'),name].filter(Boolean).join(', ')} accessibilityState={{expanded:visible}}
    testID="account-menu" onPress={() => { setError(undefined); open(true) }}
    style={home ? [s.homeAccount,stack && s.vertical] : [s.account,{maxWidth:nameWidth}]}>
    <Portrait flat size={portraitSize} avatarId={account.profile.avatarId} name={name} />
    {!!shortName && <T tone={home ? 'label' : 'small'} ink={color.green} testID="account-name" numberOfLines={1}
      ellipsizeMode="tail" style={[s.shortName,home && !stack && s.shrink]}>{shortName}</T>}
  </Touch>
  return <>
    {home ? <View testID="home-header" style={[s.homeBar,{width:bar,paddingHorizontal:margin}]}>
      <View style={s.start}>{profile}</View>
      <Logo target width={logo} />
      <View style={s.end}>{bell}</View>
    </View> : <View style={[s.header,s.compact,compact && s.narrow]}>
      <T tone="title" maxFontSizeMultiplier={titleScale}
        accessibilityRole="header" style={[{ flex: 1 },compact && s.smallTitle]}>{title}</T>
      {!wrap && tools}
      {!!search && <IconButton label={search.hint} icon={MagnifyingGlassIcon} size={25} plain testID="open-search"
        onPress={() => search.toggle(true)}/>}
      {bell}
      {profile}
    </View>}
    {wrap && <View style={s.tools}>{tools}</View>}
    <Modal visible={visible && active} transparent statusBarTranslucent navigationBarTranslucent
      animationType="none" onRequestClose={close}>
      <Animated.View style={[s.veil,home && s.left,shade,{paddingTop:top+8,paddingBottom:bottom+10,paddingLeft:menuLeft,paddingRight:right+menuInset}]}>
        <Pressable accessible={false} onPress={close} style={StyleSheet.absoluteFill}/>
        {visible && <Animated.View style={[s.menu,home && s.leftOrigin,pop]}
          accessibilityViewIsModal onAccessibilityEscape={close} testID="profile-menu">
          <View style={s.menuTitle}>
            <T tone="section" accessibilityRole="header" style={{flex:1}}>{t('Meni profila')}</T>
            <IconButton plain icon={XIcon} label={t('Zatvorite')} onPress={close}/>
          </View>
          <ScrollView style={{flexShrink:1}} contentContainerStyle={[s.menuBody,usable / fontScale < 200 && {paddingHorizontal:10}]} showsVerticalScrollIndicator={false}>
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
  homeBar:{alignSelf:'center',flexDirection:'row',alignItems:'center',minHeight:58,paddingVertical:4},
  start:{flex:1,minWidth:0,alignItems:'flex-start',paddingRight:4},
  end:{flex:1,minWidth:0,alignItems:'flex-end',paddingLeft:4},
  homeBell:{width:48,height:48},
  homeAccount:{minHeight:48,minWidth:48,maxWidth:'100%',flexDirection:'row',alignItems:'center',gap:6},
  vertical:{flexDirection:'column',gap:1},
  shrink:{flexShrink:1},
  left:{alignItems:'flex-start'},
  leftOrigin:{transformOrigin:'left top'},
  veil:{flex:1,backgroundColor:color.veil,alignItems:'flex-end'},
  menu:{width:'100%',transformOrigin:'right top',maxWidth:390,flexShrink:1,borderRadius:26,overflow:'hidden',backgroundColor:color.paper},
  menuTitle:{flexDirection:'row',alignItems:'center',paddingLeft:20,paddingRight:9,paddingVertical:7,gap:8},
  menuBody:{paddingHorizontal:20,paddingTop:4,paddingBottom:10},
  header: { paddingLeft:20,paddingRight:14,flexDirection:'row',alignItems:'center',gap:1,minHeight:62,paddingVertical:5 },
  account:{minWidth:54,minHeight:48,alignItems:'center',justifyContent:'center',marginLeft:3,gap:2},
  shortName:{textAlign:'center',maxWidth:'100%',lineHeight:20},
  compact: { paddingVertical:2,minHeight:59 },
  narrow: { paddingLeft:12,paddingRight:8 },
  smallTitle: {fontSize:21,lineHeight:32},
  identity: { flexDirection: 'row', alignItems: 'center', gap: 14, paddingBottom: 16, paddingTop: 6 },
  accountName: { flex: 1, minWidth: 0, gap: 2 },
  tools: { paddingHorizontal: 19, flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 10 },
})
