import { memo } from 'react'
import { View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { capacityLabel } from '@/account/service-capacity'
import { T, Touch } from '@/ui/controls'
import { card, statusFrame } from '@/ui/theme'
import { cardTitleLayout } from '@/ui/home-layout'
import { Rule } from '@/ui/page'
import { JobFacts, PersonName, PriceLine } from './card'
import { applicationBadge, submittedLabel } from './format'
import { useDeadline } from './use-deadline'
import type { Application } from './models'

export function myApplicationLink(item:Application) {
  if (item.agreementId) return '/dogovor/'+item.agreementId
  return '/prijava/'+item.id
}
export const ApplicationCard = memo(function ApplicationCard({item,compact,align}:{item:Application;compact?:boolean;align?:boolean}) {
  const { t, language }=useLocale()
  const { width, fontScale }=useWindowDimensions()
  const job=item.task
  const title=job?.title || t('Zadatak nije dostupan')
  const detail=!compact && [submittedLabel(item,language,t),capacityLabel(item.capacity,t)].filter(Boolean).join(' · ')
  const agreed={currency:item.currency,basis:item.basis,amount:item.agreementId ? item.selectionAmount : item.amount}
  const minimum=item.agreementId?undefined:item.minimum
  const padding=compact?15:width<360?14:18
  const waiting=item.state==='PENDING' && !item.blocked && (!item.selectionStatus || item.selectionStatus==='ELIGIBLE')
  useDeadline(waiting?job?.closesAt:null,true)
  const badge=applicationBadge(item,t)
  return <Touch testID={'my-application-'+item.id} style={[card,statusFrame[badge.tone],{padding,gap:compact?10:14,flexGrow:1}]}
    onPress={() => router.push(myApplicationLink(item))}>
    <View style={{gap:4}}>
      <T tone="card" accessibilityLabel={title+', '+badge.label}
        {...cardTitleLayout(fontScale,compact?2:3,compact && align)}>{title}</T>
      {!!detail && <T muted tone="small">{detail}</T>}
    </View>
    {job ? <JobFacts job={job} agreed={agreed} compact={compact} minimum={minimum}/> :
      <PriceLine price={agreed} minimum={minimum} small={compact} proposal/>}
    {!!job && <View style={{marginTop:'auto',gap:11}}>
      <Rule/><PersonName person={job.owner} small={compact} prominent={!compact}
        detail={job.people>1?countText('person',item.covers,language):undefined}/>
    </View>}
  </Touch>
})
