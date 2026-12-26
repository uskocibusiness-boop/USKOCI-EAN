import { memo } from 'react'
import { View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useLocale } from '@/i18n'
import { T, Touch } from '@/ui/controls'
import { card, color, statusFrame } from '@/ui/theme'
import { CaretRightIcon } from '@/ui/icons'
import { Rule } from '@/ui/page'
import { CardTitle, JobFacts, MyApplicationTerms, PersonName, PriceLine, Tag, TeamSize } from './card'
import { applicationBadge, applicationPrice, submittedLabel } from './format'
import { useDeadline } from './use-deadline'
import type { Application } from './models'

export const ApplicationCard = memo(function ApplicationCard({item,compact,align}:{item:Application;compact?:boolean;align?:boolean}) {
  const { t, language }=useLocale()
  const { width }=useWindowDimensions()
  const job=item.blocked || item.task?.restricted ? null : item.task
  const title=job?.title || t('Zadatak nije dostupan')
  const detail=!compact && job && submittedLabel(item,language,t)
  const {price:agreed,minimum}=applicationPrice(item)
  const padding=compact?15:width<360?14:18
  const waiting=item.state==='PENDING' && !item.blocked && (!item.selectionStatus || item.selectionStatus==='ELIGIBLE')
  const expired=useDeadline(waiting?job?.closesAt:null,true)
  const sent=waiting && !expired && !item.agreementId && job?.state==='OPEN'
  const badge=applicationBadge(item,t)
  const agreement=item.agreementId
  return <View style={[card,statusFrame[badge.tone],{flexGrow:1}]}>
    <Touch testID={'my-application-'+item.id} style={{padding,gap:compact?10:12,flexGrow:1}}
      onPress={() => router.push('/prijava/'+item.id)}>
      <View style={{gap:4}}>
        <CardTitle title={title} status={badge.label} sent={sent} lines={compact?2:3} align={compact && align}/>
        {!sent && !(agreement && item.agreementState==='ACTIVE') &&
          <View accessibilityElementsHidden importantForAccessibility="no-hide-descendants"><Tag {...badge}/></View>}
        {!!detail && <T muted tone="small">{detail}</T>}
      </View>
      {job ? <>
        <MyApplicationTerms item={item} job={job} compact={compact} expired={expired}/>
        <JobFacts job={job} compact={compact} hidePrice/>
        <View style={{marginTop:'auto',gap:10}}>
          <Rule/><PersonName person={job.owner} small={compact} prominent={!compact}/>
        </View>
      </> : <>
        {agreed.amount!=null && <PriceLine price={agreed} minimum={minimum} small={compact}/>}
        <TeamSize covers={item.covers}/>
      </>}
    </Touch>
    {agreement && <View style={{paddingHorizontal:padding}}>
      <Rule/>
      <Touch quiet testID={'my-agreement-'+item.id} onPress={()=>router.push('/dogovor/'+agreement)}
        accessibilityLabel={title+', '+t('Pogledajte dogovor')}
        style={{minHeight:48,flexDirection:'row',alignItems:'center',gap:8,paddingVertical:10}}>
        <T tone="action" ink={color.green} style={{flex:1}}>{t('Pogledajte dogovor')}</T>
        <CaretRightIcon size={18} color={color.green}/>
      </Touch>
    </View>}
  </View>
})
