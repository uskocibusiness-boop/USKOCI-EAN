import { useRef, useState } from 'react'
import { router } from 'expo-router'
import {
  BellIcon, DevicesIcon, EnvelopeSimpleIcon, GlobeHemisphereEastIcon, InfoIcon, KeyIcon, LifebuoyIcon,
  ShieldCheckIcon, SignOutIcon, TranslateIcon, TrashIcon, UserCircleIcon, UserIcon,
} from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { LanguageSheet } from '@/auth/consent'
import { signOut } from '@/data/client'
import { explain } from '@/data/errors'
import { useLocale, useT } from '@/i18n'
import { languageNames, marketName } from '@/region'
import { Button, LinkButton, Notice, Row, T } from '@/ui/controls'
import { Rule, Screen, Sheet } from '@/ui/page'
import { back, Group, Portrait, Section, useProfileChange } from './shared.tsx'

export function SettingsScreen() {
  const { t, language } = useLocale()
  const [choosing, show] = useState(false)
  const action = useProfileChange()
  return <Screen title={t('Podešavanja')} wash onBack={back} testID="settings">
    <Group>
      <Row icon={UserCircleIcon} label={t('Nalog')} onPress={() => router.push('/podesavanja/nalog')} />
      <Rule />
      <Row icon={BellIcon} label={t('Obaveštenja')} onPress={() => router.push('/podesavanja/obavestenja')} />
      <Rule />
      <Row icon={ShieldCheckIcon} label={t('Privatnost i bezbednost')}
        onPress={() => router.push('/podesavanja/privatnost')} />
      <Rule />
      <Row icon={TranslateIcon} label={t('Jezik aplikacije')} detail={languageNames[language]}
        onPress={() => show(true)} disabled={action.pending} testID="settings-language" />
    </Group>
    <Notice text={explain(t, action.error)} />
    {action.stale && <LinkButton label={t('Učitajte sačuvane podatke')} disabled={action.pending}
      onPress={() => void action.reload()} />}
    <Group>
      <Row icon={LifebuoyIcon} label={t('Pomoć i podrška')} onPress={() => router.push('/podrska')} />
      <Rule />
      <Row icon={InfoIcon} label={t('O aplikaciji')} onPress={() => router.push('/podesavanja/o-aplikaciji')} />
    </Group>
    <LanguageSheet visible={choosing} onClose={() => show(false)} onSelect={next => {
      if (language !== next) void action.save('account.language', { language: next })
    }} />
  </Screen>
}

export function AccountScreen() {
  const { t, language } = useLocale()
  const { session, account: { profile } } = useAccount()
  return <Screen title={t('Nalog')} onBack={back} wash testID="account">
    <Group>
      <Row icon={UserIcon} label={t('Lični podaci')} detail={profile.name}
        trailing={<Portrait name={profile.name} avatarId={profile.avatarId} size={44} />}
        onPress={() => router.push('/profil/podaci')} />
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
