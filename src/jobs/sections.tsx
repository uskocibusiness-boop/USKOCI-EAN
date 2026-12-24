import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { ArrowLeftIcon, DotsThreeIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { back } from '@/account/shared'
import { Art, type Subject } from '@/ui/art'
import { IconButton, T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'

export type SectionName='overview'|'agreements'|'applications'|'messages'
const icons: Record<SectionName,Subject> = {
  overview:'overview',agreements:'agreements',applications:'applications',messages:'chat',
}
export const ownerTabs:SectionName[]=['overview','agreements','applications','messages']
export const workerTabs:SectionName[]=['overview','messages']

export function Sections({current,select,sections,options,counts}: {
  current:SectionName; select:(section:SectionName)=>void; sections:SectionName[]; options?:()=>void
  counts?:Partial<Record<SectionName,number|null>>
}) {
  const t=useT()
  const {fontScale,width}=useWindowDimensions()
  const labels:Record<SectionName,string>={
    overview:t('Pregled'),agreements:t('Dogovori'),applications:t('Prijave'),messages:t('Poruke'),
  }
  // Keep the same four destinations and their badges in view. Give them
  // the full width when the back and menu buttons would squeeze the labels.
  const wideTabs=sections.length>2 && (width<368 || fontScale>1.15)
  const previous=<IconButton label={t('Nazad')} icon={ArrowLeftIcon} plain onPress={back} />
  const menu=options && <IconButton icon={DotsThreeIcon} plain size={26} testID="detail-more" label={t('Opcije')} onPress={options} />
  return <View style={s.header}>
    {wideTabs && <View style={s.nav}>
      {previous}
      <T tone="action" accessibilityRole="header" style={s.heading}>{t('Zadatak')}</T>
      {menu ?? <View style={{width:44}}/>}
    </View>}
    <View style={s.row}>
      {!wideTabs && previous}
      <View accessibilityRole="tablist" style={s.tabs}>
        {sections.map(key => {
          const selected=key===current
          const badge=counts?.[key] ?? 0
          return <Touch key={key} quiet style={[s.item,selected && s.focused]} testID={'detail-'+key}
            accessibilityRole="tab" accessibilityState={{selected}} accessibilityLabel={labels[key]+(badge?' '+badge:'')}
            onPress={()=>select(key)}>
            <View><Art name={icons[key]} size={25}/>
              {badge>0 && <View style={s.count}><T tone="label" ink={color.paper} maxFontSizeMultiplier={1.1}
                style={{fontSize:10,lineHeight:14}}>{badge>99?'99+':badge}</T></View>}
            </View>
            <T tone={selected?'label':'small'} ink={selected?color.green:color.secondary}
              maxFontSizeMultiplier={1.25} numberOfLines={1} adjustsFontSizeToFit minimumFontScale={.8}
              style={{maxWidth:'100%',fontSize:width<390&&!wideTabs?12:13}}>{labels[key]}</T>
          </Touch>
        })}
      </View>
      {!wideTabs && menu}
    </View>
  </View>
}

const s=StyleSheet.create({
  header:{borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  nav:{flexDirection:'row',alignItems:'center',paddingHorizontal:5},
  heading:{flex:1,textAlign:'center'},
  row:{flexDirection:'row',alignItems:'center',paddingHorizontal:4},
  tabs:{flexDirection:'row',flex:1,minWidth:0},
  item:{flex:1,minWidth:0,minHeight:56,paddingTop:7,paddingBottom:6,gap:2,justifyContent:'center',
    alignItems:'center',borderBottomWidth:2,borderBottomColor:'transparent'},
  count:{position:'absolute',left:17,top:-4,paddingHorizontal:4,borderRadius:12,minWidth:16,
    minHeight:16,alignItems:'center',justifyContent:'center',backgroundColor:color.green},
  focused:{borderBottomColor:color.green},
})
