import { useState } from 'react'
import { StyleSheet, View } from 'react-native'
import { CapacityHelp, ProviderDisclosure, TraderAdvice, capacityLabel } from '@/account/service-capacity'
import { knownCapacity } from '@/account/capacity'
import { useT } from '@/i18n'
import { Chip, IconButton, T } from '@/ui/controls'
import { PencilSimpleIcon, XIcon } from '@/ui/icons'
import { color } from '@/ui/theme'
import type { Capacity } from './models'

export function CapacityChoice({available,value,choose,disabled,compact=false}: {
  available: readonly Capacity[]; value?: Capacity; choose:(next:Capacity)=>void; disabled:boolean; compact?:boolean
}) {
  const t=useT()
  const [editing,edit]=useState(false)
  const options=available.filter(knownCapacity)
  const valid=knownCapacity(value) && options.includes(value)
  const choices=<View style={s.line}>{options.map(key=>
    <Chip key={key} label={capacityLabel(key,t,true)} testID={'apply-'+key} style={s.chip}
      disabled={disabled} selected={value===key} onPress={()=>{choose(key);edit(false)}}/>
  )}</View>
  if (compact && valid) return <View testID="apply-capacity" style={s.box}>
    <View style={s.summary}>
      <View style={s.copy}><ProviderDisclosure key={value} capacity={value} mine compact active/></View>
      {options.length>1 && <IconButton testID="apply-change-capacity" plain ink={color.green}
        label={editing?t('Zatvorite'):t('Promenite izjavu')} icon={editing?XIcon:PencilSimpleIcon}
        disabled={disabled} onPress={()=>edit(!editing)}/>}
    </View>
    {editing && options.length>1 && choices}
  </View>
  return <View style={s.box} testID="apply-capacity">
    <T tone="action">{t('Kako nudite ovu uslugu?')}</T>
    {options.length===1 && valid ? <T tone="action" ink={color.green}>{capacityLabel(value,t,true)}</T> : choices}
    <CapacityHelp/>
    {value==='BUSINESS' && valid && <TraderAdvice/>}
  </View>
}

export function ApplyDeclaration({capacity}: {capacity?:Capacity}) {
  const t=useT()
  return capacity ? <T tone="detail" muted style={s.statement} accessibilityLiveRegion="polite">
    {capacity==='BUSINESS' ? t('Slanjem potvrđujete da uslugu nudite kao trgovac.') :
      t('Slanjem potvrđujete da uslugu nudite privatno, van poslovnih i drugih komercijalnih svrha.')}
  </T> : null
}

const s=StyleSheet.create({
  box:{gap:6},
  summary:{flexDirection:'row',alignItems:'flex-start',gap:6},
  copy:{flex:1,minWidth:0},
  chip:{maxWidth:'100%',flexGrow:1},
  line:{flexDirection:'row',flexWrap:'wrap',gap:8},
  statement:{paddingBottom:8},
})
