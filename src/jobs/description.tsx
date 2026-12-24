import { type ComponentRef, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { AppState, Linking, Modal, ScrollView, StyleSheet, View } from 'react-native'
import { useIsFocused } from 'expo-router'
import { ArrowsOutSimpleIcon, MapTrifoldIcon, NavigationArrowIcon } from '@/ui/icons'
import { useReducedMotion } from 'react-native-reanimated'
import { useLocale } from '@/i18n'
import { TaskMap, type MapMarker } from '@/map'
import { isMarketCode, marketName } from '@/region'
import { Art } from '@/ui/art'
import { IconButton, Notice, T, Touch } from '@/ui/controls'
import { Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import type { ExactJobPlace, Job, JobPlace } from './models'
import { JobPhotos } from './photos'
import { googleMapsUrl, stopText } from './stops'
import { validPoint } from '@/map/geometry'

type MapProps = { places:ExactJobPlace[]; exact:true } | { places:JobPlace[]; exact:false }

// Mount only while the parent can still show these places. The exact and
// public views have separate lifetimes, even for the same task.
function ExpandedPlaces({places,exact,markers,title,zoom,close}: MapProps & {
  markers:MapMarker[]; title:string; zoom:number; close:()=>void
}) {
  const {t,language}=useLocale()
  const several=markers.length>1
  const [focus,move]=useState<{id?:string;revision:number}>({revision:0})
  const [failed,fail]=useState<number>()
  const [opening,openingMap]=useState(false)
  const list=useRef<ComponentRef<typeof ScrollView>>(null)
  const offsets=useRef<number[]>([])
  const current=useRef(false)
  const busy=useRef(false)
  useLayoutEffect(()=>{
    current.current=true
    return ()=>{current.current=false}
  },[])
  const point=focus.id===undefined?undefined:markers[Number(focus.id)]
  const command=point ? {key:focus.revision,center:point,zoom} :
    several ? {key:focus.revision,fit:markers,maxZoom:zoom} : undefined
  const show=(id?:string,fromMap=false)=>{
    move(previous=>({id,revision:previous.revision+1}))
    if(fromMap && id!==undefined) {
      const y=offsets.current[Number(id)]
      if(y!==undefined) list.current?.scrollTo({y,animated:false})
    }
  }
  const launch=async(index:number)=>{
    const marker=markers[index]
    if(!current.current || busy.current || AppState.currentState!=='active' || !marker) return
    const url=googleMapsUrl(marker,exact)
    if(!url) return
    busy.current=true
    openingMap(true)
    fail(undefined)
    try {
      await Linking.openURL(url)
    } catch {
      if(current.current) fail(index)
    } finally {
      busy.current=false
      if(current.current) openingMap(false)
    }
  }
  return <Screen title={title} onBack={close} scroll={false} testID="location-full"
    end={several && point && <IconButton plain icon={ArrowsOutSimpleIcon} label={t('Sva mesta')}
      testID="location-all" onPress={()=>show()}/>}>
    <TaskMap mode="preview" initialCamera={{center:markers[0]!,zoom}} command={command}
      interactive markers={markers} selectedId={several?focus.id:undefined}
      onSelect={id=>show(id,true)} testID="location-map"/>
    <ScrollView style={s.stops} contentContainerStyle={s.stopsContent} ref={list} testID="location-stops">
      {places.map((p,i)=>{
        const id=String(i)
        const selected=several && focus.id===id
        const place=exact?places[i]!:{city:p.city,area:p.area}
        const text=stopText(place,p.name,language)
        const label=(several?(i+1)+'. ':'')+text.title
        const description=[label,text.locality].filter(Boolean).join(', ')
        return <View key={id} onLayout={e=>{offsets.current[i]=e.nativeEvent.layout.y}}>
          <View style={[s.destination,selected && s.focused]}>
            <Touch style={s.address} quiet testID={'location-center-'+id}
              accessibilityState={{selected}} accessibilityLabel={t('Prikažite na mapi')+', '+description}
              onPress={()=>show(id)}>
              <Art size={28} name={several?i===0?'startPin':'endPin':'pin'}/>
              <View style={s.stopText}>
                <T tone="action" ink={selected?color.green:undefined}>{label}</T>
                {!!text.locality && <T tone="detail" muted>{text.locality}</T>}
              </View>
            </Touch>
            {validPoint(markers[i]) && <Touch testID={'location-google-'+id}
              accessibilityRole="link" disabled={opening}
              accessibilityLabel={(exact?t('Navigacija u Google mapama'):t('Pogledajte područje u Google mapama'))+', '+description}
              style={[s.navigate,!exact && s.area]} onPress={()=>void launch(i)}>
              {exact?<NavigationArrowIcon color={color.paper} size={24} weight="fill"/>:
                <MapTrifoldIcon color={color.green} size={24}/>}
            </Touch>}
          </View>
          {failed===i && <Notice text={t('Google mape se nisu otvorile. Pokušajte ponovo.')}/>}
        </View>
      })}
    </ScrollView>
  </Screen>
}

function PlaceMap(props:MapProps) {
  const {places,exact}=props
  const {t,language}=useLocale()
  const active=useIsFocused()
  const [open,view]=useState<typeof places>()
  const large=open===places
  useEffect(()=>{if (!active || !large) view(undefined)},[active,large])
  const reduce=useReducedMotion()
  const markers=useMemo<MapMarker[]>(() => places.map(({latitude,longitude},i)=>({
    id:String(i),latitude,longitude,role:places.length<2?undefined:i===0?'start':'end',
  })),[places])
  const zoom=exact?16:14
  const title=exact?t('Lokacija'):t('Približna lokacija')
  const map=<TaskMap mode="preview" initialCamera={{center:markers[0],zoom}}
    command={markers.length>1?{key:'route',fit:markers,maxZoom:zoom}:undefined}
    interactive={false} markers={markers} testID="location-preview"/>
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
      {active && !large && map}
      <Touch quiet accessibilityLabel={t('Uvećajte mapu')} style={s.expand}
        testID="location-open" onPress={()=>view(places)}>
        <ArrowsOutSimpleIcon size={23} color={color.ink}/>
      </Touch>
    </View>
    <Modal visible={active && large} onRequestClose={()=>view(undefined)} animationType={reduce?'none':'fade'}
      statusBarTranslucent navigationBarTranslucent>
      {active && large && <ExpandedPlaces {...props} markers={markers} title={title} zoom={zoom}
        close={()=>view(undefined)}/>}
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
  stops:{flexGrow:0,maxHeight:'38%',borderTopWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  stopsContent:{paddingHorizontal:12,paddingVertical:8,gap:4},
  destination:{flexDirection:'row',alignItems:'center',gap:6,paddingHorizontal:7,paddingVertical:4,borderRadius:18},
  focused:{backgroundColor:color.tint},
  address:{flex:1,flexDirection:'row',alignItems:'center',gap:9,minHeight:50,paddingVertical:4},
  navigate:{width:48,height:48,alignItems:'center',justifyContent:'center',borderRadius:24,backgroundColor:color.green},
  area:{backgroundColor:color.wash},
  stop:{flexDirection:'row',gap:10,alignItems:'flex-start',paddingVertical:3},
  stopText:{flex:1,gap:3},
  note:{marginTop:4,paddingStart:10,borderStartWidth:2,borderColor:color.tint},
  pending:{alignItems:'center',justifyContent:'center'},
  map:{height:212,borderRadius:20,overflow:'hidden',backgroundColor:color.wash},
  expand:{position:'absolute',right:11,top:11,width:46,height:46,alignItems:'center',justifyContent:'center',
    backgroundColor:color.paper,borderRadius:24,boxShadow:'0px 1px 5px rgba(24,48,30,.13)'},
})
