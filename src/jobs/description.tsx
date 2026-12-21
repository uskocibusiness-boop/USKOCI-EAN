import { useEffect, useMemo, useRef, useState, type ComponentRef } from 'react'
import { Modal, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useIsFocused } from 'expo-router'
import { ArrowsOutSimpleIcon } from '@/ui/icons'
import { useReducedMotion } from 'react-native-reanimated'
import { useLocale } from '@/i18n'
import { TaskMap, type MapMarker } from '@/map'
import { MediaPhoto } from '@/media'
import { isMarketCode, marketName } from '@/region'
import { Art } from '@/ui/art'
import { T, Touch } from '@/ui/controls'
import { Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import type { ExactJobPlace, Job, JobPlace } from './models'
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

const frameSize=63
const frameGap=10

function Photos({ids}:{ids:string[]}) {
  const {t,language}=useLocale()
  const {width,fontScale}=useWindowDimensions()
  const reduce=useReducedMotion()
  const focused=useIsFocused()
  const [photo,show]=useState<string>()
  const strip=useRef<ComponentRef<typeof ScrollView>>(null)
  const [room,size]=useState(0)
  const index=photo ? ids.indexOf(photo) : -1
  const label=(i:number)=>t('Fotografija {n}',{n:i+1})
  // Uskoci Sans 21sp, including the widest single-digit counter. The
  // header reserves 97dp for its two insets, back button and gap.
  const word=language==='sr-Cyrl'||language==='mk'?158:124
  const compact=width-97<(word+(ids.length>1?55:0))*fontScale
  const title=compact ? (index+1)+' / '+ids.length : ids.length===1 ? t('Fotografija') : label(index)+' / '+ids.length
  const close=()=>show(undefined)
  const visible=focused && index>=0
  // An open viewer cannot outlive its route or the photo's visibility.
  useEffect(()=>{ if (photo && !visible) show(undefined) },[visible,photo])
  useEffect(()=>{
    if (!visible || !room || ids.length<2) return
    const center=index*(frameSize+frameGap)+frameSize/2
    strip.current?.scrollTo({x:Math.max(0,center-room/2),animated:!reduce})
  },[index,visible,room,reduce,ids.length])
  const thumbnails=(picker:boolean)=><ScrollView horizontal showsHorizontalScrollIndicator={false}
    ref={picker?strip:undefined} style={s.rail} onLayout={picker?e=>size(e.nativeEvent.layout.width):undefined}
    contentContainerStyle={s.strip} keyboardShouldPersistTaps="handled">
    {ids.map((id,i)=><Touch key={id} testID={(picker?'choose-job-photo-':'job-photo-')+i}
      accessibilityLabel={label(i)} accessibilityState={{selected:picker && id===photo}}
      onPress={()=>show(id)} style={picker?[s.frame,id===photo && s.selected]:s.thumb}>
      <MediaPhoto mediaId={id} label={label(i)} style={picker?s.picker:s.thumb}/>
    </Touch>)}
  </ScrollView>
  return <>
    {ids.length===1 ? <Touch quiet testID="job-photo-0" onPress={()=>show(ids[0])}
      accessibilityLabel={t('Fotografija')}>
      <MediaPhoto mediaId={ids[0]} label={t('Fotografija')} style={s.single}/>
      <View pointerEvents="none" style={s.expand}><ArrowsOutSimpleIcon size={20} color={color.ink}/></View>
    </Touch> : thumbnails(false)}
    <Modal visible={visible} statusBarTranslucent navigationBarTranslucent
      animationType={reduce?'none':'fade'} onRequestClose={close}>
      {visible && photo && <Screen title={title}
        onBack={close} scroll={false} testID="job-photo-viewer" footer={ids.length>1?thumbnails(true):undefined}>
        <MediaPhoto mediaId={photo} label={label(index)} fit="contain" style={s.full} retryDownload/>
      </Screen>}
    </Modal>
  </>
}

export function Description({description,mediaIds,places,exactPlaces,handoff,checkingPlaces}: {
  description:string|null;mediaIds:string[];places:JobPlace[];exactPlaces:ExactJobPlace[]|null;handoff?:Job['handoff']
  checkingPlaces?:boolean
}) {
  const {language,t}=useLocale()
  const transfer=handoff?.required && [handoff.localExchange?.city,
    handoff.shippingCountries?.map(m=>isMarketCode(m)?marketName(m,language):m).join(', ')].filter(Boolean).join(' · ')
  return <>
    {!!description && <View style={{gap:7}}>
      <T tone="action">{t('Opis zadatka')}</T>
      <T selectable>{description}</T>
    </View>}
    {mediaIds.length>0 && <Photos ids={mediaIds}/>}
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
  rail:{flexGrow:0},
  strip:{gap:frameGap,paddingVertical:2},
  thumb:{width:139,height:126,borderRadius:16,backgroundColor:color.wash},
  picker:{width:53,height:53,borderRadius:10,backgroundColor:color.wash},
  frame:{width:frameSize,height:frameSize,overflow:'hidden',padding:3,borderWidth:2,borderColor:'transparent',borderRadius:15},
  selected:{borderColor:color.green},
  single:{width:'100%',aspectRatio:1.78,maxHeight:290,borderRadius:18,backgroundColor:color.wash},
  full:{flex:1,width:'100%'},
  map:{height:212,borderRadius:20,overflow:'hidden',backgroundColor:color.wash},
  expand:{position:'absolute',right:11,top:11,width:46,height:46,alignItems:'center',justifyContent:'center',
    backgroundColor:color.paper,borderRadius:24,boxShadow:'0px 1px 5px rgba(24,48,30,.13)'},
})
