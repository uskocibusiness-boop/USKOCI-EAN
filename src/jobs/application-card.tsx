import { memo } from 'react'
import { View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { CapacityBadge } from '@/account/service-capacity'
import { T, Touch } from '@/ui/controls'
import { card } from '@/ui/theme'
import { Rule } from '@/ui/page'
import { JobFacts, PersonName, PriceLine, Tag } from './card'
import { agreementState, applyState } from './format'
import type { Application } from './models'

export function myApplicationLink(item:Application) {
  if (item.agreementId) return '/dogovor/'+item.agreementId
  return '/prijava/'+item.id
}
export const ApplicationCard = memo(function ApplicationCard({item,compact,align}:{item:Application;compact?:boolean;align?:boolean}) {
  const { t, language }=useLocale()
  const { fontScale }=useWindowDimensions()
  const job=item.task
  const status=item.agreementState ? agreementState(item.agreementState,false,t) : applyState(item.state,t)
  const agreed={currency:item.currency,basis:item.basis,amount:item.agreementId ? item.selectionAmount : item.amount}
  return <Touch testID={'my-application-'+item.id} style={[card,{padding:compact?15:18,gap:compact?10:14,flexGrow:1}]}
    onPress={() => router.push(myApplicationLink(item))}>
    <View style={{flexDirection:'row',flexWrap:'wrap',alignItems:'center',gap:6}}>
      <Tag label={status} tone={item.state==='SELECTED'||item.state==='PENDING'?'green':'gray'} tick={item.state==='SELECTED'} />
      {!compact && <CapacityBadge capacity={item.capacity}/>}
    </View>
    <T tone="card" numberOfLines={compact?2:3}
      style={compact && align && fontScale<=1.2 ? {minHeight:Math.ceil(50*fontScale)}:undefined}>
      {job?.title || t('Zadatak nije dostupan')}
    </T>
    {job ? <JobFacts job={job} agreed={agreed} compact={compact} minimum={item.agreementId?undefined:item.minimum}/> :
      <PriceLine price={agreed} minimum={item.minimum}/>}
    {!!job && <View style={{marginTop:'auto',gap:11}}>
      <Rule/><PersonName person={job.owner} small={compact}
        detail={job.people>1?countText('person',item.covers,language):undefined}/>
    </View>}
  </Touch>
})
