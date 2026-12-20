import { useEffect, useRef, useState } from 'react'
import { ActivityIndicator, AppState, StyleSheet, View } from 'react-native'
import { ArrowsOutSimpleIcon, CaretUpIcon } from '@/ui/icons'
import { useIsFocused } from 'expo-router'
import { invoke } from '@/data/edge'
import { useLocale } from '@/i18n'
import { TaskMap, type MapCommand, type MapPoint } from '@/map'
import { Button, IconButton, LinkButton, Notice, T } from '@/ui/controls'
import { color } from '@/ui/theme'
import { confirmPin, matchReading, movedPin, pinTitle, searchPin, startingPin,
  type GeoReading, type GeoCandidate, type PinChoice } from './geo'
import { GeoCredit, errorText } from './geo-lookup'
import type { Confirmed, Draft } from './models'
import { mapLookups, suggestedCity } from './map-suggestions'

type Props = {
  draft: Draft
  index: number
  previous: Confirmed | null
  active: boolean
  enabled: boolean
  allowSearch: boolean
  onConfirm: (point:Confirmed) => void
  onExpand: (choice:PinChoice | null) => void
  onCollapse: () => void
  onPan: (busy:boolean) => void
}

type LookupResult = { candidates:GeoCandidate[]; verified?:GeoReading }

/** Small, editable consent-aware picker bound to the location turn. A pan
 * replaces any pending search. No camera or network callback saves a pin. */
export function ConversationMap({draft,index,previous,enabled,active,allowSearch,onConfirm,onExpand,onCollapse,onPan}:Props) {
  const {t,language} = useLocale()
  const label = draft.facts.locations![index]!
  const [suggestion] = useState(() => !previous && enabled && allowSearch
    ? draft.facts.mapRequest?.suggestions?.[index] : undefined)
  const [choice,setChoice] = useState(() => {
    if (suggestion && typeof suggestion === 'object') {
      const reading = {...suggestion,label:suggestion.privateLabel || suggestion.city}
      const found = matchReading(searchPin(reading),draft.market,reading)
      if (found) return found
    }
    return startingPin(label,draft.market,false,previous)
      ?? startingPin(suggestedCity(label),draft.market,false,previous)
  })
  const focused = useIsFocused()
  const [command,fly] = useState<MapCommand>()
  const requests = useRef(mapLookups())
  const [mapStatus,status] = useState<'loading'|'ready'|'error'>('loading')
  const [moving,move] = useState(false)
  const [busy,work] = useState(false)
  const [error,fail] = useState<string|undefined>(() => suggestion==='unavailable' ? errorText(undefined,t) : undefined)
  const [used,credit] = useState(!!suggestion && typeof suggestion === 'object')
  // Compatibility with a draft made before the in-turn address lookup.
  // Never repeat a search already processed on the server.
  const [seed] = useState(() => !previous && enabled && allowSearch && !draft.facts.mapRequest?.suggestions
    && draft.facts.mapRequest?.queries[index])
  const canAct = focused && active
  const latest = useRef({canAct,enabled})
  latest.current = {canAct,enabled}
  const available = () => latest.current.canAct && latest.current.enabled && AppState.currentState === 'active'
  const resolve = (current:PinChoice) => {
    const {pin} = current
    const pending = requests.current
    if (!enabled) return
    work(true)
    pending.schedule(pin,async () => {
      if (!available()) return
      credit(true)
      return invoke<GeoReading>('geo',{mode:'REVERSE',confirm:true,inline:true,
        latitude:pin.latitude,longitude:pin.longitude})
    },reading => {
      work(false)
      if (!reading) return
      const result = matchReading(current,draft.market,reading)
      if (result) setChoice(result)
      else fail(t('Nismo našli mesto. Dodajte grad ili pomerite pin.'))
    },e => {work(false);fail(errorText(e,t))})
  }
  const locate = (item:GeoCandidate,reading?:GeoReading) => {
    fail(undefined)
    const picked = searchPin(item)
    const ready = reading && matchReading(picked,draft.market,reading)
    setChoice(ready || picked)
    fly({key:Date.now(),center:picked.pin,zoom:17})
    if (!ready) resolve(picked)
  }
  useEffect(() => {
    const pending = requests.current
    if (seed && available()) {
      work(true)
      pending.schedule(seed,async () => {
        if (!available()) return
        credit(true)
        return invoke<LookupResult>('geo',{mode:'SEARCH',text:seed,confirm:true,inline:true})
      },data => {
        work(false)
        if (!data) return
        if (data.candidates.length===1) locate(data.candidates[0]!,data.verified)
        else fail(t('Nismo našli mesto. Dodajte grad ili pomerite pin.'))
      },e => {work(false);fail(errorText(e,t))},100)
    }
    return () => {pending.cancel();onPan(false)}
  },[])
  useEffect(() => {
    if (enabled && focused) return
    requests.current.cancel()
    work(false)
    move(false)
    onPan(false)
  },[enabled,focused,onPan])
  const reposition = (point:MapPoint) => {
    if (!choice || !canAct) return
    const changed = movedPin(choice,point)
    requests.current.cancel()
    fail(undefined)
    setChoice(changed)
    work(false)
    if (!changed.receipt) resolve(changed)
  }
  const address = choice?.privateLabel
  const place = choice && pinTitle(choice,language)
  const selected = choice && choice.provided && confirmPin(choice,false,previous?.note ?? '')
  const canSave = !!selected && typeof selected === 'object' && !busy && !moving && canAct
    && (!enabled || !!choice?.receipt)
  return <View testID="conversation-map" style={s.card}>
    <View style={s.heading}>
      <View style={s.words}>
        <T tone="action" numberOfLines={2} accessibilityLiveRegion="polite" testID="map-address">
          {address || place || t('Mesto na mapi')}
        </T>
        <T muted tone="small" numberOfLines={2} testID="map-locality">
          {busy ? t('Pronalazim mesto…') : address && place && address!==place ? place :
            t('Dodirnite mapu ili je pomerite do tačnog mesta.')}
        </T>
      </View>
      {busy ? <ActivityIndicator color={color.green}/> : null}
      <IconButton icon={CaretUpIcon} plain label={t('Zatvorite')} onPress={onCollapse} testID="inline-collapse"/>
    </View>
    {choice && <View style={s.map} onTouchStart={()=>onPan(true)} onTouchEnd={()=>onPan(false)}
      onTouchCancel={()=>onPan(false)}>
      <TaskMap mode="pick" testID="map-inline" initialCamera={{center:choice.pin,zoom:choice.zoom}}
        command={command} onCommandHandled={()=>fly(undefined)} onStatus={status}
        interactive={canAct} pinRole={index>0 && index===draft.facts.locations!.length-1?'end':'start'}
        onMoving={value=>{
          move(value)
          if (value && !command) {requests.current.cancel();work(false)}
        }}
        onPick={reposition}/>
      <IconButton icon={ArrowsOutSimpleIcon} style={s.expand} testID="inline-expand" disabled={!canAct}
        label={t('Proširite mapu')} onPress={()=>onExpand(choice)}/>
    </View>}
    <Notice text={error}/>
    {!choice || mapStatus==='error' || error || (choice.provided && !busy && !moving && !canSave && canAct) ?
      <LinkButton testID="inline-find" label={t('Izaberite mesto')} disabled={!canAct} onPress={()=>onExpand(choice)}/> :
      <Button label={t('Potvrdite mesto')} testID="confirm-inline-pin" disabled={!canSave}
        style={s.button} onPress={()=>{if (canSave && selected && typeof selected === 'object') onConfirm(selected)}}/>}
    {used && <GeoCredit compact/>}
  </View>
}

const s = StyleSheet.create({
  card:{overflow:'hidden',borderRadius:18,backgroundColor:color.paper},
  heading:{paddingLeft:14,paddingRight:4,paddingVertical:10,flexDirection:'row',alignItems:'center',gap:8},
  words:{flex:1,gap:3}, map:{height:210,backgroundColor:color.wash},
  expand:{position:'absolute',right:8,top:8,backgroundColor:color.paper},
  button:{marginHorizontal:10,marginTop:10,marginBottom:8,minHeight:46},
})
