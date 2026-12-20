import { useRef, useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { router } from 'expo-router'
import {
  BellIcon, BookOpenIcon, CaretRightIcon, DevicesIcon, EnvelopeSimpleIcon, GlobeHemisphereEastIcon, InfoIcon, KeyIcon, LifebuoyIcon,
  ShieldCheckIcon, SignOutIcon, TranslateIcon, TrashIcon,
} from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { LanguageSheet } from '@/auth/consent'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { SettingsGuide } from '@/entry/guide'
import { useLocale, useT } from '@/i18n'
import { languageNames, marketName } from '@/region'
import { Button, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Rule, Screen, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { back, Group, Portrait, Section, useProfileChange } from './shared.tsx'

function AccountEntry({ label, onPress }: { label: string; onPress: () => void }) {
  const { account: { profile } } = useAccount()
  return <Touch quiet style={s.identity} onPress={onPress} accessibilityLabel={label} accessibilityHint={profile.name}>
    <Portrait flat name={profile.name} avatarId={profile.avatarId} size={56} />
    <View style={s.copy}>
      <T tone="card">{profile.name}</T>
      <T tone="detail" ink={color.green}>{label}</T>
    </View>
    <CaretRightIcon size={19} color={color.secondary} />
  </Touch>
}

export function SettingsScreen() {
  const { t, language } = useLocale()
  const [panel, show] = useState<'language' | 'guide'>()
  const action = useProfileChange()
  return <Screen title={t('Podešavanja')} wash onBack={back} testID="settings">
    <Group>
      <AccountEntry label={t('Nalog')} onPress={() => router.push('/podesavanja/nalog')} />
      <Rule />
      <Row icon={BellIcon} label={t('Obaveštenja')} onPress={() => router.push('/podesavanja/obavestenja')} />
      <Row icon={ShieldCheckIcon} label={t('Privatnost i bezbednost')}
        onPress={() => router.push('/podesavanja/privatnost')} />
      <Row icon={TranslateIcon} label={t('Jezik aplikacije')} detail={languageNames[language]}
        onPress={() => show('language')} disabled={action.pending} testID="settings-language" />
    </Group>
    <Notice text={explain(t, action.error)} />
    {action.stale && <LinkButton label={t('Učitajte sačuvane podatke')} disabled={action.pending}
      onPress={() => void action.reload()} />}
    <Group>
      <Row icon={BookOpenIcon} label={t('Kratak vodič')} onPress={() => show('guide')} testID="settings-guide" />
      <Row icon={LifebuoyIcon} label={t('Pomoć i podrška')} onPress={() => router.push('/podrska')} />
      <Row icon={InfoIcon} label={t('O aplikaciji')} onPress={() => router.push('/podesavanja/o-aplikaciji')} />
    </Group>
    <SettingsGuide open={panel === 'guide'} close={() => show(undefined)} />
    <LanguageSheet visible={panel === 'language'} onClose={() => show(undefined)} onSelect={next => {
      if (language !== next) void action.save('account.language', { language: next })
    }} />
  </Screen>
}

export function AccountScreen() {
  const { t, language } = useLocale()
  const { session, account: { profile } } = useAccount()
  return <Screen title={t('Nalog')} onBack={back} wash testID="account">
    <Group>
      <AccountEntry label={t('Lični podaci')} onPress={() => router.push('/profil/podaci')} />
      <Rule />
      <Row icon={EnvelopeSimpleIcon} label={t('E-pošta za prijavu')} detail={session.user.email} />
      <Row icon={GlobeHemisphereEastIcon} label={t('Zemlja naloga')} detail={marketName(profile.market, language)} />
    </Group>
    <Section title={t('Pristup nalogu')}>
      <Row icon={KeyIcon} label={t('Promenite lozinku')} onPress={() => router.push('/podesavanja/lozinka')} />
      <Row icon={DevicesIcon} label={t('Aktivne sesije')} onPress={() => router.push('/podesavanja/pristup')} />
    </Section>
    <Group>
      <Logout />
      <Rule />
      <Row icon={TrashIcon} label={t('Brisanje naloga')} danger onPress={() => router.push('/podesavanja/brisanje')} />
    </Group>
  </Screen>
}

function Logout() {
  const t = useT()
  const [confirm, show] = useState(false)
  const [pending, wait] = useState(false)
  const [error, fail] = useState<unknown>()
  const lock = useRef(false)
  async function logout() {
    if (lock.current) return
    lock.current = true
    wait(true)
    fail(undefined)
    try { await signOut() }
    catch (e) { fail(e) }
    finally { lock.current = false; wait(false) }
  }
  return <>
    <Row icon={SignOutIcon} label={t('Odjavite se')} onPress={() => show(true)} testID="account-logout" />
    <Sheet visible={confirm} title={t('Odjavite se')} onClose={() => { if (!pending) { show(false); fail(undefined) } }}>
      <T>{t('Odjavićete se samo na ovom uređaju.')}</T>
      <Notice text={explain(t, error)} />
      <Button label={t('Odjavite se')} onPress={logout} loading={pending} testID="logout-confirm" />
    </Sheet>
  </>
}

const s = StyleSheet.create({
  identity: { flexDirection:'row', alignItems:'center', gap:14, paddingVertical:14 },
  copy: { flex:1, minWidth:0, gap:2 },
})
