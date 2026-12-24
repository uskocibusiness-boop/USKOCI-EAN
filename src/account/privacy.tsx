import { PlayNotice } from '@/updates/play-notice'
import { useState } from 'react'
import { Linking, Platform, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import Constants from 'expo-constants'
import {
  ArrowSquareOutIcon, DownloadSimpleIcon, FileTextIcon, FingerprintSimpleIcon, LifebuoyIcon, ProhibitIcon, TrashIcon,
} from '@/ui/icons'
import { useAccount } from '@/auth/account'
import { Document } from '@/auth/consent'
import { previewMarket, type DocumentKind } from '@/auth/document-preview'
import { explain } from '@/data/errors'
import { useRead } from '@/data/requests'
import { useLocale, useT } from '@/i18n'
import { MapPrivacy } from '@/interview/map-choice'
import { purpose, useAiChoice } from '@/privacy/ai'
import { placeAttribution } from '@/places'
import { formatDateTime, languageNames, marketName, markets } from '@/region'
import { Logo } from '@/ui/art'
import { Button, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading } from '@/ui/loading'
import type { Acceptance, BlockedPerson } from './models.ts'
import { back, Group, Retry, Section, useContactChange } from './shared.tsx'

function Documents() {
  const t = useT()
  const { account } = useAccount()
  const [doc, show] = useState<DocumentKind | null>(null)
  const market = account.markets.find(item => item.id === account.profile.market)
  // Opening settings should not transfer the full agreement and privacy texts.
  const trial=previewMarket(market)
  return <Group>
    <Row icon={FileTextIcon} testID="open-terms" label={t('Uslovi korišćenja')}
      detail={trial ? undefined : market?.termsVersion} onPress={() => show('terms')} />
    <Rule />
    <Row icon={FingerprintSimpleIcon} testID="open-privacy" label={t('Politika privatnosti')} detail={trial ? undefined : market?.privacyVersion}
      onPress={() => show('privacy')} />
    <Document kind={doc} market={market} onClose={() => show(null)} />
  </Group>
}

function Acceptances() {
  const { t, language } = useLocale()
  const [selected,show] = useState<{ entry:Acceptance; kind:'terms'|'privacy' }>()
  const active = useIsFocused()
  const result = useRead<Acceptance[]>('account.acceptances', {}, active)
  return <Section title={t('Prihvaćeni uslovi')}>
    {result.isError ? <Retry error={result.error} reload={() => void result.refetch()} /> :
      result.isPending ? <ListLoading variant="messages" count={2} /> : result.data.length ? result.data.map((entry, index) =>
        <View key={entry.agreedAt + '-' + index}>
          {index > 0 && <Rule />}
          <View style={s.record}>
            <T>{formatDateTime(entry.agreedAt, markets[entry.market].timeZone, language)}</T>
            <T muted tone="detail">{marketName(entry.market, language)} · {languageNames[entry.language]}</T>
            <T muted tone="small">{t('Uslovi korišćenja')} · {entry.termsVersion}</T>
            <T muted tone="small">{t('Politika privatnosti')} · {entry.privacyVersion}</T>
            {entry.termsAccepted && entry.confirmedAdult && entry.privacyNotifiedAt && <>
              <T tone="small" muted>{t('Punoletstvo i uslovi potvrđeni. Obaveštenje o privatnosti je prikazano.')}</T>
              <View style={{flexDirection:'row',flexWrap:'wrap',columnGap:20}}>
                <LinkButton label={t('Uslovi korišćenja')} onPress={() => show({entry,kind:'terms'})} />
                <LinkButton label={t('Politika privatnosti')} onPress={() => show({entry,kind:'privacy'})} />
              </View>
            </>}
          </View>
        </View>) : <T muted style={s.record}>{t('Nema zapisa.')}</T>}
    <Document kind={selected?.kind ?? null} history={selected?.entry} onClose={() => show(undefined)} />
  </Section>
}

function AiPermissions() {
  const t=useT()
  const [open,show]=useState(false)
  const ai=useAiChoice(open)
  return <>
    <Row art="symbol" label={t('Dozvole za Google Gemini')} onPress={()=>show(true)} testID="open-ai-permissions"/>
    <Sheet title={t('Dozvole za Google Gemini')} visible={open} onClose={()=>show(false)} testID="ai-permissions">
      {!ai.ready ? <T>{t('Učitavanje')}</T> : ai.grants.length ? <>
        <T tone="detail">{t('Dozvole važe za ovaj nalog na ovom uređaju. Ako povučete dozvolu, pitaćemo vas pre sledećeg slanja.')}</T>
        {ai.isAllowed('voice') && <T tone="detail" muted>{t('Ako isključite pomoćnika, isključićete i diktiranje.')}</T>}
        {ai.grants.map(scope=><View key={scope}>
          <Rule/>
          <Touch quiet style={s.permission} disabled={ai.busy} onPress={()=>ai.revoke(scope)}
            accessibilityLabel={purpose(scope,t)+', '+t('Povucite dozvolu')} testID={'ai-revoke-'+scope}>
            <T style={s.permissionName}>{purpose(scope,t)}</T>
            <T tone="action" ink={color.green} style={s.permissionAction}>{t('Povucite dozvolu')}</T>
          </Touch>
        </View>)}
      </> : !ai.failed && <T accessibilityLiveRegion="polite">{t('Nema zapamćenih dozvola.')}</T>}
      <Notice text={ai.failed}/>
      {ai.failed && <LinkButton label={t('Pokušajte ponovo')} disabled={ai.busy} onPress={()=>void ai.retry()}/>}
    </Sheet>
  </>
}

export function PrivacyScreen() {
  const t = useT()
  const { account } = useAccount()
  return <Screen title={t('Privatnost i bezbednost')} wash onBack={back} testID="privacy">
    <Section title={t('Ko vidi vaše podatke')}>
      <View style={s.record}>
        <T tone="detail">{t('Vaša adresa e-pošte služi za pristup. Drugi korisnici mogu videti ime, sliku, objave i objavljene ocene. Tačnu oznaku na mapi vide samo izabrani izvršioci dok traje dogovor.')}</T>
        <LinkButton label={t('Pogledajte javni profil')} onPress={() => router.push('/osoba/' + account.userId)} />
      </View>
    </Section>
    <Group>
      <AiPermissions />
      <Rule />
      <MapPrivacy />
    </Group>
    <Group>
      <Row icon={ProhibitIcon} label={t('Blokirane osobe')} onPress={() => router.push('/podesavanja/blokirani')} />
      <Rule />
      <Row icon={DownloadSimpleIcon} label={t('Izvoz podataka')} onPress={() => router.push('/podesavanja/izvoz')} />
      <Rule />
      <Row icon={LifebuoyIcon} label={t('Privatnost i moja prava')} testID="privacy-request"
        onPress={() => router.push('/podrska?topic=PRIVACY')} />
      <Rule />
      <Row icon={TrashIcon} label={t('Brisanje naloga')} danger onPress={() => router.push('/podesavanja/brisanje')} />
    </Group>
    <Documents />
    <Acceptances />
  </Screen>
}

export function BlockedScreen() {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const focused = useIsFocused()
  const result = useRead<BlockedPerson[]>('account.blocked', {}, focused, 0)
  const action = useContactChange()
  const [selected, select] = useState<BlockedPerson>()
  async function unblock() {
    if (!selected) return
    if (await action.save('account.unblock', selected.id)) select(undefined)
  }
  return <Screen title={t('Blokirane osobe')} wash onBack={back} testID="blocked-people">
    {result.isError ? <Retry error={result.error} reload={() => void result.refetch()} /> :
      result.isPending ? <ListLoading variant="messages" count={2} /> : result.data.length ? <Group>
        {result.data.map((person, index) => <View key={person.id}>
          {index > 0 && <Rule />}
          <Row label={person.name || t('Korisnik')} detail={formatDateTime(person.since,
            markets[account.profile.market].timeZone, language)} onPress={() => select(person)} />
        </View>)}
      </Group> : <Empty title={t('Nema blokiranih osoba.')} />}
    <Sheet visible={!!selected} title={t('Odblokirajte osobu')}
      onClose={() => { if (!action.pending) { action.clear(); select(undefined) } }}>
      <T tone="card">{selected?.name || t('Korisnik')}</T>
      <T>{t('Uklanjate blokadu koju ste postavili.')}</T>
      <Notice text={explain(t, action.error)} />
      <Button label={t('Odblokirajte osobu')} onPress={unblock} loading={action.pending} testID="unblock-confirm" />
    </Sheet>
  </Screen>
}

export function AboutScreen() {
  const t = useT()
  const [url, setUrl] = useState<string>()
  const config = Constants.expoConfig
  const number = Platform.OS === 'android' ? config?.android?.versionCode : Platform.OS === 'ios' ? config?.ios?.buildNumber : undefined
  const source = config?.extra?.sourceRevision
  function follow(link: string) {
    setUrl(undefined)
    void Linking.openURL(link).catch(() => setUrl(link))
  }
  return <Screen title={t('O aplikaciji')} wash onBack={back} testID="about">
    <View style={s.logo}>
      <Logo width={155} />
      <T muted tone="small" style={{textAlign:'center'}} selectable>
        {t('Verzija')} · {config?.version}{number ? ` (${number})` : ''}{source ? ` · ${source}` : ''}
      </T>
    </View>
    <PlayNotice about />
    <Documents />
    <Group>
      <Row icon={LifebuoyIcon} label={t('Pomoć i podrška')} onPress={() => router.push('/podrska')} />
    </Group>
    <Section title={t('Izvori podataka')}>
      <Row icon={ArrowSquareOutIcon} label={placeAttribution.source} detail={t('Prilagođeni nazivi i položaji mesta')}
        onPress={() => follow(placeAttribution.url)} />
      <Row icon={ArrowSquareOutIcon} label={placeAttribution.license} onPress={() => follow(placeAttribution.licenseUrl)} />
      {!!url && <T selectable style={s.record}>{url}</T>}
    </Section>
  </Screen>
}

const s = StyleSheet.create({
  permission: { minHeight:50, flexDirection:'row', alignItems:'center', flexWrap:'wrap', gap:8, paddingTop:10 },
  permissionName: { flexGrow:1, flexShrink:1, maxWidth:'100%', minWidth:0 },
  permissionAction: { flexShrink:1, maxWidth:'100%', minWidth:0 },
  record: { paddingVertical: 13, gap: 5 },
  logo: { alignItems: 'center', gap: 12, paddingVertical: 20 },
})
