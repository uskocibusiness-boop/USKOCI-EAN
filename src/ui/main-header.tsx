import { useState, type ReactNode } from 'react'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import {
  BellIcon, CalendarBlankIcon, GearSixIcon, ListChecksIcon, PaperPlaneTiltIcon, SignOutIcon, UserIcon, WrenchIcon,
} from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { useT } from '@/i18n'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { Avatar } from './avatar'
import { Logo } from './art'
import { IconButton, Notice, Row, T, Touch } from './controls'
import { Rule, Sheet } from './page'
import { color } from './theme'

export function MainHeader({ title, tools, count = 0 }: { title?: string; tools?: ReactNode; count?: number }) {
  const { account } = useAccount()
  const { width, fontScale } = useWindowDimensions()
  const t = useT()
  const [visible, open] = useState(false)
  const [error, setError] = useState<string>()
  function go(route: string) {
    open(false)
    router.push(route)
  }
  const wrap = title && tools && (width < 430 || fontScale > 1.2)
  return <>
    <View style={s.header}>
      {title ? <T tone="title" accessibilityRole="header" style={{ flex: 1 }}>{title}</T> :
        <View style={{ flex: 1 }}><Logo target width={Math.max(86, Math.min(120, width - 212))} /></View>}
      {!wrap && tools}
      <IconButton label={t('Obaveštenja')} testID="alerts" icon={BellIcon} plain ink={color.green} size={24}
        onPress={() => go('/obavestenja')} badge={count} />
      {!title && <IconButton label={t('Podešavanja')} testID="settings" icon={GearSixIcon}
        onPress={() => go('/podesavanja')} />}
      <Touch accessibilityLabel={t('Meni profila')} testID="account-menu" onPress={() => open(true)}
        style={{ marginLeft: 5 }}>
        <Avatar size={48} name={account.profile.name} ring />
      </Touch>
    </View>
    {wrap && <View style={s.tools}>{tools}</View>}
    <Sheet title={t('Meni profila')} visible={visible} onClose={() => open(false)}>
      <View>
        <View style={s.identity}>
          <Avatar size={52} name={account.profile.name} />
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
  header: { paddingHorizontal: 19, flexDirection: 'row', alignItems: 'center', gap: 6, minHeight: 70, paddingVertical: 9 },
  identity: { flexDirection: 'row', alignItems: 'center', gap: 15, paddingBottom: 18, paddingTop: 7 },
  tools: { paddingHorizontal: 19, flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 10 },
})
