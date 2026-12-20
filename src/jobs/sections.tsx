import { useCallback, useEffect, useRef, useState, type ComponentRef } from 'react'
import { ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useReducedMotion } from 'react-native-reanimated'
import { ArrowLeftIcon, DotsThreeIcon } from 'phosphor-react-native'
import { useT } from '@/i18n'
import { back } from '@/account/shared'
import { Art, type Subject } from '@/ui/art'
import { IconButton, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'

export type SectionName='overview'|'agreements'|'applications'|'messages'
const icons: Record<SectionName,Subject> = {
  overview:'document',agreements:'agreements',applications:'applications',messages:'chat',
}
export const ownerTabs:SectionName[]=['overview','agreements','applications','messages']
export const workerTabs:SectionName[]=['overview','messages']

export function Sections({current,select,sections,options,counts}: {
  current:SectionName; select:(section:SectionName)=>void; sections:SectionName[]; options?:()=>void
  counts?:Partial<Record<SectionName,number|null>>
}) {
  const t=useT()
  const {fontScale,width}=useWindowDimensions()
  const reduce=useReducedMotion()
  const labels:Record<SectionName,string>={
    overview:t('Pregled'),agreements:t('Dogovori'),applications:t('Prijave'),messages:t('Poruke'),
  }
  const scroll=useRef<ComponentRef<typeof ScrollView>>(null)
  const [room,size]=useState(0)
  const positions=useRef<Partial<Record<SectionName,number>>>({})
  const center=useCallback((animated:boolean) => {
    const x=positions.current[current]
    if (x!=null && room) scroll.current?.scrollTo({x:Math.max(0,x-room/2),animated})
  },[room,current])
  useEffect(() => {center(!reduce)},[center,reduce])
  return <View style={s.header}>
    <IconButton label={t('Nazad')} icon={ArrowLeftIcon} plain onPress={back} />
    <ScrollView horizontal showsHorizontalScrollIndicator={false} ref={scroll} accessibilityRole="tablist"
      onLayout={e=>size(e.nativeEvent.layout.width)} contentContainerStyle={{flexGrow:1}} style={{flex:1}}>
      {sections.map(key => {
        const selected=key===current
        const badge=counts?.[key] ?? 0
        return <Touch key={key} quiet style={[s.item,{minWidth:Math.max(56,room/sections.length),paddingHorizontal:width<=380?4:7},
          selected&&s.focused]} testID={'detail-'+key}
          accessibilityRole="tab" accessibilityState={{selected}} accessibilityLabel={labels[key]+(badge?' '+badge:'')}
          onLayout={e=>{
            const {x,width}=e.nativeEvent.layout
            positions.current[key]=x+width/2
            if (selected) center(false)
          }} onPress={()=>select(key)}>
          <View><Art name={icons[key]} size={24}/>
            {badge>0 && <View style={s.count}><T tone="label" ink={color.paper} maxFontSizeMultiplier={1.1}
              style={{fontSize:10,lineHeight:14}}>{badge>99?'99+':badge}</T></View>}
          </View>
          <T tone={selected?'label':'small'} ink={selected?color.green:color.secondary} style={{fontSize:fontScale>1.3?12:13}}>
            {labels[key]}
          </T>
        </Touch>
      })}
    </ScrollView>
    {options && <IconButton icon={DotsThreeIcon} plain size={26} testID="detail-more" label={t('Opcije')} onPress={options} />}
  </View>
}

const s=StyleSheet.create({
  header:{flexDirection:'row',alignItems:'center',gap:2,paddingHorizontal:5,
    borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  item:{flexGrow:1,paddingTop:8,paddingBottom:7,gap:2,justifyContent:'center',
    alignItems:'center',borderBottomWidth:2,borderBottomColor:'transparent'},
  count:{position:'absolute',left:19,top:-4,paddingHorizontal:4,borderRadius:12,minWidth:16,
    minHeight:16,alignItems:'center',justifyContent:'center',backgroundColor:color.green},
  focused:{borderBottomColor:color.green},
})
