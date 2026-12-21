import { useEffect, useState } from 'react'
import { ActivityIndicator, StyleSheet, View } from 'react-native'
import { ArrowsOutSimpleIcon, CaretUpIcon } from '@/ui/icons'
import { useIsFocused } from 'expo-router'
import { useLocale } from '@/i18n'
import { TaskMap, type MapCommand, type MapPoint } from '@/map'
import { Button, IconButton, LinkButton, Notice, T } from '@/ui/controls'
import { color } from '@/ui/theme'
import { confirmPin, manualSearchMode, matchReading, movedPin, pinTitle, searchPin, startingPin,
  type PinChoice, type PlaceSearchMode } from './geo'
import { GeoCredit, errorText, usePinLabel, useTownView, type Centers } from './geo-lookup'
import type { Confirmed, Draft } from './models'
import { expiredProof, pastDeadline, suggestedCity } from './map-suggestions'

type Props = {
  draft: Draft
  index: number
  previous: Confirmed | null
  active: boolean
  enabled: boolean
  allowSearch: boolean
  centers?: Centers
  initial?:PinChoice|null
  onConfirm: (point:Confirmed) => void
  onExpand: (choice:PinChoice | null, search?:PlaceSearchMode) => void
  onCollapse: () => void
  onPan: (busy:boolean) => void
}

/** Small, editable consent-aware picker bound to the location turn. A pan
 * replaces any pending search. No camera or network callback saves a pin. */
export function ConversationMap({draft,index,previous,enabled,active,allowSearch,onConfirm,onExpand,onCollapse,onPan,centers,initial}:Props) {
  const {t,language} = useLocale()
  const label = draft.facts.locations![index]!
  const [suggestion] = useState(() => !previous && enabled && allowSearch
    ? draft.facts.mapRequest?.suggestions?.[index] : undefined)
  const [choice,setChoice] = useState(() => {
    if (initial) return initial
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
  const [mapStatus,status] = useState<'loading'|'ready'|'error'>('loading')
  const [moving,move] = useState(false)
  const canAct = focused && active
  const centering=canAct && enabled && allowSearch && !moving && !previous && !suggestion &&
    !draft.facts.mapRequest?.queries[index] && !draft.missing.includes('address')
  const centered=useTownView(choice,centering ? centers : undefined,setChoice,fly)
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
          if (value && !command) lookup.stop()
        }}
        onPick={reposition}/>
      <IconButton icon={ArrowsOutSimpleIcon} style={s.expand} testID="inline-expand" disabled={!canAct}
        label={t('Proširite mapu')} onPress={()=>onExpand(choice)}/>
    </View>}
    <Notice text={error}/>
    {!choice || mapStatus==='error' || error || (choice.provided && !busy && !moving && !canSave && canAct) ?
      <LinkButton testID="inline-find" label={t('Izaberite mesto')} disabled={!canAct}
        onPress={()=>onExpand(choice,manualSearchMode(choice))}/> :
      <Button label={t('Potvrdite mesto')} testID="confirm-inline-pin" disabled={!canSave}
        style={s.button} onPress={()=>{if (canSave && selected && typeof selected === 'object' && !expiredProof(draft,selected.resolutionId)) onConfirm(selected)}}/>}
    {(used || centered || !!choice?.receipt || (!!suggestion && typeof suggestion==='object')) && <GeoCredit compact/>}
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
