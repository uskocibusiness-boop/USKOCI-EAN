import { useEffect, useState } from 'react'
import { ActivityIndicator, StyleSheet, View } from 'react-native'
import { ArrowsOutSimpleIcon, CaretUpIcon } from '@/ui/icons'
import { useIsFocused } from 'expo-router'
import { useLocale } from '@/i18n'
import { TaskMap, type MapPoint } from '@/map'
import { Button, IconButton, LinkButton, Notice, T } from '@/ui/controls'
import { color } from '@/ui/theme'
import { confirmPin, manualSearchMode, movedPin, pinTitle, startingPin,
  type PinChoice, type PlaceSearchMode } from './geo'
import { GeoCredit, errorText, usePinLabel, usePinPosition } from './geo-lookup'
import type { Confirmed, Draft } from './models'
import { expiredProof, pastDeadline, suggestedCity, suggestedPin } from './map-suggestions'

type Props = {
  draft: Draft
  index: number
  previous: Confirmed | null
  active: boolean
  enabled: boolean
  allowSearch: boolean
  more: boolean
  initial?:PinChoice|null
  onConfirm: (point:Confirmed) => void
  onExpand: (choice:PinChoice | null, search?:PlaceSearchMode) => void
  onCollapse: () => void
  onPan: (busy:boolean) => void
}

// A stop in an unfinished route keeps the proof, never the provider's text.
// Read a label only for this exact stop, without changing the pin or receipt.
function localStopLabel(draft:Draft,index:number,previous:Confirmed|null,choice:PinChoice|null) {
  const request=draft.facts.mapRequest
  const hit=request?.suggestions?.[index]
  if (draft.points.length || draft.pointHints?.[index] || !previous?.confirmed || !previous.resolutionId ||
      previous.manualTerritoryId || !choice?.provided || !choice.receipt || !hit || typeof hit!=='object' ||
      typeof hit.privateLabel!=='string' || !hit.privateLabel.trim() || pastDeadline(request?.expiresAt)) return
  if (hit.resolutionId!==previous.resolutionId || hit.resolutionId!==choice.receipt.resolutionId ||
      hit.placeId!==previous.placeId || hit.placeId!==choice.place?.id ||
      hit.latitude!==previous.latitude || hit.latitude!==choice.pin.latitude ||
      hit.longitude!==previous.longitude || hit.longitude!==choice.pin.longitude ||
      hit.city!==previous.city || hit.city!==choice.receipt.city ||
      hit.area!==(previous.area ?? null) || hit.area!==choice.receipt.area) return
  return hit.privateLabel
}

/** Small, editable consent-aware picker bound to the location turn. A pan
 * replaces any pending search. No camera or network callback saves a pin. */
export function ConversationMap({draft,index,previous,enabled,active,allowSearch,more,onConfirm,onExpand,onCollapse,onPan,initial}:Props) {
  const {t,language} = useLocale()
  const label = draft.facts.locations![index]!
  const [suggestion] = useState(() => !previous && enabled && allowSearch
    ? draft.facts.mapRequest?.suggestions?.[index] : undefined)
  const {choice,setChoice,onPinTouch,moving,setMoving:move,claim} = usePinPosition(() => {
    if (initial) return initial
    return (suggestion ? suggestedPin(draft,index) : null)
      ?? startingPin(label,draft.market,false,previous)
      ?? startingPin(suggestedCity(label),draft.market,false,previous)
  })
  const focused = useIsFocused()
  const [mapStatus,status] = useState<'loading'|'ready'|'error'>('loading')
  const canAct = focused && active
  const lookup = usePinLabel(enabled && canAct,draft.market,setChoice)
  const {busy,problem,used}=lookup
  const error = problem || (!choice?.provided && suggestion==='unavailable' ? errorText(undefined,t) : undefined)
  useEffect(()=>()=>onPan(false),[onPan])
  useEffect(()=>{
    if (!focused) {move(false);onPan(false)}
  },[focused,onPan])
  const reposition = (point:MapPoint) => {
    if (!choice || !canAct) return
    const changed = movedPin(choice,point)
    if (!changed.provided) return
    setChoice(changed)
    lookup.resolve(changed)
  }
  const expired=expiredProof(draft,choice?.receipt?.resolutionId)
    || (!previous && !choice?.provided && !!draft.facts.mapRequest?.queries[index] && pastDeadline(draft.facts.mapRequest.expiresAt))
  if (expired) return <View testID="conversation-map-expired" style={s.card}>
    <T tone="detail" style={s.expired} accessibilityLiveRegion="polite">{t('Predlog je istekao. Ponovo odredite mesto.')}</T>
    <LinkButton testID="inline-find" label={t('Izaberite mesto')} disabled={!canAct} onPress={()=>onExpand(null,'find')}/>
  </View>
  const stops = draft.facts.locations!.length
  const role = stops<2 ? undefined : index===0 ? t('Polazište') :
    index===stops-1 ? t('Odredište') : t('Stanica {n}',{n:index+1})
  const address = choice?.privateLabel || (enabled && (allowSearch || initial===choice)
    ? localStopLabel(draft,index,previous,choice) : undefined)
  const place = choice && pinTitle(choice,language)
  const selected = choice && choice.provided && confirmPin(choice,false,previous?.note ?? '')
  const canSave = !!selected && typeof selected === 'object' && !busy && !moving && canAct
    && (!enabled || !!choice?.receipt)
  return <View testID="conversation-map" style={s.card}>
    <View style={s.heading}>
      <View style={s.words}>
        {!!role && <T tone="label" ink={color.green} testID="map-stop">{role} · {index+1}/{stops}</T>}
        <T tone="action" numberOfLines={2} accessibilityLiveRegion="polite" testID="map-address">
          {address || place || t('Mesto na mapi')}
        </T>
        <T muted tone="small" numberOfLines={2} testID="map-locality">
          {busy ? t('Pronalazim mesto…') : address && place && address!==place ? place :
            t('Dodirnite mapu ili je pomerite do željenog mesta.')}
        </T>
      </View>
      {busy ? <ActivityIndicator color={color.green}/> : null}
      <IconButton icon={CaretUpIcon} plain label={t('Zatvorite')} onPress={onCollapse} testID="inline-collapse"/>
    </View>
    {choice && <View style={s.map} onTouchStart={()=>onPan(true)} onTouchEnd={()=>onPan(false)}
      onTouchCancel={()=>onPan(false)}>
      {/* Show building numbers around a precise pin. Preserve the wider city view before a manual choice. */}
      <TaskMap mode="pick" testID="map-inline" onPinTouch={onPinTouch}
        initialCamera={{center:choice.pin,zoom:Math.min(choice.zoom,16)}}
        onStatus={next=>{status(next);if (next==='error') onPan(false)}}
        interactive={canAct} pinRole={index>0 && index===draft.facts.locations!.length-1?'end':'start'}
        onMoving={value=>{
          move(value)
          if (value) lookup.stop()
        }}
        onPick={reposition}/>
      <IconButton icon={ArrowsOutSimpleIcon} style={s.expand} testID="inline-expand" disabled={!canAct}
        label={t('Proširite mapu')} onPress={()=>onExpand(choice)}/>
    </View>}
    <Notice text={error}/>
    {!choice || mapStatus==='error' || error || (choice.provided && !busy && !moving && !canSave && canAct) ?
      <LinkButton testID="inline-find" label={t('Izaberite mesto')} disabled={!canAct}
        onPress={()=>onExpand(choice,manualSearchMode(choice))}/> :
      <Button label={more?t('Potvrdite i nastavite'):t('Potvrdite mesto')} testID="confirm-inline-pin" disabled={!canSave}
        style={s.button} onPress={()=>{if (canSave && selected && typeof selected === 'object' && !expiredProof(draft,selected.resolutionId) && claim()) onConfirm(selected)}}/>}
    {(used || !!choice?.receipt || (enabled && !!choice?.privateLabel) ||
      (!!suggestion && typeof suggestion==='object')) && <GeoCredit compact/>}
  </View>
}

const s = StyleSheet.create({
  card:{overflow:'hidden',borderRadius:18,backgroundColor:color.paper},
  heading:{paddingLeft:14,paddingRight:4,paddingVertical:10,flexDirection:'row',alignItems:'center',gap:8},
  expired:{paddingHorizontal:14,paddingTop:12},
  words:{flex:1,gap:3}, map:{height:210,backgroundColor:color.wash},
  expand:{position:'absolute',right:8,top:8,backgroundColor:color.paper},
  button:{marginHorizontal:10,marginTop:10,marginBottom:8,minHeight:46},
})
