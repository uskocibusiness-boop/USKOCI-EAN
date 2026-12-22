import { StyleSheet, View } from 'react-native'
import { CapacityHelp, TraderAdvice, capacityLabel } from '@/account/service-capacity'
import { knownCapacity } from '@/account/capacity'
import { useT } from '@/i18n'
import { Chip, T } from '@/ui/controls'
import { color } from '@/ui/theme'
import type { Capacity } from './models'

export function CapacityChoice({available,value,choose,disabled}: {
  available: readonly Capacity[]; value?: Capacity; choose:(next:Capacity)=>void; disabled:boolean
}) {
  const t=useT()
  return <View style={s.box} testID="apply-capacity">
    <T tone="detail" muted>{t('Kako nudite ovu uslugu?')}</T>
    {available.length===1 && knownCapacity(value) && available.includes(value) ? <T tone="action" ink={color.green}>{capacityLabel(value,t,true)}</T> :
      <View style={s.line}>{available.filter(knownCapacity).map(key=>
        <Chip key={key} label={capacityLabel(key,t,true)} testID={'apply-'+key}
          disabled={disabled} selected={value===key} onPress={()=>choose(key)}/>
      )}</View>}
    <CapacityHelp/>
    {value==='BUSINESS' && available.includes(value) && <TraderAdvice/>}
  </View>
}

export function ApplyDeclaration({capacity}: {capacity?:Capacity}) {
  const t=useT()
  return capacity ? <T tone="small" muted style={s.statement} accessibilityLiveRegion="polite">
    {capacity==='BUSINESS' ? t('Slanjem potvrđujete da uslugu nudite kao trgovac.') :
      t('Slanjem potvrđujete da uslugu nudite privatno, van poslovnih i drugih komercijalnih svrha.')}
  </T> : null
}

const s=StyleSheet.create({
  box:{gap:6},
  line:{flexDirection:'row',flexWrap:'wrap',gap:8},
  statement:{paddingBottom:8},
})
