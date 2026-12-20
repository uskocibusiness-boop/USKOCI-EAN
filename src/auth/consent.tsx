import { useState } from 'react'
import { View } from 'react-native'
import { CheckCircleIcon, TranslateIcon, GlobeHemisphereEastIcon } from 'phosphor-react-native'
import { languages, languageNames, marketName, type Language } from '@/region'
import { useLocale } from '@/i18n'
import type { MarketPolicy } from '@/data/models'
import { Button, Check, Field, LinkButton, Notice, Row, T } from '@/ui/controls'
import { Loading, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { availableLanguages, currentRef, localTrial, noticeProof, sameProof,
  type ConsentValue, type DocumentRef } from './document-policy'
import { useDocumentPreview, useDocuments } from './document-service'
import { extraPages, previewHeading, previewMarket, type DocumentKind } from './document-preview'
export type { ConsentValue } from './document-policy'

export function LanguageSheet({ visible, onClose, onSelect }: {
  visible: boolean; onClose: () => void; onSelect?: (next: Language) => void
}) {
  const { t, language, setLanguage } = useLocale()
  return <Sheet visible={visible} onClose={onClose} title={t('Jezik aplikacije')}>
    <View>{languages.map(item => <Row key={item} label={languageNames[item]}
      trailing={item === language ? <CheckCircleIcon size={24} weight="fill" color={color.green} /> : undefined}
      onPress={() => { (onSelect ?? setLanguage)(item); onClose() }} />)}</View>
  </Sheet>
}

export function PreviewLinks({market,show}:{
  market?:MarketPolicy; show:(kind:DocumentKind)=>void
}) {
  const {t}=useLocale()
  const [expanded,toggle]=useState(false)
  const preview=useDocumentPreview(market)
  if (!previewMarket(market) || preview.isError || !preview.data) return null
  if (!expanded) return <LinkButton testID="trial-documents" label={t('Prikažite još')}
    onPress={()=>toggle(true)}/>
  const pages=preview.data.pages
  return <View>{extraPages.map(key=><Row key={key} testID={'trial-'+key}
    label={pages[key].title} onPress={()=>show(key)}/>)}</View>
}

export function Document({ kind, market, onClose, history }: {
  kind: DocumentKind | null; market?: MarketPolicy; onClose: () => void; history?: DocumentRef
}) {
  const {t,language} = useLocale()
  const terms = kind === 'terms'
  const [alternate,choose] = useState<Language>()
  const ref = kind ? history ?? currentRef(market,language) ??
    (alternate && currentRef(market,alternate)) : undefined
  const docs = useDocuments(ref,!!history)
  const preview=useDocumentPreview(kind && !history?market:undefined)
  const page=kind && !preview.isError?preview.data?.pages[kind]:undefined
  const version = terms ? (history ?? market)?.termsVersion : (history ?? market)?.privacyVersion
  const close = () => { choose(undefined); onClose() }
  return <Sheet visible={!!kind} onClose={close} testID={kind?'document-'+kind:undefined}
    title={page?.title ?? (terms?t('Uslovi korišćenja'):t('Politika privatnosti'))}
    footer={<Button label={t('Zatvorite')} variant="secondary" onPress={close} />}>
    {!history && previewMarket(market) ? preview.isPending && !preview.isPaused ? <Loading/> :
      page && preview.data ? <>
        <T tone="label" ink={color.amber}>{'NACRT ZA PROBU · '+preview.data.edition}</T>
        {page.paragraphs.map((text,i)=>previewHeading(text)?
          <T tone="card" key={i} accessibilityRole="header" style={{marginTop:8}}>{text}</T> :
          <T key={i} selectable>{text}</T>)}
      </> : <>
        <Notice kind="warning" text={t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')}/>
        <LinkButton label={t('Pokušajte ponovo')} onPress={()=>void preview.refetch()}/>
      </> : !history && localTrial(market) ? <>
      <T tone="label" ink={color.green}>{t('Lokalna proba')} · {version}</T>
      <T>{t('Koristite izmišljene podatke i probne adrese e-pošte. Ovde nema pravih poslova ni isplata.')}</T>
      {terms ? <>
        <T tone="action">{t('Dogovor između ljudi')}</T>
        <T>{t('Za korišćenje je potrebno najmanje 18 godina. U istom nalogu možete tražiti i nuditi pomoć. Pre izbora proverite opis, iznos, broj ljudi, mesto i vreme.')}</T>
        <T>{t('Poštujte prihvaćene uslove i privatnost drugih. Zabranjeni su prevare, nezakonite usluge, pretnje i uznemiravanje. Problem možete prijaviti podršci.')}</T>
      </> : <>
        <T tone="action">{t('Ko vidi vaše podatke')}</T>
        <T>{t('Vaša adresa e-pošte služi za pristup. Drugi korisnici mogu videti ime, sliku, objave i objavljene ocene. Tačnu lokaciju dobijaju samo izabrani izvršioci dok traje dogovor.')}</T>
        <T>{t('Probni nalozi i sadržaj čuvaju se na lokalnom serveru do uklanjanja. Administrator probnog okruženja ima pristup podacima. Za prikaz mape uređaj preuzima delove karte sa interneta.')}</T>
      </>}
    </> : !ref && availableLanguages(market).length ? <>
      <T>{t('Izaberite jezik dostupnih dokumenata.')}</T>
      {availableLanguages(market).map(item => <LinkButton key={item} label={languageNames[item]}
        onPress={() => choose(item)} />)}
    </> : ref && docs.isPending && !docs.isPaused ? <Loading /> :
      ref && docs.data && !docs.isError ? <>
        <T tone="label" ink={color.green}>{marketName(ref.market,language)} · {languageNames[ref.language]} · {version}</T>
        <T selectable>{terms ? docs.data.terms : docs.data.privacy}</T>
      </> : <>
        <Notice kind="warning" text={t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')} />
        {ref && <LinkButton label={t('Pokušajte ponovo')} onPress={() => void docs.refetch()} />}
      </>}
  </Sheet>
}

export const emptyConsent: ConsentValue = { name: '', market: 'RS', adult: false, agreed: false }

export function Consent({ value, onChange, markets, fixed, identityOnly = false, locked = false }: {
  value: ConsentValue; onChange: (value: ConsentValue) => void; markets: MarketPolicy[]; fixed?: boolean; identityOnly?: boolean
  locked?: boolean
}) {
  const { t, language, setLanguage } = useLocale()
  const [doc, show] = useState<DocumentKind | null>(null)
  const [picker, pick] = useState<'language' | 'market' | null>(null)
  const selected = markets.find(it => it.id === value.market)
  const ref = identityOnly ? undefined : currentRef(selected,language)
  const docs = useDocuments(ref)
  const proof = docs.isError ? undefined : noticeProof(ref,docs.data)
  const trial = localTrial(selected)
  const preview=useDocumentPreview(identityOnly?undefined:selected)
  const ready = trial || sameProof(value.proof,proof)
  const selectLanguage = (next: Language) => {
    if (locked || next === language) return
    if (!trial) onChange({ ...value,agreed:false,proof:undefined })
    setLanguage(next)
  }
  if (identityOnly) return <>
    <Field label={t('Ime za prikaz')} value={value.name} testID="display-name" maxLength={60} autoComplete="nickname"
      hint={t('Ovako vas vide drugi korisnici.')} editable={!fixed && !locked}
      onChangeText={name => onChange({ ...value, name })} />
    <View>
      <Row icon={GlobeHemisphereEastIcon} label={t('Zemlja naloga')}
        detail={marketName(value.market, language)} onPress={fixed || locked ? undefined : () => pick('market')} />
      <Row icon={TranslateIcon} label={t('Jezik aplikacije')} detail={languageNames[language]}
        onPress={locked ? undefined : () => pick('language')} />
    </View>
    <LanguageSheet visible={picker === 'language'} onClose={() => pick(null)} onSelect={selectLanguage} />
    <Sheet title={t('Zemlja naloga')} visible={picker === 'market'} onClose={() => pick(null)}>
      <View>{markets.map(item => <Row key={item.id} label={marketName(item.id, language)} detail={item.currency}
        trailing={item.id === value.market ? <CheckCircleIcon size={24} color={color.green} weight="fill" /> : undefined}
        onPress={() => {
          if (item.id !== value.market) onChange({ ...value, market:item.id, agreed:false,proof:undefined })
          pick(null)
        }} />)}</View>
    </Sheet>
  </>
  return <View style={{ gap: 3 }}>
    {!selected && <Notice kind="warning" text={t('Izaberite dostupnu zemlju naloga.')} />}
    {previewMarket(selected) && <View testID="trial-notice" style={{paddingVertical:7}}>
      {preview.data && !preview.isError ? <T tone="detail" muted>{preview.data.notice}</T> :
        <T tone="detail" muted>{t('Koristite izmišljene podatke i probne adrese e-pošte. Ovde nema pravih poslova ni isplata.')}</T>}
    </View>}
    {selected && !trial && (ref && docs.isPending && !docs.isPaused ? <Loading /> :
      proof && docs.data ? <View key={[proof.market,proof.language,proof.termsVersion,proof.privacyVersion,
        proof.termsHash,proof.privacyHash].join('/')}
        testID="privacy-notice" style={{gap:4,paddingVertical:8}}
        onLayout={() => {
          if (!sameProof(value.proof,proof)) onChange({ ...value,agreed:false,proof })
        }}>
        <T tone="action">{t('Politika privatnosti')} · {proof.privacyVersion}</T>
        <T tone="detail">{docs.data.notice}</T>
      </View> : <>
        {ref || !availableLanguages(selected).length ? <>
          <Notice kind="warning" text={t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')} />
          {ref && <LinkButton label={t('Pokušajte ponovo')} onPress={() => void docs.refetch()} />}
        </> : <>
          <T tone="detail">{t('Izaberite jezik dostupnih dokumenata.')}</T>
          {availableLanguages(selected).map(item => <LinkButton key={item} label={languageNames[item]}
            onPress={() => selectLanguage(item)} />)}
        </>}
      </>)}
    <Check label={t('Imam najmanje 18 godina.')} testID="confirm-adult" checked={value.adult} disabled={locked}
      onChange={adult => onChange({ ...value, adult })} />
    <Check label={t('Prihvatam uslove korišćenja.')} testID="confirm-terms" checked={ready && value.agreed}
      disabled={locked || !ready}
      onChange={agreed => onChange({ ...value, agreed })} />
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 22 }}>
      <LinkButton testID="open-terms" textStyle={{ fontSize: 14 }} label={proof ? t('Uslovi korišćenja') + ' · ' + proof.termsVersion :
        t('Uslovi korišćenja')} onPress={() => show('terms')} />
      <LinkButton testID="open-privacy" textStyle={{ fontSize: 14 }} label={t('Politika privatnosti')} onPress={() => show('privacy')} />
    </View>
    {previewMarket(selected) && <PreviewLinks market={selected} show={show}/>}
    <Document kind={doc} onClose={() => show(null)} market={selected} />
  </View>
}
