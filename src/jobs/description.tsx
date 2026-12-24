import { useEffect, useMemo, useState } from 'react'
import { Modal, StyleSheet, View } from 'react-native'
import { useIsFocused } from 'expo-router'
import { ArrowsOutSimpleIcon } from '@/ui/icons'
import { useReducedMotion } from 'react-native-reanimated'
import { useLocale } from '@/i18n'
import { TaskMap, type MapMarker } from '@/map'
import { isMarketCode, marketName } from '@/region'
import { Art } from '@/ui/art'
import { T, Touch } from '@/ui/controls'
import { Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import type { ExactJobPlace, Job, JobPlace } from './models'
import { JobPhotos } from './photos'
import { stopText } from './stops'

type MapProps = { places:ExactJobPlace[]; exact:true } | { places:JobPlace[]; exact:false }

function PlaceMap({places,exact}: MapProps) {
  const {t,language}=useLocale()
  const active=useIsFocused()
  const [large,view]=useState(false)
  useEffect(()=>{if (!active) view(false)},[active])
  const reduce=useReducedMotion()
  const markers=useMemo<MapMarker[]>(() => places.map(({latitude,longitude},i)=>({
    id:String(i),latitude,longitude,role:places.length<2?undefined:i===0?'start':'end',
  })),[places])
  const zoom=exact?16:14
  const title=exact?t('Lokacija'):t('Približna lokacija')
  const map=(full:boolean)=><TaskMap mode="preview" initialCamera={{center:markers[0],zoom}}
    command={markers.length>1?{key:'route',fit:markers,maxZoom:zoom}:undefined}
    interactive={full} markers={markers} testID={full?'location-map':'location-preview'}/>
  return <View style={{gap:10}}>
    <T tone="action">{title}</T>
    {active && exact && places.map((p,i) => {
      const route=places.length>1
      if (!route && !p.privateLabel && !p.note) return null
      const {title,locality,note}=stopText(p,p.name,language)
      return <View key={i} style={s.stop} testID={'exact-stop-'+i}>
        <Art size={28} name={route ? i===0 ? 'startPin' : 'endPin' : 'pin'}/>
        <View style={s.stopText}>
          <T selectable>{route ? (i+1)+'. ' : ''}{title}</T>
          {!!locality && <T tone="detail" muted>{locality}</T>}
          {!!note && <T selectable style={s.note}>{note}</T>}
        </View>
      </View>
    })}
    <View style={s.map}>
      {active && !large && map(false)}
      <Touch quiet accessibilityLabel={t('Uvećajte mapu')} style={s.expand}
        testID="location-open" onPress={()=>view(true)}>
        <ArrowsOutSimpleIcon size={23} color={color.ink}/>
      </Touch>
    </View>
    <Modal visible={active && large} onRequestClose={()=>view(false)} animationType={reduce?'none':'fade'}
      statusBarTranslucent navigationBarTranslucent>
      {active && large && <Screen title={title} onBack={()=>view(false)} scroll={false}>{map(true)}</Screen>}
    </Modal>
  </View>
}

export function Description({description,mediaIds,places,exactPlaces,handoff,checkingPlaces}: {
  description:string|null;mediaIds?:string[];places:JobPlace[];exactPlaces:ExactJobPlace[]|null;handoff?:Job['handoff']
  checkingPlaces?:boolean
}) {
  const {language,t}=useLocale()
  const transfer=handoff?.required && [handoff.localExchange?.city,
    handoff.shippingCountries?.map(m=>isMarketCode(m)?marketName(m,language):m).join(', ')].filter(Boolean).join(' · ')
  return <>
    {!!mediaIds?.length && <JobPhotos ids={mediaIds}/>}
    {!!description && <View style={{gap:7}}>
      <T tone="action">{t('Opis zadatka')}</T>
      <T selectable>{description}</T>
    </View>}
    {!!transfer && <View style={{gap:7}}>
      <T tone="action">{t('Predaja predmeta')}</T><T>{transfer}</T>
    </View>}
    {checkingPlaces ? <View style={[s.map,s.pending]}><T muted tone="detail">{t('Učitavanje')}</T></View> :
      exactPlaces?.length ? <PlaceMap key="exact" places={exactPlaces} exact/> :
      places.length>0 && <PlaceMap key="area" places={places} exact={false}/>}
  </>
}

const s=StyleSheet.create({
  stop:{flexDirection:'row',gap:10,alignItems:'flex-start',paddingVertical:3},
  stopText:{flex:1,gap:3},
  note:{marginTop:4,paddingStart:10,borderStartWidth:2,borderColor:color.tint},
  pending:{alignItems:'center',justifyContent:'center'},
  map:{height:212,borderRadius:20,overflow:'hidden',backgroundColor:color.wash},
  expand:{position:'absolute',right:11,top:11,width:46,height:46,alignItems:'center',justifyContent:'center',
    backgroundColor:color.paper,borderRadius:24,boxShadow:'0px 1px 5px rgba(24,48,30,.13)'},
})
