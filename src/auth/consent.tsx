import { useEffect, useState, type Dispatch, type SetStateAction } from 'react'
import { Linking, StyleSheet, Text, View } from 'react-native'
import { documentParts } from './document-links'
import { CheckCircleIcon, TranslateIcon, GlobeHemisphereEastIcon } from '@/ui/icons'
import { languages, languageNames, marketName, type Language } from '@/region'
import { useLocale } from '@/i18n'
import type { MarketPolicy } from '@/data/models'
import { Button, Check, Field, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Loading, Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import { availableLanguages, clearChoice, currentRef, localTrial, noticeProof, sameProof,
  type ConsentValue, type DocumentRef } from './document-policy'
import { useDocumentPreview, useDocuments, type useConsentDocuments } from './document-service'
import { previewHeading, previewLanguage, previewMarket, type DocumentKind } from './document-preview'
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

export type EntryDocument = 'terms' | 'privacy'

export function DocumentLinks({show,disabled,version}:{
  show:(kind:EntryDocument)=>void; disabled?:boolean; version?:string
}) {
  const {t}=useLocale()
  return <View style={s.links}>
    <Touch quiet testID="open-terms" accessibilityRole="link" disabled={disabled}
      style={s.document} onPress={()=>show('terms')}>
      <T tone="small" ink={color.green} style={s.underlined}>{t('Uslovi korišćenja')}{version ? ' · '+version : ''}</T>
    </Touch>
    <Touch quiet testID="open-privacy" accessibilityRole="link" disabled={disabled}
      style={s.document} onPress={()=>show('privacy')}>
      <T tone="small" ink={color.green} style={s.underlined}>{t('Politika privatnosti')}</T>
    </Touch>
  </View>
}

function DocumentLine({text,detail=false}:{text:string;detail?:boolean}) {
  const {t}=useLocale()
  const [failed,setFailed]=useState(false)
  const parts=documentParts(text)
  function follow(url:string) {
    setFailed(false)
    void Linking.openURL(url).catch(()=>setFailed(true))
  }
  return <>
    <T tone={detail?'detail':'body'} selectable style={s.readingText}>
      {parts.map(({text:label,url},index)=>url ?
        <Text key={index} accessibilityRole="link" style={s.contact} onPress={()=>follow(url)}>{label}</Text>
        : label)}
    </T>
    {failed && <T accessibilityRole="alert" tone="small" muted>
      {t('Nije moguće otvoriti vezu. Možete da kopirate adresu.')}
    </T>}
  </>
}

// Keep the same heading hierarchy and label/value pairs when an approved
// edition replaces the preview. Render plain selectable text, never HTML.
function DocumentBody({paragraphs}:{paragraphs:string[]}) {
  return <View style={s.reading}>{paragraphs.map((text,i)=>{
    if (previewHeading(text)) return <T tone="card" key={i} accessibilityRole="header"
      style={[s.heading,i===0 && {marginTop:0}]}>{text}</T>
    const row=text.split('\n')
    if (row.length===2 && paragraphs[i+1]?.includes('\n') && !paragraphs[i-1]?.includes('\n')) {
      return <T selectable key={i} tone="label" ink={color.green} accessibilityRole="header">{row.join(' · ')}</T>
    }
    if (row.length===2 && row[0] && row[1] && row[0].length<=155) return <View key={i} style={s.dataRow}>
      <T tone="action" selectable>{row[0]}</T>
      <DocumentLine text={row[1]} detail/>
    </View>
    return <DocumentLine key={i} text={text}/>
  })}</View>
}

export function Document({ kind, market, onClose, history, loadingMarket, retryMarket }: {
  kind: DocumentKind | null; market?: MarketPolicy; onClose: () => void; history?: DocumentRef
  loadingMarket?:boolean; retryMarket?:()=>void
}) {
  const {t,language} = useLocale()
  const terms = kind === 'terms'
  const [alternate,choose] = useState<Language>()
  const ref = kind ? history ?? currentRef(market,language) ??
    (alternate && currentRef(market,alternate)) : undefined
  const docs = useDocuments(ref,!!history)
  const preview=useDocumentPreview(kind && !history?market:undefined)
  const page=kind && !history && previewMarket(market) && !preview.isError && !preview.isPaused &&
    preview.data?.language===previewLanguage(language) ? preview.data.pages[kind] : undefined
  const version = terms ? (history ?? market)?.termsVersion : (history ?? market)?.privacyVersion
  const close = () => { choose(undefined); onClose() }
  return <Sheet visible={!!kind} onClose={close} testID={kind?'document-'+kind:undefined}
    title={page?.title ?? (terms?t('Uslovi korišćenja'):t('Politika privatnosti'))}
    footer={<Button label={t('Zatvorite')} variant="secondary" onPress={close} />}>
    {loadingMarket ? <Loading/> : !history && previewMarket(market) ? preview.isPending && !preview.isPaused ? <Loading/> :
      page && preview.data ? <>
        <T tone="small" ink={color.amber}>{preview.data.label} · {languageNames[preview.data.language]}</T>
        <DocumentBody paragraphs={page.paragraphs}/>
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
      ref && docs.data && !docs.isError && !docs.isPaused && noticeProof(ref,docs.data) ? <>
        <T tone="label" ink={color.green}>{marketName(ref.market,language)} · {languageNames[ref.language]} · {version}</T>
        <DocumentBody paragraphs={(terms ? docs.data.terms : docs.data.privacy).split(/\r?\n\r?\n/)} />
      </> : <>
        <Notice kind="warning" text={t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')} />
        {ref && <LinkButton label={t('Pokušajte ponovo')} onPress={() => void docs.refetch()} />}
        {!ref && retryMarket && <LinkButton label={t('Pokušajte ponovo')} onPress={retryMarket} />}
      </>}
  </Sheet>
}

export const emptyConsent: ConsentValue = { name: '', market: 'RS', adult: false, agreed: false }

type ConsentProps = {
  value: ConsentValue; onChange: Dispatch<SetStateAction<ConsentValue>>; markets: MarketPolicy[]; fixed?: boolean
  locked?: boolean
} & ({identityOnly:true; documents?:never} | {identityOnly?:false; documents:ReturnType<typeof useConsentDocuments>})

export function Consent({ value, onChange, markets, fixed, identityOnly, documents, locked = false }:ConsentProps) {
  const { t, language, setLanguage } = useLocale()
  const [doc, show] = useState<EntryDocument | null>(null)
  const [picker, pick] = useState<'language' | 'market' | null>(null)
  const selected = markets.find(it => it.id === value.market)
  const reset=documents?.reset
  useEffect(()=>{
    if (reset) onChange(current=>current===value?clearChoice(current):current)
  },[reset,onChange,value])
  const selectLanguage = (next: Language) => {
    if (locked || next === language) return
    onChange(clearChoice(value))
    setLanguage(next)
  }
  if (identityOnly) return <>
    <Field label={t('Ime za prikaz')} value={value.name} testID="display-name" maxLength={60} autoComplete="nickname"
      hint={t('Ovako vas vide drugi korisnici.')} editable={!fixed && !locked}
      onChangeText={name => onChange({ ...value, name })} />
    <View style={s.locale}>
      <Touch quiet style={s.option} disabled={fixed || locked}
        accessibilityLabel={t('Zemlja naloga') + ', ' + marketName(value.market,language)} onPress={() => pick('market')}>
        <GlobeHemisphereEastIcon size={19} color={color.secondary}/>
        <T tone="detail" style={{flexShrink:1}} muted>{marketName(value.market,language)}</T>
      </Touch>
      <Touch quiet style={s.option} disabled={locked}
        accessibilityLabel={t('Jezik aplikacije') + ', ' + languageNames[language]} onPress={() => pick('language')}>
        <TranslateIcon size={19} color={color.secondary}/>
        <T tone="detail" style={{flexShrink:1}} muted>{languageNames[language]}</T>
      </Touch>
    </View>
    <LanguageSheet visible={picker === 'language'} onClose={() => pick(null)} onSelect={selectLanguage} />
    <Sheet title={t('Zemlja naloga')} visible={picker === 'market'} onClose={() => pick(null)}>
      <View>{markets.map(item => <Row key={item.id} label={marketName(item.id, language)} detail={item.currency}
        trailing={item.id === value.market ? <CheckCircleIcon size={24} color={color.green} weight="fill" /> : undefined}
        onPress={() => {
          if (item.id !== value.market) onChange({ ...clearChoice(value),market:item.id })
          pick(null)
        }} />)}</View>
    </Sheet>
  </>
  const {ref,docs,proof,preview,draft,ready,agreed,previewKey}=documents
  const trial=localTrial(selected)
  return <View>
    {!selected && <Notice kind="warning" text={t('Izaberite dostupnu zemlju naloga.')} />}
    {previewMarket(selected) && <View testID="trial-notice" style={{paddingVertical:4}}>
      {draft ? <T tone="small" muted>{draft.notice}</T> :
        preview.isPending && !preview.isPaused ? <Loading/> : <>
          <Notice kind="warning" text={t('Dokument trenutno nije dostupan. Pokušajte ponovo kasnije.')}/>
          <LinkButton label={t('Pokušajte ponovo')} onPress={()=>void preview.refetch()}/>
        </>}
    </View>}
    {selected && !trial && (ref && docs.isPending && !docs.isPaused ? <Loading /> :
      proof && docs.data ? <View key={[proof.market,proof.language,proof.termsVersion,proof.privacyVersion,
        proof.termsHash,proof.privacyHash].join('/')}
        testID="privacy-notice" style={{gap:4,paddingVertical:8}}
        onLayout={() => {
          if (!sameProof(value.proof,proof)) onChange(current=>
            current.market===proof.market && (!current.proof || current.proof===value.proof)
              ? { ...clearChoice(current),proof } : current)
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
    <Check label={t('Prihvatam uslove korišćenja.')} testID="confirm-terms" checked={agreed}
      disabled={locked || !ready}
      onChange={next => onChange({ ...value,agreed:next,previewKey:next?previewKey:undefined })} />
    <DocumentLinks show={show} disabled={locked} version={proof?.termsVersion}/>
    <Document kind={doc} onClose={() => show(null)} market={selected} />
  </View>
}

const s = StyleSheet.create({
  contact:{ color:color.green,textDecorationLine:'underline' },
  reading:{ gap:14,paddingBottom:12 },
  readingText:{ lineHeight:25 },
  heading:{ marginTop:12 },
  dataRow:{ gap:4,paddingTop:11,borderTopWidth:StyleSheet.hairlineWidth,borderTopColor:color.line },
  links:{ flexDirection:'row',flexWrap:'wrap',alignItems:'center',justifyContent:'center',columnGap:14 },
  document:{ minHeight:44,justifyContent:'center',maxWidth:'100%',paddingHorizontal:3 },
  underlined:{ textAlign:'center',textDecorationLine:'underline' },
  locale:{ flexDirection:'row',flexWrap:'wrap',columnGap:22,alignItems:'center' },
  option:{ maxWidth:'100%',minHeight:44,alignItems:'center',flexDirection:'row',gap:6 },
})
