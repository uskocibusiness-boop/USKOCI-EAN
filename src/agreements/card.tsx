import { memo, useContext } from 'react'
import { ThreadCounts } from '@/alerts/use-activity'
import { countMark } from '@/alerts/activity'
import { ArrowBendUpLeftIcon, ChatCircleIcon, ClockIcon, ListChecksIcon, PaperPlaneTiltIcon } from '@/ui/icons'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useLocale, type Translator } from '@/i18n'
import { capacityLabel } from '@/account/service-capacity'
import { countText } from '@/i18n/quantities'
import { T, Touch } from '@/ui/controls'
import { Rule } from '@/ui/page'
import { card, color, statusFrame } from '@/ui/theme'
import { cardTitleLayout } from '@/ui/home-layout'
import { JobFacts, PersonName, PriceLine, Tag } from '@/jobs/card'
import { agreementState } from '@/jobs/format'
import { formatDateTime } from '@/region'
import { cancellationInfo, decisionDeadline, type Agreement } from './models'
import { useDeadline } from '@/jobs/use-deadline'

function useAgreementBadge(item:Agreement,t:Translator,detail?:boolean) {
  const state = item.state
  const ended = cancellationInfo(item)
  // The detail already watches this instant. A mounted card can outlive the deadline.
  const expired=useDeadline(decisionDeadline(item),!detail)
  const proposal=!detail && state==='CANCEL_PENDING' && !expired && item.cancelByMe!=null
  const label = ended ? ended.kind==='MUTUAL' ? t('Sporazumni prekid') :
    ended.byMe ? t('Vi ste prekinuli dogovor') : t('Druga strana je prekinula dogovor') :
    state==='CANCEL_PENDING' && expired ? t('Predlog istekao') :
    proposal ? item.cancelByMe ? t('Poslali ste predlog prekida') : t('Odgovorite na predlog prekida') :
    item.mayReview && !expired && !detail ? t('Ocenite saradnju') : agreementState(state,item.owner,t)
  const tone = state==='CANCELLED' || (state==='CANCEL_PENDING' && expired) ? 'gray' :
    state==='PROBLEM' ? 'red' : state==='AWAITING' || state==='CANCEL_PENDING' ? 'amber' : 'green'
  const symbol=proposal ? item.cancelByMe ? PaperPlaneTiltIcon : ArrowBendUpLeftIcon :
    !detail && state==='AWAITING' ? item.owner ? ListChecksIcon : ClockIcon : undefined
  return {label,tone,tick:state==='DONE',symbol} as const
}

export function AgreementTag({ item, detail }: {item:Agreement;detail?:boolean}) {
  const {t} = useLocale()
  const badge=useAgreementBadge(item,t,detail)
  return <Tag {...badge}/>
}

export function CancellationInfo({ item,detail=false }:{item:Agreement;detail?:boolean}) {
  const {t,language} = useLocale()
  const ended = cancellationInfo(item)
  if (!ended) return null
  const label = ended.kind==='MUTUAL' ? t('Poruka uz predlog') : t('Razlog prekida')
  return <View style={{gap:4}}>
    <T tone="small" muted>{formatDateTime(ended.at,item.task.zone,language)}</T>
    {!!ended.reason && <T tone={detail?'detail':'small'} selectable={detail} numberOfLines={detail?undefined:1}>
      {label} · {ended.reason}
    </T>}
  </View>
}
export const AgreementCard = memo(function AgreementCard({ item, compact, align, sameJob }: {
  item: Agreement; compact?:boolean; align?:boolean; sameJob?:boolean
}) {
  const { t, language } = useLocale()
  const { fontScale,width } = useWindowDimensions()
  const role = item.owner ? t('Vi ste objavili') : t('Vi uskačete')
  const seats = item.task.people>1 ? countText('person',item.covers,language) : undefined
  const badge = useAgreementBadge(item,t)
  const Mark = badge.symbol
  const cue = Mark && <View style={sameJob && {marginLeft:'auto'}} accessible={false}
    importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
    <Mark size={19} weight="bold" color={color.amber} />
  </View>
  const threads=useContext(ThreadCounts)
  const unread=item.restricted?'':countMark(threads.get(item.applicationId)??0)
  const roleByName=!sameJob && !compact && !unread && !!item.person && width/fontScale>=360
  const showRole=!sameJob && !roleByName
  const message=!!unread && <View style={s.message} testID={'unread-'+item.id}>
    <ChatCircleIcon color={color.green} size={17}/>
    <T tone="label" ink={color.green} accessibilityLabel={t('Nepročitane poruke')+' '+unread}>{unread}</T>
  </View>
  const messageByName=sameJob && !!item.person && width/fontScale>=315
  const capacity=item.owner && !item.restricted && !compact ? capacityLabel(item.capacity,t) : undefined
  const unavailable=t('Kontakt nije dostupan')
  const participant=item.person ? <PersonName person={item.person} small={compact} prominent={sameJob}
    detail={[seats,capacity].filter(Boolean).join(' · ') || undefined} spokenStatus={sameJob ? badge.label : undefined}
    more={roleByName ? <View style={s.role}>
      <T tone="small" muted style={{textAlign:'right'}}>{role}</T>{cue}
    </View> : messageByName && message}/> :
    <T muted accessibilityLabel={sameJob ? unavailable+', '+badge.label : undefined}>{unavailable}</T>
  return <Touch style={[s.card,statusFrame[badge.tone],width<360&&s.narrow,compact && {padding:15,gap:10,flexGrow:1}]} onPress={() => router.push('/dogovor/'+item.id)}
    testID={'agreement-'+item.id}>
    <View style={{gap:4}}>
      {sameJob ? participant : <T tone="card" accessibilityLabel={item.task.title+', '+badge.label}
        {...cardTitleLayout(fontScale,compact ? 2 : 3,compact && align)}>{item.task.title}</T>}
      {showRole ? <View style={s.labels}><T tone="small" muted style={{maxWidth:'100%'}}>{role}</T>{message}</View> : !messageByName && message}
    </View>
    {sameJob ? <PriceLine price={item} proposal suffix={cue}/> : <JobFacts job={item.task} compact={compact} agreed={item}/>}
    {item.state==='CANCELLED' && <CancellationInfo item={item}/>}
    {!sameJob && <View style={s.person}>
      <Rule />
      {cue && !roleByName ? <View style={s.pending}><View style={{flex:1}}>{participant}</View>{cue}</View> : participant}
    </View>}
  </Touch>
})
const s=StyleSheet.create({
  card:{...card,padding:16,gap:11},
  narrow:{padding:13,gap:9},
  role:{maxWidth:'38%',alignItems:'flex-end',gap:4},
  person:{gap:10,marginTop:'auto'},
  pending:{flexDirection:'row',alignItems:'center',gap:8},
  message:{flexDirection:'row',alignItems:'center',gap:4,backgroundColor:color.tint,borderRadius:16,paddingHorizontal:8,paddingVertical:3,marginLeft:'auto'},
  labels:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:6,flexWrap:'wrap'},
})
