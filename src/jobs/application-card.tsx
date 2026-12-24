import { memo } from 'react'
import { View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { CapacityBadge } from '@/account/service-capacity'
import { T, Touch } from '@/ui/controls'
import { card, statusFrame } from '@/ui/theme'
import { cardTitleLayout } from '@/ui/home-layout'
import { Rule } from '@/ui/page'
import { JobFacts, PersonName, PriceLine, Tag } from './card'
import { applicationBadge, submittedLabel } from './format'
import type { Application } from './models'

export function myApplicationLink(item:Application) {
  if (item.agreementId) return '/dogovor/'+item.agreementId
  return '/prijava/'+item.id
}
export const ApplicationCard = memo(function ApplicationCard({item,compact,align}:{item:Application;compact?:boolean;align?:boolean}) {
  const { t, language }=useLocale()
  const { width, fontScale }=useWindowDimensions()
  const job=item.task
  const submitted=!compact && submittedLabel(item,language,t)
  const agreed={currency:item.currency,basis:item.basis,amount:item.agreementId ? item.selectionAmount : item.amount}
  const minimum=item.agreementId?undefined:item.minimum
  const padding=compact?15:width<360?14:18
  const badge=applicationBadge(item,t)
  return <Touch testID={'my-application-'+item.id} style={[card,statusFrame[badge.tone],{padding,gap:compact?10:14,flexGrow:1}]}
    onPress={() => router.push(myApplicationLink(item))}>
    <View style={{flexDirection:'row',flexWrap:'wrap',alignItems:'center',gap:6}}>
      <Tag {...badge}/>
      {!compact && <CapacityBadge capacity={item.capacity}/>}
    </View>
    <View style={{gap:4}}>
      <T tone="card" {...cardTitleLayout(fontScale,compact?2:3,compact && align)}>
        {job?.title || t('Zadatak nije dostupan')}
      </T>
      {!!submitted && <T muted tone="small">{submitted}</T>}
    </View>
    {job ? <JobFacts job={job} agreed={agreed} compact={compact} minimum={minimum}/> :
      <PriceLine price={agreed} minimum={minimum}/>}
    {!!job && <View style={{marginTop:'auto',gap:11}}>
      <Rule/><PersonName person={job.owner} small={compact} prominent={!compact}
        detail={job.people>1?countText('person',item.covers,language):undefined}/>
    </View>}
  </Touch>
})
