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
// Match visible silhouettes. A wide handshake uses more of its square horizontally.
const iconSize:Record<SectionName,number>={overview:27,agreements:38,applications:33,messages:28}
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
  const longNames=labels.agreements.length>9
  const wideTabs=sections.length>2 && (width<(longNames?440:368) || fontScale>1.15)
  // At full width the widest labels in Uskoci Sans take up to 7 em
  // (Marrëveshjet) or 5.5 em (Договори) in four equal columns.
  const tabWidth=(width-(wideTabs?8:100))/sections.length
  const labelFloor=wideTabs ? Math.min(.8,(width-8)/4/(13*Math.min(fontScale,1.25)*(longNames?7:5.5))) : .8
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
          const size=badge>0 ? Math.min(iconSize[key],Math.max(22,Math.floor(tabWidth)-28)) : iconSize[key]
          return <Touch key={key} quiet style={[s.item,selected && s.focused]} testID={'detail-'+key}
            accessibilityRole="tab" accessibilityState={{selected}} accessibilityLabel={labels[key]+(badge?' '+badge:'')}
            onPress={()=>select(key)}>
            <View style={s.illustration}>
              <Art name={icons[key]} size={size}/>
              {badge>0 && <View style={s.count}><T tone="label" ink={color.paper} maxFontSizeMultiplier={1.1}
                style={{fontSize:10,lineHeight:14}}>{badge>99?'99+':badge}</T></View>}
            </View>
            <T tone={selected?'label':'small'} ink={selected?color.green:color.secondary}
              maxFontSizeMultiplier={1.25} numberOfLines={1} adjustsFontSizeToFit
              minimumFontScale={labelFloor}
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
  illustration:{flexDirection:'row',alignItems:'center',gap:1,height:28},
  count:{top:-6,paddingHorizontal:3,borderRadius:12,minWidth:16,
    minHeight:16,alignItems:'center',justifyContent:'center',backgroundColor:color.green},
  focused:{borderBottomColor:color.green},
})
