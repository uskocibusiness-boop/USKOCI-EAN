import { memo, useContext } from 'react'
import { ThreadCounts } from '@/alerts/use-activity'
import { countMark } from '@/alerts/activity'
import { ArrowBendUpLeftIcon, CaretRightIcon, ChatCircleIcon, ClockIcon, FlagIcon, ListChecksIcon, PaperPlaneTiltIcon, StarIcon } from '@/ui/icons'
import { StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { useLocale, type Translator } from '@/i18n'
import { capacityLabel, ProviderDisclosure } from '@/account/service-capacity'
import { countText } from '@/i18n/quantities'
import { T, Touch } from '@/ui/controls'
import { Rule } from '@/ui/page'
import { card, color, statusFrame } from '@/ui/theme'
import { cardTitleLayout } from '@/ui/home-layout'
import { AvatarStack, JobFacts, OfferNote, OfferTerms, PersonName, PriceLine, Slots, Tag, offerColumns } from '@/jobs/card'
import { agreementState } from '@/jobs/format'
import { formatDateTime } from '@/region'
import { dateLabel, validSpan, type DateSpan } from '@/discovery/dates'
import { cancellationInfo, decisionDeadline, type Agreement } from './models'
import type { GroupPosition, TaskAgreements } from './groups'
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
    <T tone="small" muted>{!detail && t('Prekinuto') + ' · '}{formatDateTime(ended.at,item.task.zone,language)}</T>
    {!!ended.reason && <T tone={detail?'detail':'small'} selectable={detail} numberOfLines={detail?undefined:1}>
      {label} · {ended.reason}
    </T>}
  </View>
}
// A filtered match or a past team is not a measure of current occupancy.
function TaskPlaces({task,previous=false}:{task:Agreement['task'];previous?:boolean}) {
  const {t}=useLocale()
  if (!Number.isInteger(task.people) || task.people<1 || !Number.isInteger(task.free) ||
      task.free<0 || task.free>task.people) return null
  return <View style={s.places}>
    {previous && <T tone="small" muted>{t('Sada')}</T>}
    <Slots job={task}/>
  </View>
}

// The price and schedule belong to the publication. Only the task's own
// agreement tab shows individual offers, private threads and decisions.
export const TaskAgreementsCard = memo(function TaskAgreementsCard({ item, active, period, photos, compact, align }:{
  item:TaskAgreements; active:boolean; period?:DateSpan; photos:boolean; compact?:boolean; align?:boolean
}) {
  const { t,language }=useLocale()
  const { width,fontScale }=useWindowDimensions()
  const { task,ownerSummary:summary }=item
  const actionExpired=useDeadline(summary.actionUntil,!!summary.actionUntil)
  const reviewExpired=useDeadline(summary.reviewUntil,!!summary.reviewUntil)
  const waiting=summary.waiting
  const reply=!!summary.actionUntil && !actionExpired
  const review=!!summary.reviewUntil && !reviewExpired
  const tone=summary.problem ? 'red' : waiting || reply ? 'amber' : active || review ? 'green' : 'gray'
  // A group may have several open actions. Show the next decision first,
  // keep the problem outline and announce every outstanding action.
  const Cue=reply ? ArrowBendUpLeftIcon : waiting ? ListChecksIcon : summary.problem ? FlagIcon : review ? StarIcon : null
  const role=t('Moj zadatak')
  const title=[task.title,summary.problem && t('Prijavljen problem'),
    waiting && t('Proverite završetak'),
    reply && t('Odgovorite na predlog prekida'),
    review && t('Ocenite saradnju')].filter(Boolean).join(', ')
  const count=countText('person',summary.covers,language)
  const showCount=!active || summary.covers!==task.people-task.free
  const scope=t('Dogovori')+', '+count
  const dates=summary.matchedDates
  const calendar=period && dates && validSpan(dates) &&
    period.fromDate<=dates.fromDate && dates.toDate<=period.toDate && dateLabel(dates,language)
  return <Touch quiet testID={'agreement-task-'+item.taskId}
    style={[s.card,statusFrame[tone],width<360 && s.narrow,compact && {padding:15,gap:10,flexGrow:1}]}
    onPress={()=>router.push('/zadatak/'+item.taskId+'?tab=agreements')}>
    <T tone="card" accessibilityLabel={title} {...cardTitleLayout(fontScale,compact ? 2 : 3,compact && align)}>{task.title}</T>
    <PriceLine price={task} small={compact} offersLabel={t('Po dogovoru')} wholeTask={summary.covers!==task.people}
      suffix={Cue && <View style={{marginLeft:'auto'}} accessible={false} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
        <Cue size={19} weight="bold" color={summary.problem && !reply && !waiting ? color.destructive : color.green}/>
      </View>}/>
    <JobFacts job={task} hidePrice compact={compact}/>
    {calendar && <T tone="small" muted>
      {active?t('Datum sklapanja'):t('Datum završetka ili prekida')} · {calendar}
    </T>}
    <View style={s.person}>
      <Rule/>
      <View style={s.contacts}>
        <AvatarStack people={summary.people} total={summary.count} photos={photos}/>
        <View style={s.match}>
          <View style={s.count}>
            <T tone="label" ink={color.green} style={{flexShrink:1}}
              accessibilityLabel={showCount?undefined:role+', '+scope}>{role}</T>
            {!compact && <CaretRightIcon color={color.green} size={14} weight="bold"/>}
          </View>
          {showCount && <T tone="small" muted accessibilityLabel={scope}>{count}</T>}
        </View>
        <TaskPlaces task={task} previous={!active}/>
      </View>
    </View>
  </Touch>
})

export const AgreementCard = memo(function AgreementCard({ item, compact, align, sameJob, part, showDate }: {
  item: Agreement; compact?:boolean; align?:boolean; sameJob?:boolean
  part?:GroupPosition; showDate?:boolean
}) {
  const { t, language } = useLocale()
  const { fontScale,width } = useWindowDimensions()
  const role = item.owner ? t('Moj zadatak') : t('Uskačem')
  const previous=item.state==='DONE' || item.state==='CANCELLED'
  const seats = item.covers>1 || (!sameJob && previous && item.covers===1) ? countText('person',item.covers,language) : undefined
  const badge = useAgreementBadge(item,t)
  const Mark = badge.symbol
  const cue = Mark && <View style={sameJob && {marginLeft:'auto'}} accessible={false}
    importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
    <Mark size={19} weight="bold" color={color.green} />
  </View>
  const threads=useContext(ThreadCounts)
  const unread=item.restricted?'':countMark(threads.get(item.applicationId)??0)
  const roleByName=!sameJob && !!item.person && width/Math.max(1,fontScale)>=(compact?360:340)
  const message=!!unread && <View style={sameJob?s.message:s.notice} testID={'unread-'+item.id}>
    <ChatCircleIcon color={color.green} size={17}/>
    <T tone="label" ink={color.green} accessibilityLabel={t('Nepročitane poruke')+' '+unread}>{unread}</T>
  </View>
  const messageByName=sameJob && !!item.person && width/fontScale>=315
  const capacity=item.owner && !item.restricted && !compact && item.capacity==='BUSINESS' ? capacityLabel(item.capacity,t) : undefined
  const unavailable=t('Kontakt nije dostupan')
  const when = item.state==='DONE' ? item.doneAt : item.state==='CANCELLED' ? undefined : item.agreedAt
  const date = showDate && when && <T tone="small" muted>
    {item.state==='DONE' ? t('Završeno') : t('Datum sklapanja')} · {formatDateTime(when,item.task.zone,language)}
  </T>
  // Inside a task there is no status frame. Show the next step with its own person.
  const step=sameJob && item.state!=='ACTIVE' && item.state!=='CANCELLED' &&
    <T tone="label" style={{marginTop:5}} ink={badge.tone==='red'?color.destructive:color.ink}
      accessibilityElementsHidden importantForAccessibility="no-hide-descendants">{badge.label}</T>
  const detail=[seats,capacity].filter(Boolean).join(' · ') || undefined
  const open=()=>router.push('/dogovor/'+item.id)
  if (part && item.person) {
    // One job heading. Each participant has a separate amount, thread and destination.
    const room=width/Math.max(1,fontScale)
    const inline=!unread && room>=372 && item.basis==='TOTAL' && item.amount<100_000_000
    const moveMessage=!!message && room<315
    return <View style={[s.segment,part==='first' && s.begin,part==='last' && s.end]}>
      {part==='first' && <View style={s.sharedFacts}>
        <T tone="card" accessibilityRole="header">{item.task.title}</T>
        <JobFacts job={item.task} hidePrice compact/>
        <View style={s.contacts}>
          <T tone="label" ink={color.green}>{role}</T>
          <TaskPlaces task={item.task}/>
        </View>
      </View>}
      <Rule/>
      <Touch quiet testID={'agreement-'+item.id} onPress={open} style={s.member}>
        <View style={s.grow}>
          <View style={[s.identity,inline && s.inline]}>
            <View style={inline && s.grow}>
              <PersonName person={item.person} detail={detail}
                spokenStatus={item.task.title+', '+role+', '+badge.label}/>
            </View>
            <View style={inline && s.amount}>
              <PriceLine price={item} small showIcon={false} alignEnd={inline}/>
            </View>
          </View>
          {date}
          {moveMessage && message}
        </View>
        {!moveMessage && (message || <CaretRightIcon color={color.secondary} size={18}/>)}
      </Touch>
    </View>
  }
  const frame=sameJob ? s.row : [s.card,statusFrame[badge.tone],width<360&&s.narrow,compact && {padding:15,gap:10,flexGrow:1}]
  const history=<>{date}{item.state==='CANCELLED' && <CancellationInfo item={item}/>}</>
  if (sameJob && item.owner && !item.restricted && item.person) {
    const columns=offerColumns(width,fontScale,item.amount)
    // Each action has one target. A note opens its source, never a different person's terms.
    const person=<Touch quiet testID={'agreement-'+item.id} onPress={open}>
      <PersonName person={item.person} centered={columns} spokenStatus={badge.label}/>
    </Touch>
    const marks=message && cue ? <View style={s.pending}>{message}{cue}</View> : message || cue
    const terms=<Touch quiet onPress={open} accessible={false} focusable={false} importantForAccessibility="no">
      <OfferTerms price={item} covers={item.covers} columns={columns}
        mark={marks || <CaretRightIcon size={18} color={color.secondary}/>}/>
      {step && <View style={columns && {alignItems:'flex-end'}}>{step}</View>}
    </Touch>
    return <View style={s.row} testID="agreement-row">
      <ProviderDisclosure key={item.id+'-'+item.capacity} capacity={item.capacity}
        agreement={{person,named:!!item.person.name,terms,columns}}/>
      {!!item.applicationNote?.trim() && <Touch quiet style={s.excerpt} onPress={()=>router.push('/prijava/'+item.applicationId)}>
        <OfferNote note={item.applicationNote}/>
      </Touch>}
      {history}
    </View>
  }
  const position=!sameJob && <View style={roleByName?s.role:s.contacts}>
    <T tone="label" ink={color.green} style={{maxWidth:'100%'}}>{role}</T>
    <TaskPlaces task={item.task} previous={previous}/>
  </View>
  const participant=item.person ? <PersonName person={item.person} small={compact && (sameJob || item.owner)} prominent={sameJob}
    detail={detail} spokenStatus={sameJob ? badge.label : undefined}
    more={roleByName ? position : messageByName && message}/> :
    <T muted accessibilityLabel={sameJob ? unavailable+', '+badge.label : undefined}>{unavailable}</T>
  return <Touch style={frame} onPress={open} testID={'agreement-'+item.id}>
    {sameJob ? <View style={{gap:4}}>
      {participant}
      {!messageByName && message}
    </View> : <View style={s.labels}>
      <View style={s.title}>
        <T tone="card" accessibilityLabel={item.task.title+', '+badge.label}
          {...cardTitleLayout(fontScale,compact ? 2 : 3,compact && align)}>{item.task.title}</T>
      </View>
      {message}
      {cue}
    </View>}
    {sameJob ? <PriceLine price={item} suffix={cue}/> : <JobFacts job={item.task} compact={compact} agreed={item}/>}
    {step}
    {history}
    {!sameJob && <View style={s.person}>
      <Rule />
      {participant}
      {!roleByName && position}
    </View>}
  </Touch>
})
const s=StyleSheet.create({
  card:{...card,padding:16,gap:11},
  contacts:{flexDirection:'row',flexWrap:'wrap',alignItems:'center',columnGap:6,rowGap:4,minHeight:48},
  count:{flexDirection:'row',alignItems:'center',gap:3,maxWidth:'100%'},
  match:{gap:2,maxWidth:'100%'},
  places:{marginLeft:'auto',alignItems:'flex-end',maxWidth:'100%',gap:1},
  title:{flexGrow:1,flexBasis:150,maxWidth:'100%'},
  notice:{flexDirection:'row',alignItems:'center',gap:4,marginLeft:'auto'},
  segment:{backgroundColor:color.paper,borderLeftWidth:1,borderRightWidth:1,...statusFrame.green,paddingHorizontal:15},
  begin:{borderTopWidth:1,borderTopLeftRadius:22,borderTopRightRadius:22},
  end:{borderBottomWidth:1,borderBottomLeftRadius:22,borderBottomRightRadius:22},
  sharedFacts:{gap:10,paddingTop:14,paddingBottom:13},
  member:{flexDirection:'row',alignItems:'center',gap:7,paddingVertical:14},
  grow:{flex:1,minWidth:0,gap:5},
  identity:{gap:8},
  inline:{flexDirection:'row',alignItems:'center'},
  amount:{maxWidth:'45%'},
  narrow:{padding:13,gap:9},
  row:{gap:8,paddingBottom:15,borderBottomWidth:StyleSheet.hairlineWidth,borderBottomColor:color.line},
  excerpt:{minHeight:48,justifyContent:'center'},
  role:{maxWidth:'38%',alignItems:'flex-end',gap:4},
  person:{gap:10,marginTop:'auto'},
  pending:{flexDirection:'row',alignItems:'center',gap:8},
  message:{flexDirection:'row',alignItems:'center',gap:4,backgroundColor:color.tint,borderRadius:16,paddingHorizontal:8,paddingVertical:3,marginLeft:'auto'},
  labels:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:6,flexWrap:'wrap'},
})
