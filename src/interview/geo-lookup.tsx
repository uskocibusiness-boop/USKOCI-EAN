import { useEffect, useMemo, useRef, useState } from 'react'
import { AppState, Keyboard, Linking, ScrollView, StyleSheet, View } from 'react-native'
import { ArrowSquareOutIcon, MagnifyingGlassIcon } from '@/ui/icons'
import { mapLookups } from './map-suggestions'
import { invoke } from '@/data/edge'
import { explain } from '@/data/errors'
import { useLocale, type Translator } from '@/i18n'
import type { MarketCode } from '@/region'
import type { MapCommand } from '@/map'
import { settlementCenters, type Settlement } from './pick-area'
import { Button, Field, Notice, Row, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import {
  choicesFor, localLabel, areaView, matchReading, searchPin, type GeoCandidate, type GeoReading, type LocalChoice, type PinChoice,
} from './geo'

export function GeoCredit({compact=false}:{compact?:boolean}) {
  const [failed,fail] = useState(false)
  const link = 'https://locationiq.com'
  return <Touch accessibilityRole="link" onPress={() => { void Linking.openURL(link).catch(() => fail(true)) }}
    style={[s.credit,compact && {minHeight:36}]} accessibilityLabel="Search by LocationIQ.com">
    <T tone="label" ink={color.green} style={{textDecorationLine:'underline',flexShrink:1}}>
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

export type Centers=ReturnType<typeof settlementCenters>
export function useCenters(allowed:boolean,draftId:string) {
  return useMemo(()=>allowed ? settlementCenters(text=>
    invoke<{candidates:GeoCandidate[]}>('geo',{mode:'SEARCH',text,confirm:true})) : undefined,[allowed,draftId])
}

/** The optional search is for an official settlement missing coordinates.
 * It only adjusts a fresh viewport. A gesture or dismissal always wins. */
export function useTownView(choice:PinChoice|null,centers:Centers|undefined,
  apply:(point:PinChoice)=>void,fly:(command:MapCommand)=>void) {
  const [used,credit]=useState(false)
  useEffect(()=>{
    if (!centers || !choice?.settlement || choice.provided || choice.zoom>=10 ||
      AppState.currentState!=='active') return
    let current=true
    credit(true)
    void centers(choice.settlement).then(center=>{
      if (!current || !center || AppState.currentState!=='active') return
      apply({...choice,pin:center,zoom:13})
      fly({key:Date.now(),center,zoom:13})
    })
    return ()=>{current=false}
  },[choice,centers,apply,fly])
  return used || (!!choice?.settlement && choice.zoom>=10)
}

/** Call only on a new, deliberate gesture. The inline and expanded map
 * share the same account preference and discard stale reverse results. */
export function usePinLabel(enabled:boolean,market:MarketCode,apply:(point:PinChoice)=>void) {
  const {t}=useLocale()
  const requests=useRef(mapLookups())
  const [busy,working]=useState(false)
  const [problem,report]=useState<string>()
  const [used,credit]=useState(false)
  const allowed=useRef(enabled)
  allowed.current=enabled
  const available=()=>allowed.current && AppState.currentState==='active'
  const stop=()=>{
    requests.current.cancel()
    working(false)
  }
  useEffect(()=>{
    const current=requests.current
    const listener=AppState.addEventListener('change',s=>{if (s!=='active') stop()})
    return ()=>{current.cancel();listener.remove()}
  },[])
  useEffect(()=>{if (!enabled) stop()},[enabled])
  const resolve=(choice:PinChoice)=>{
    stop()
    report(undefined)
    if (!available() || !choice.provided || choice.receipt) return
    const {latitude,longitude}=choice.pin
    working(true)
    requests.current.schedule(choice.pin,async()=>{
      if (!available()) return
      credit(true)
      return invoke<GeoReading>('geo',{mode:'REVERSE',confirm:true,inline:true,latitude,longitude})
    },reading=>{
      working(false)
      if (!reading || !available()) return
      const result=matchReading(choice,market,reading)
      if (result) apply(result)
      else report(t('Nismo našli mesto. Dodajte grad ili pomerite pin.'))
    },e=>{working(false);report(errorText(e,t))},480)
  }
  return {resolve,stop,busy,problem,report,used}
}

/** Optional direct address correction. The interview itself uses Gemini's
 * question for ambiguity. Never expose provider coordinates or pick a random hit. */
export function GeoSearch({ initial,market,manual,assign,suggested,onLocal,onCandidate }: {
  initial: string; market: MarketCode; manual: boolean; assign: boolean; suggested?: Settlement
  onLocal: (item: LocalChoice) => void; onCandidate: (item: PinChoice) => void
}) {
  const { t,language } = useLocale()
  const [text,setText] = useState(initial)
  const [busy,working] = useState(false)
  const [error,report] = useState<string>()
  const serial=useRef(0)
  const running=useRef(false)
  const local = useMemo(() => {
    // After dragging, offer the previous registered settlement and its
    // broader city as two explicit choices. Neither recenters the pin.
    if (assign && !text.trim() && suggested?.place?.market===market)
      return [{place:suggested.place,settlement:suggested},{place:suggested.place}] as LocalChoice[]
    return choicesFor(text,market,assign)
  },[text,market,assign,suggested])
  const available = !manual && text.trim().length >= 3
  useEffect(()=>()=>{
    serial.current++
  },[])
  const begin = async () => {
    Keyboard.dismiss()
    if (!available || running.current || AppState.currentState!=='active') return
    const ticket=++serial.current
    running.current=true
    working(true)
    report(undefined)
    try {
      const found=await invoke<{candidates:GeoCandidate[];areaOnly?:boolean;verified?:GeoReading}>('geo',{
        mode:'SEARCH',confirm:true,inline:true,text:text.trim(),
      })
      if (ticket!==serial.current || AppState.currentState!=='active') return
      const only=found.candidates.length===1 ? found.candidates[0] : undefined
      if (!only) {
        report(t('Za preciznije rezultate dodajte grad.'))
        return
      }
      if (found.areaOnly) return onCandidate(areaView(only))
      const point=searchPin(only)
      const verified=found.verified && matchReading(point,market,found.verified)
      if (verified) onCandidate(verified)
      else report(t('Nismo našli mesto. Dodajte grad ili pomerite pin.'))
    } catch (error) {
      if (ticket===serial.current) report(errorText(error,t))
    } finally {
      if (ticket===serial.current) {running.current=false;working(false)}
    }
  }
  return <View style={s.body}>
    <Field testID="find-place" label={manual ? t('Grad ili opština') : t('Grad, naselje, ulica ili objekat')}
      value={text} autoFocus={!suggested} maxLength={200} autoCorrect={false} autoComplete="off"
      returnKeyType={manual ? 'done' : 'search'} onSubmitEditing={()=>void begin()}
      onChangeText={value=>{serial.current++;running.current=false;working(false);report(undefined);setText(value)}}
      suffix={<MagnifyingGlassIcon color={color.secondary} style={{marginRight:13}} size={22} />} />
    <ScrollView keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" contentContainerStyle={{paddingBottom:12}}>
      {assign && <T tone="detail" muted>{t('Pin će ostati na izabranom mestu.')}</T>}
      {available && <View style={{gap:8,paddingVertical:8}}>
        <T tone="small" muted>{t('Servisu LocationIQ šaljemo samo ovaj tekst.')}</T>
        <Button testID="search-address" variant="soft" label={t('Pretražite adrese')}
          loading={busy} disabled={busy} onPress={()=>void begin()} />
        <Notice text={error}/>
        {(busy || error) && <GeoCredit compact/>}
      </View>}
      {local.map(item => <Row key={item.settlement?.territoryId ?? item.district?.label ?? item.place.id} label={localLabel(item,language)}
        art="pin" testID={'pick-' + (item.settlement?.territoryId ?? item.district?.label ?? item.place.id)} onPress={() => onLocal(item)} />)}
      {!local.length && !available && <T muted>{t('Ako nema vašeg naselja, izaberite najbliže mesto i postavite pin.')}</T>}
      {local.length > 0 && <T tone="small" muted style={{paddingVertical:18}}>GeoNames · CC BY 4.0</T>}
    </ScrollView>
  </View>
}

const s = StyleSheet.create({
  body:{flex:1,paddingHorizontal:18,gap:10,paddingTop:8},
  credit:{maxWidth:'100%',minHeight:46,alignSelf:'center',alignItems:'center',justifyContent:'center',flexDirection:'row',gap:5},
})
