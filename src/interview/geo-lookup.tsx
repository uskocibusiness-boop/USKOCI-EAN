import { useEffect, useMemo, useRef, useState } from 'react'
import { Keyboard, Linking, ScrollView, StyleSheet, View } from 'react-native'
import { ArrowSquareOutIcon, MagnifyingGlassIcon } from 'phosphor-react-native'
import { invoke } from '@/data/edge'
import { explain } from '@/data/errors'
import { useLocale, type Translator } from '@/i18n'
import type { MarketCode } from '@/region'
import { Button, Field, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Sheet } from '@/ui/page'
import { color } from '@/ui/theme'
import {
  choicesFor, localLabel, matchReading, pinTitle, type GeoCandidate, type GeoReading, type LocalChoice, type PinChoice,
} from './geo'

export function GeoCredit({compact=false}:{compact?:boolean}) {
  const [failed,fail] = useState(false)
  const link = 'https://locationiq.com'
  return <Touch accessibilityRole="link" onPress={() => { void Linking.openURL(link).catch(() => fail(true)) }}
    style={[s.credit,compact && {minHeight:36}]} accessibilityLabel="Search by LocationIQ.com">
    <T tone="label" ink={color.green} style={{textDecorationLine:'underline'}}>
      {failed ? link : 'Search by LocationIQ.com'}
    </T>
    <ArrowSquareOutIcon size={15} color={color.green} />
  </Touch>
}

export function errorText(error: unknown,t: Translator) {
  const code = error && typeof error === 'object' && 'code' in error ? error.code : null
  switch (code) {
    case 'GEO_UNRESOLVED': return t('Nismo našli mesto. Dodajte grad ili pomerite pin.')
    case 'RATE_LIMITED': return t('Sačekajte malo pa pokušajte ponovo.')
    case 'INVALID_INPUT':
    case 'SESSION_EXPIRED':
    case 'MARKET_CLOSED': return explain(t,error)
    default: return t('Provera trenutno nije dostupna. Izaberite mesto ručno ili pokušajte kasnije.')
  }
}

type PromptProps = { onClose: () => void } & (
  { mode: 'SEARCH'; text: string; onFound: (items: GeoCandidate[]) => void } |
  { mode: 'REVERSE'; choice: PinChoice; market: MarketCode; more?: boolean; onVerified: (next: PinChoice) => void;
    onManual: () => void; onSave: () => void }
)

/** Mounted only after a person requests a lookup. The explicit send action
 * is the only path to the provider. Dismissal invalidates late responses. */
export function GeoPrompt(props: PromptProps) {
  const { t,language } = useLocale()
  const [busy,working] = useState(false)
  const [error,report] = useState<string>()
  const active = useRef(false)
  const choice = props.mode === 'REVERSE' ? props.choice : null
  const reviewed = !!choice?.receipt
  useEffect(() => () => { active.current = false },[])
  const close = () => { active.current = false; props.onClose() }
  async function send() {
    if (active.current || reviewed) return
    active.current = true
    working(true)
    report(undefined)
    try {
      if (props.mode === 'SEARCH') {
        const {candidates} = await invoke<{candidates:GeoCandidate[]}>('geo',{
          mode:'SEARCH',confirm:true,text:props.text,
        })
        if (active.current) props.onFound(candidates)
      } else {
        const { latitude,longitude } = props.choice.pin
        const reading = await invoke<GeoReading>('geo',{ mode:'REVERSE',confirm:true,latitude,longitude,inline:true })
        if (!active.current) return
        const verified = matchReading(props.choice,props.market,reading)
        if (verified) props.onVerified(verified)
        else report(t('Nismo našli mesto. Dodajte grad ili pomerite pin.'))
      }
    } catch (error) {
      if (active.current) report(errorText(error,t))
    } finally {
      if (active.current) working(false)
      active.current = false
    }
  }
  return <Sheet visible unmountOnClose={!busy} testID="geo-consent" onClose={close}
    title={props.mode === 'SEARCH' ? t('Pretražite adrese') : reviewed ? t('Potvrdite mesto') : t('Proverite naziv mesta')}>
    {props.mode === 'SEARCH' ? <>
      <T>{props.text}</T>
      <T tone="detail" muted>{t('Servisu LocationIQ šaljemo samo ovaj tekst.')}</T>
    </> : reviewed ? <>
      <T tone="card" accessibilityLiveRegion="polite" testID="geo-locality">{pinTitle(props.choice,language)}</T>
      <T>{props.choice.privateLabel}</T>
      <T tone="detail" muted>{t('Tačnu lokaciju vide samo izabrani izvršioci dok dogovor traje.')}</T>
    </> : <>
      <T tone="detail">{t('Za proveru naziva servisu LocationIQ šaljemo samo koordinate pina.')}</T>
      <T tone="detail" muted>{props.choice.pin.latitude.toFixed(6)}, {props.choice.pin.longitude.toFixed(6)}</T>
    </>}
    <Notice text={error} />
    {props.mode === 'REVERSE' && reviewed ?
      <Button testID="save-verified-pin" label={props.more ? t('Potvrdite i nastavite') : t('Potvrdite mesto')}
        onPress={props.onSave} /> :
      <Button testID={props.mode === 'SEARCH' ? 'send-address' : 'send-pin'} loading={busy}
        label={props.mode === 'SEARCH' ? t('Pošaljite upit') : t('Pošaljite pin na proveru')}
        onPress={() => void send()} />}
    {props.mode === 'REVERSE' &&
      <LinkButton testID="local-pin" disabled={busy} style={s.center}
        label={reviewed ? t('Pomerite pin') : props.choice.place ? t('Potvrdite bez provere') : t('Izaberite grad ručno')}
        onPress={reviewed ? close : props.onManual} />}
    <GeoCredit />
  </Sheet>
}

export function GeoSearch({ initial,market,manual,assign,onLocal,onCandidate }: {
  initial: string; market: MarketCode; manual: boolean; assign: boolean
  onLocal: (item: LocalChoice) => void; onCandidate: (item: GeoCandidate) => void
}) {
  const { t,language } = useLocale()
  const [text,setText] = useState(initial)
  const [query,ask] = useState<string>()
  const [items,setItems] = useState<GeoCandidate[]>([])
  const local = useMemo(() => choicesFor(text,market,assign),[text,market,assign])
  const available = !manual && text.trim().length >= 3 && !items.length
  const begin = () => {
    Keyboard.dismiss()
    if (available) ask(text.trim())
  }
  return <View style={s.body}>
    <Field testID="find-place" label={manual ? t('Grad ili opština') : t('Grad, naselje, ulica ili objekat')}
      value={text} autoFocus maxLength={200} autoCorrect={false} autoComplete="off"
      returnKeyType={manual ? 'done' : 'search'} onSubmitEditing={begin}
      onChangeText={value => {setText(value);setItems([])}}
      suffix={<MagnifyingGlassIcon color={color.secondary} style={{marginRight:13}} size={22} />} />
    <ScrollView key={items.length ? 'results' : 'nearby'} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      contentContainerStyle={{paddingBottom:12}}>
      {assign && <T tone="detail" muted>{t('Pin će ostati na izabranom mestu.')}</T>}
      {available && <View style={{gap:8,paddingVertical:8}}>
        <T tone="detail" muted>{t('Za preciznije rezultate dodajte grad.')}</T>
        <Button testID="search-address" variant="soft" label={t('Pretražite adrese')} onPress={begin} />
      </View>}
      {items.length > 0 && <>
        <T tone="card" accessibilityLiveRegion="polite">{t('Izaberite rezultat')}</T>
        <GeoCredit />
        {items.map((item,i) => <Row key={i} testID={'address-'+i} label={item.label} art="pin"
          detail={items.some(other => other !== item && item.label === other.label)
            ? item.latitude.toFixed(5)+', '+item.longitude.toFixed(5) : undefined}
          onPress={() => onCandidate(item)} />)}
      </>}
      {!manual && !!local.length && <T tone="label" muted style={{paddingTop:12}}>{t('Bez slanja servisu LocationIQ')}</T>}
      {local.map(item => <Row key={item.district?.label ?? item.place.id} label={localLabel(item,language)}
        art="pin" testID={'pick-' + (item.district?.label ?? item.place.id)} onPress={() => onLocal(item)} />)}
      {!local.length && !items.length && <T muted>{t('Ako nema vašeg naselja, izaberite najbliže mesto i postavite pin.')}</T>}
      {local.length > 0 && <T tone="small" muted style={{paddingVertical:18}}>GeoNames · CC BY 4.0</T>}
    </ScrollView>
    {query && <GeoPrompt mode="SEARCH" text={query} onClose={() => ask(undefined)}
      onFound={values => {setItems(values);ask(undefined)}} />}
  </View>
}

const s = StyleSheet.create({
  body:{flex:1,paddingHorizontal:18,gap:10,paddingTop:8},
  center:{alignSelf:'center'},
  credit:{minHeight:46,alignSelf:'center',alignItems:'center',justifyContent:'center',flexDirection:'row',gap:5},
})
