import { useState, type ReactNode } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import {
  BellIcon, MagnifyingGlassIcon, XIcon, CalendarBlankIcon, GearSixIcon, ListChecksIcon, PaperPlaneTiltIcon, SignOutIcon, UserIcon, WrenchIcon,
} from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { Portrait } from '@/account/shared'
import { useRead } from '@/data/requests'
import { Logo } from './art'
import { IconButton, Notice, Row, T, Touch } from './controls'
import { Rule, Sheet } from './page'
import { SearchBar } from './search'

export function MainHeader({ title, tools, count, search }: {
  title?: string; tools?: ReactNode; count?: number
  search?: { open:boolean; toggle:(open:boolean)=>void; value:string; onChange:(value:string)=>void; hint:string; testID:string }
}) {
  const { account } = useAccount()
  const active = useIsFocused()
  const inbox = useRead<{ unread: number }>('alerts.unread', {}, active && count === undefined, 60_000)
  const { width, fontScale } = useWindowDimensions()
  const t = useT()
  const [visible, open] = useState(false)
  const [error, setError] = useState<string>()
  function go(route: string) {
    open(false)
    router.push(route)
  }
  const wrap = !!title && !!tools && (width<360 || fontScale>1.15)
  if (search?.open) return <View style={[s.header,s.compact]}>
    <View style={{flex:1}}><SearchBar text={search.value} change={search.onChange} testID={search.testID}
      hint={search.hint} autoFocus /></View>
    <IconButton label={t('Zatvorite')} testID="close-search" icon={XIcon} plain
      onPress={() => { search.onChange('');search.toggle(false) }}/>
  </View>
  return <>
    <View style={[s.header,!!title && s.compact]}>
      {title ? <T tone="title" accessibilityRole="header" style={{ flex: 1 }}>{title}</T> :
        <View style={{ flex: 1 }}><Logo target width={Math.max(86, Math.min(120, width - 212))} /></View>}
      {!wrap && tools}
      {!!search && <IconButton label={search.hint} icon={MagnifyingGlassIcon} size={25} plain testID="open-search"
        onPress={() => search.toggle(true)}/>}
      {!title && <IconButton label={t('Podešavanja')} testID="settings" icon={GearSixIcon}
        plain size={25} onPress={() => go('/podesavanja')} />}
      <IconButton label={t('Obaveštenja')} testID="alerts" icon={BellIcon} plain size={25}
        onPress={() => go('/obavestenja')} badge={count ?? inbox.data?.unread ?? 0} />
      <Touch accessibilityLabel={t('Meni profila')} testID="account-menu" onPress={() => open(true)}
        style={s.account}>
        <Portrait flat size={36} avatarId={account.profile.avatarId} name={account.profile.name} />
      </Touch>
    </View>
    {wrap && <View style={s.tools}>{tools}</View>}
    <Sheet title={t('Meni profila')} visible={visible} onClose={() => open(false)}>
      <View>
        <View style={s.identity}>
          <Portrait size={50} avatarId={account.profile.avatarId} name={account.profile.name} />
          <T tone="card" style={{ flex: 1 }}>{account.profile.name}</T>
        </View>
        <Rule />
        <Row label={t('Moj profil')} icon={UserIcon} onPress={() => go('/profil')} />
        <Row label={t('Radni profil')} icon={WrenchIcon} onPress={() => go('/radni-profil')} />
        <Row label={t('Moji zadaci')} icon={ListChecksIcon} onPress={() => go('/moji-zadaci')} />
        <Row label={t('Moje prijave')} icon={PaperPlaneTiltIcon} onPress={() => go('/moje-prijave')} />
        <Row label={t('Moj raspored')} icon={CalendarBlankIcon} onPress={() => go('/raspored')} />
        <Row label={t('Podešavanja')} icon={GearSixIcon} onPress={() => go('/podesavanja')} />
        <Rule />
        <Row label={t('Odjavite se')} icon={SignOutIcon} testID="logout"
          onPress={() => void signOut().catch(err => setError(explain(t, err)))} />
        <Notice text={error} />
      </View>
    </Sheet>
  </>
}

const s = StyleSheet.create({
  header: { paddingLeft:20,paddingRight:14,flexDirection:'row',alignItems:'center',gap:1,minHeight:62,paddingVertical:7 },
  account:{width:46,height:46,alignItems:'center',justifyContent:'center',marginLeft:2},
  compact: { paddingVertical:6,minHeight:59 },
  identity: { flexDirection: 'row', alignItems: 'center', gap: 15, paddingBottom: 18, paddingTop: 7 },
  tools: { paddingHorizontal: 19, flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 10 },
})
