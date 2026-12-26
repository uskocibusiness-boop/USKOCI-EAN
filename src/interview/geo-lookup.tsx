import { useEffect, useMemo, useRef, useState } from 'react'
import { AppState, Keyboard, Linking, ScrollView, StyleSheet, View } from 'react-native'
import { ArrowSquareOutIcon, MagnifyingGlassIcon } from '@/ui/icons'
import { mapLookups } from './map-suggestions'
import { invoke } from '@/data/edge'
import { explain } from '@/data/errors'
import { useLocale, type Translator } from '@/i18n'
import { matchesMapLabel, searchKey } from '@/places/names'
import type { MarketCode } from '@/region'
import type { Settlement } from './pick-area'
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

/** A result opens a viewport only. The map still needs a deliberate pin. */
export function PreviewRows({items,onPick,prefix,disabled=false}:{
  items:GeoCandidate[]; onPick:(item:GeoCandidate)=>void; prefix:string; disabled?:boolean
}) {
  // Some providers put the same house number and street first. Keep the
  // first distinguishing part in the heading, in the original order.
  const rows=items.map(item=>item.label.split(',').map(part=>part.trim()))
  const keys=rows.map(parts=>parts.map(searchKey))
  return items.map((item,index)=>{
    const parts=rows[index]!, own=keys[index]!
    let end=1
    while (end<parts.length && keys.some((other,i)=>i!==index && own.slice(0,end).every((part,j)=>part===other[j]))) end++
    const name=parts.slice(0,end).join(', '), details=parts.slice(end)
    return <Row key={index} testID={prefix+index} art="pin" label={name || item.label} disabled={disabled}
      detail={name ? details.join(', ') : undefined} onPress={()=>{
        if (!disabled && AppState.currentState==='active') onPick(item)
      }}/>
  })
}

export function errorText(error: unknown,t: Translator) {
  const code = error && typeof error === 'object' && 'code' in error ? error.code : null
  switch (code) {
    case 'GEO_UNRESOLVED': return t('Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.')
    case 'RATE_LIMITED': return t('Sačekajte malo pa pokušajte ponovo.')
    case 'INVALID_INPUT':
    case 'SESSION_EXPIRED':
    case 'MARKET_CLOSED': return explain(t,error)
    default: return t('Provera trenutno nije dostupna. Izaberite mesto ručno ili pokušajte kasnije.')
  }
}

/** Native gesture, reverse result and button events can arrive in the same
 * render. Only the current, still visible position can be submitted. */
export function usePinPosition(initial:()=>PinChoice|null) {
  const [view,render]=useState(()=>({choice:initial(),moving:false,locating:false,touching:false}))
  const release=useRef<ReturnType<typeof setTimeout>|undefined>(undefined)
  useEffect(()=>()=>clearTimeout(release.current),[])
  const current=useRef(view)
  const change=(patch:Partial<typeof view>)=>{
    current.current={...current.current,...patch}
    render(current.current)
  }
  return {...view,moving:view.moving || view.touching,
    // MapLibre waits for a possible double tap before reporting a single tap.
    // Guard the previous pin from touch-down until the camera takes over.
    // A cancelled touch or a gesture without movement must not lock the form.
    onPinTouch:(pressed:boolean)=>{
      if (!pressed && !current.current.touching) return
      clearTimeout(release.current)
      if (pressed) change({touching:true})
      release.current=setTimeout(()=>change({touching:false}),pressed ? 1200 : 500)
    },
    setChoice:(choice:PinChoice)=>change({choice}),
    setMoving:(moving:boolean)=>{
      if (moving) {clearTimeout(release.current);change({moving,touching:false})}
      else if (current.current.moving) change({moving})
    },
    locate:(locating:boolean)=>change({locating}),
    claim:()=>{
      if (current.current!==view || view.touching || view.moving || view.locating || AppState.currentState!=='active') return false
      change({}) // retire this button synchronously, allow retry after render
      return true
    },
  }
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
      else report(t('Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.'))
    },e=>{working(false);report(errorText(e,t))},480)
  }
  return {resolve,stop,busy,problem,report,used}
}

/** Optional direct address correction. The interview itself uses Gemini's
 * question for ambiguity. Never expose provider coordinates or pick a random hit. */
export function GeoSearch({ initial,market,manual,assign,suggested,cached,onLocal,onCandidate }: {
  initial: string; market: MarketCode; manual: boolean; assign: boolean; suggested?: Settlement; cached?:GeoCandidate[]
  onLocal: (item: LocalChoice) => void; onCandidate: (item: PinChoice) => void
}) {
  const { t,language } = useLocale()
  const [text,setText] = useState(initial)
  const [busy,working] = useState(false)
  const [error,report] = useState<string>()
  const [matches,offer]=useState<{ticket:number;items:GeoCandidate[]}>()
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
  useEffect(()=>{
    running.current=false
    working(false)
    report(undefined)
    offer(undefined)
    return ()=>{serial.current++}
  },[manual,assign,market])
  const begin = async () => {
    Keyboard.dismiss()
    if (!available || running.current || AppState.currentState!=='active') return
    const ticket=++serial.current
    running.current=true
    working(true)
    report(undefined)
    offer(undefined)
    try {
      // Reuse this stop's live, checked previews only on an explicit search.
      // Editing the query still goes through the ordinary geocoder.
      if (cached && text.trim()===initial.trim()) {
        offer({ticket,items:cached})
        return
      }
      const found=await invoke<{candidates:GeoCandidate[];areaOnly?:boolean;verified?:GeoReading}>('geo',{
        mode:'SEARCH',confirm:true,inline:true,text:text.trim(),
      })
      if (ticket!==serial.current || AppState.currentState!=='active') return
      const only=found.candidates.length===1 ? found.candidates[0] : undefined
      if (!only) {
        const items=found.candidates
        const qualified=market==='RS' && text.includes(',')
        if (items.length>1 && items.length<=5 &&
            new Set(items.map(item=>searchKey(item.label))).size===items.length &&
            new Set(items.map(item=>item.latitude+','+item.longitude)).size===items.length &&
            (!qualified || items.every(item=>matchesMapLabel(text,item.label)))) {
          offer({ticket,items})
          return
        }
        report(found.candidates.length>1 ? t('Više mesta odgovara pretrazi. Dodajte bliži detalj.')
          : t('Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.'))
        return
      }
      if (found.areaOnly) {
        // A town-only result can centre a town search, not a failed
        // landmark query. Keep the search open for an explicit correction.
        const area=only.label.split(',').map(searchKey)
        const asked=text.split(',').map(searchKey).filter(Boolean)
        if (asked.length && asked[0]===area[0] && asked.every(part=>area.includes(part)))
          return onCandidate(areaView(only))
        return report(t('Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.'))
      }
      const point=searchPin(only)
      const verified=found.verified && matchReading(point,market,found.verified)
      if (verified) onCandidate(verified)
      else report(t('Mesto nije potvrđeno. Precizirajte naziv ili pomerite pin.'))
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
      onChangeText={value=>{serial.current++;running.current=false;working(false);report(undefined);offer(undefined);setText(value)}}
      suffix={<MagnifyingGlassIcon color={color.secondary} style={{marginRight:13}} size={22} />} />
    <ScrollView keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" contentContainerStyle={{paddingBottom:12}}>
      {assign && <T tone="detail" muted>{t('Pin će ostati na izabranom mestu.')}</T>}
      {available && <View style={{gap:8,paddingVertical:8}}>
        <T tone="small" muted>{t('LocationIQ dobija upit, zemlju i jezik pretrage.')}</T>
        <Button testID="search-address" variant="soft" label={t('Pretražite adrese')}
          loading={busy} disabled={busy} onPress={()=>void begin()} />
        <Notice text={error}/>
        {matches && <>
          <T tone="detail" muted accessibilityLiveRegion="polite">{t('Izaberite mesto')}</T>
          <PreviewRows items={matches.items} prefix="preview-place-" onPick={item=>{
            if (serial.current!==matches.ticket) return
            serial.current++
            onCandidate(areaView(item))
          }}/>
        </>}
        {(busy || error || matches) && <GeoCredit compact/>}
      </View>}
      {local.map(item => <Row key={item.settlement?.territoryId ?? item.district?.label ?? item.place.id} label={localLabel(item,language)}
        art="pin" testID={'pick-' + (item.settlement?.territoryId ?? item.district?.label ?? item.place.id)} onPress={() => onLocal(item)} />)}
      {!local.length && !available && <T muted>{t('Ako nema vašeg naselja, izaberite najbliže mesto i postavite pin.')}</T>}
      {local.length > 0 && <T tone="small" muted style={{paddingVertical:18}}>GeoNames · CC BY 4.0{market==='RS' ? '  ·  RGZ' : ''}</T>}
    </ScrollView>
  </View>
}

const s = StyleSheet.create({
  body:{flex:1,paddingHorizontal:18,gap:10,paddingTop:8},
  credit:{maxWidth:'100%',minHeight:46,alignSelf:'center',alignItems:'center',justifyContent:'center',flexDirection:'row',gap:5},
})
