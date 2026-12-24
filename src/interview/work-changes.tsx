import { useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { capacityLabel } from '@/account/service-capacity'
import { useLocale } from '@/i18n'
import { namedAreas } from '@/places/territories'
import { isMarketCode, marketName } from '@/region'
import { T, Touch } from '@/ui/controls'
import { CaretDownIcon, CaretUpIcon } from '@/ui/icons'
import { Rule } from '@/ui/page'
import { color } from '@/ui/theme'
import type { WorkChange, WorkComparison } from './work-comparison'

function OfferLines({offer,previous=false}:{offer:NonNullable<WorkChange['before']>;previous?:boolean}) {
  const {t,language}=useLocale()
  return offer.lines.map(line=>{
    const local=line.handoff?.localExchange?.city
    const shipping=line.handoff?.shippingCountries?.filter(isMarketCode).map(m=>marketName(m,language))
    const areas=line.territoryIds?.length ? namedAreas(line,language) : line.areas
    const detail=[
      line.mode==='ON_SITE'?t('Na lokaciji'):t('Na daljinu'),
      areas?.join(', '),line.radiusKm && t('Do {n} km',{n:line.radiusKm}),
      capacityLabel(line.capacity,t,true),
      local && t('Lična predaja')+' · '+local,
      shipping?.length && t('Slanje predmeta')+' · '+shipping.join(', '),
    ].filter(Boolean).join(' · ')
    return <T key={line.mode} tone="detail" muted={previous}>{detail}</T>
  })
}

function Group({title,rows,muted=false}:{title:string;rows:WorkChange[];muted?:boolean}) {
  const {t}=useLocale()
  const [expanded,expand]=useState(false)
  if (!rows.length) return null
  const collapsible=muted && rows.length>3
  const Arrow=expanded ? CaretUpIcon : CaretDownIcon
  return <View style={s.group}>
    {collapsible ? <Touch testID="unchanged-work" quiet style={s.toggle}
      accessibilityState={{expanded}} onPress={()=>expand(!expanded)}>
      <T tone="action" muted style={{flexShrink:1}}>{title} · {rows.length}</T>
      <Arrow color={color.secondary} size={18}/>
    </Touch> : <T accessibilityRole="header" tone="action" ink={rows.some(r=>r.reduced)?color.amber:muted?color.secondary:color.green}>
      {title} · {rows.length}
    </T>}
    {(!collapsible || expanded) && rows.map(({before,after,centresMoved})=>{
      const item=after ?? before!
      return <View style={s.row} key={item.key}>
        <T tone="action">{item.label}</T>
        {before && after && <T tone="label" muted>{t('Pre izmene')}</T>}
        {before && <OfferLines offer={before} previous={!!after}/>}
        {before && after && <T tone="label" ink={color.green}>{t('Posle izmene')}</T>}
        {after && <OfferLines offer={after}/>}
        {centresMoved && <T tone="detail" ink={color.amber}>{t('Promenjen je centar područja rada.')}</T>}
      </View>
    })}
    <Rule/>
  </View>
}

export function WorkChanges({diff}:{diff:WorkComparison}) {
  const {t}=useLocale()
  const {previousBio,bio}=diff
  const changed=bio!==previousBio
  return <>
    <Group title={t('Uklanjate')} rows={diff.removed}/>
    <Group title={t('Menjate')} rows={diff.changed}/>
    <Group title={t('Dodajete')} rows={diff.added}/>
    {(!!previousBio || !!bio) && <View style={s.row}>
      <T tone="card" accessibilityRole="header">{t('Javni opis „O meni“')}</T>
      {changed && !!previousBio && <>
        <T tone="label" muted>{bio?t('Pre izmene'):t('Uklanjate')}</T>
        <T tone="detail" muted={!!bio} selectable>{previousBio}</T>
      </>}
      {changed && !!bio && <T tone="label" ink={color.green}>{previousBio?t('Posle izmene'):t('Dodajete')}</T>}
      {!!bio && <T style={s.bio} selectable>{bio}</T>}
      {!changed && <T tone="small" muted>{t('Bez izmena')}</T>}
      <Rule/>
    </View>}
    <Group title={t('Bez izmena')} rows={diff.kept} muted/>
  </>
}

const s=StyleSheet.create({
  toggle:{minHeight:46,flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:8},
  group:{gap:9,paddingTop:5},
  row:{gap:6,paddingBottom:7},
  bio:{lineHeight:25,marginBottom:4},
})
