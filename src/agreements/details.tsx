import { useEffect, useState, useSyncExternalStore } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { ProviderDisclosure } from '@/account/service-capacity'
import { StyleSheet, View } from 'react-native'
import { router, useIsFocused, useNavigation } from 'expo-router'
import { useActivity } from '@/alerts/use-activity'
import { countMark } from '@/alerts/activity'
import {
  ArrowBendUpLeftIcon, ChatCircleIcon, ClockCounterClockwiseIcon,
  FlagIcon, HandshakeIcon, InfoIcon, XCircleIcon,
} from '@/ui/icons'
import { back, Retry } from '@/account/shared'
import { useRead } from '@/data/requests'
import { useLocale, type Translator } from '@/i18n'
import { JobFacts, PersonName } from '@/jobs/card'
import { Description } from '@/jobs/description'
import { agreementState } from '@/jobs/format'
import { agreementStops } from '@/jobs/stops'
import { ownerTabs, Sections, workerTabs, type SectionName } from '@/jobs/sections'
import { useDeadline } from '@/jobs/use-deadline'
import { Room } from '@/messages/room'
import { formatDateTime } from '@/region'
import { Button, IconButton, LinkButton, Row, T } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Rule, Screen, Sheet } from '@/ui/page'
import { Art } from '@/ui/art'
import { color } from '@/ui/theme'
import { ActionSheet, actionLabel } from './action'
import { AgreementTag, CancellationInfo } from './card'
import { agreementAccess, detailFreshness, hideAgreement, observeAccess } from './refresh'
import { actions, decisionDeadline, type AgreementAction, type AgreementDetail, type AgreementEvent } from './models'

function past(e:AgreementEvent,t:Translator) {
  switch (e.kind) {
    case 'SELECTED': return t('Dogovor otvoren')
    case 'SUBMITTED': return t('Prijavljen završetak')
    case 'CONFIRMED': return t('Završetak potvrđen')
    case 'AUTO_CONFIRMED': return t('Rok za proveru je istekao')
    case 'PROBLEM': return t('Prijavljen problem')
    case 'CANCELLED': return t('Saradnja prekinuta')
    case 'CANCEL_PROPOSED': return t('Predložen prekid')
    case 'CANCEL_DECLINED': return t('Predlog odbijen')
    case 'CANCEL_ACCEPTED': return t('Sporazumni prekid')
    case 'CANCEL_RETRACTED': return t('Predlog povučen')
    case 'CANCEL_EXPIRED': return t('Predlog istekao')
  }
}

function History({g}: {g:AgreementDetail}) {
  const {t,language}=useLocale()
  return <View style={{gap:18}}>
    {g.events.slice().reverse().map((e,index)=>
      <View key={index} style={s.event}>
        <View style={s.dot}/>
        <View style={{gap:5,flex:1}}>
          <T tone="action">{past(e,t)}</T>
          <T tone="small" muted>
            {e.mine==null?'':(e.mine?t('Vi'):g.person?.name||t('Bivši korisnik'))+' · '}
            {formatDateTime(e.kind==='SELECTED' ? g.agreedAt : e.at,g.task.zone,language)}
          </T>
          {!!e.detail && <T selectable>{e.detail}</T>}
        </View>
      </View>)}
  </View>
}

function Status({g}: {g:AgreementDetail}) {
  const {t,language}=useLocale()
  const format=(at:string)=>formatDateTime(at,g.task.zone,language)
  const last=g.events[g.events.length-1]
  if (g.state==='ACTIVE') return null
  const pending=g.state==='AWAITING'
  const decision=g.state==='CANCEL_PENDING'
  const clock=pending?g.dueAt:decision?g.cancelUntil:g.mayReview?g.reviewUntil:null
  const problem=g.state==='PROBLEM'
  const heading=decision && g.cancelByMe!=null
    ? g.cancelByMe?t('Poslali ste predlog prekida'):t('Odgovorite na predlog prekida')
    : decision || pending ? agreementState(g.state,g.owner,t) : undefined
  let text: string | undefined
  if (problem) text=g.owner
    ? t('Sačekajte da druga strana prijavi završetak, pa proverite posao.')
    : t('Kad završite posao, zatražite potvrdu od osobe koja je objavila zadatak.')
  else if (pending) {
    if (g.dueAt) text=t('Ako do tada nema primedbe, aplikacija označava dogovor kao završen.')
    else text=g.owner
      ? t('Proverite posao. Posle primedbe samo vi možete potvrditi završetak.')
      : t('Posle primedbe nema automatskog završetka. Čeka se potvrda autora zadatka.')
  } else if (g.autoDone) text=t('Rok za proveru je istekao')
  if (g.state==='DONE' && !text && !clock) return <AgreementTag item={g} detail/>
  return <View style={s.status}>
    {heading ? <T tone="action" accessibilityRole="header" accessibilityLiveRegion="polite">{heading}</T>
      : <AgreementTag item={g} detail/>}
    {clock && <T tone="detail" muted>{g.mayReview?t('Ocenite do {date}',{date:format(clock)}):
      t('Rok za odgovor je {date}',{date:format(clock)})}</T>}
    {g.state==='CANCELLED' && <CancellationInfo item={g} detail/>}
    {text && <T muted tone="detail">{text}</T>}
    {(problem || (pending && !g.dueAt)) && <LinkButton testID="agreement-problem-help"
      style={{alignSelf:'flex-start'}} label={t('Pomoć i podrška')}
      onPress={()=>router.push('/podrska?agreementId='+g.id+'&topic=SERVICE')}/>}
    {!!last?.detail && (pending || problem || decision) && <T selectable>{last.detail}</T>}
  </View>
}

function Opinions({g}: {g:AgreementDetail}) {
  const {t}=useLocale()
  return <>{g.reviews.map(item=><View key={item.at} style={{gap:5}}>
    <View style={s.line}>
      <Art name="rating" size={19}/>
      <T tone="action">{item.score} / 5</T>
      <T tone="detail" muted style={{flex:1}}>{item.mine?t('Vaša ocena'):g.person?.name||t('Bivši korisnik')}</T>
      {!item.mine && g.person?.id && <IconButton icon={FlagIcon} size={19} plain label={t('Prijavite ocenu')}
        onPress={()=>router.push('/podrska?reviewId='+g.id+'&authorId='+g.person?.id)}/>}
    </View>
    {!!item.comment && <T>{item.comment}</T>}
    {!item.published && <T tone="small" muted>{t('Ocena još nije javna.')}</T>}
  </View>)}</>
}

type Panel='history'|'menu'|'ending'|AgreementAction

function Detail({g,section,choose,reload,access}:{
  g:AgreementDetail;access:ReturnType<typeof agreementAccess>|'checking'
  section:SectionName;choose:(value:SectionName)=>void;reload:()=>void
}) {
  const {t}=useLocale()
  const [selected,setSelected]=useState<{panel:Panel;version:number}>()
  const open=(panel:Panel)=>setSelected({panel,version:g.version})
  const close=()=>setSelected(undefined)
  // A refreshed proposal must never inherit the confirmation of an older one.
  const panel=selected?.version===g.version ? selected.panel : undefined
  const job=g.task
  const dateActive=g.state!=='CANCELLED'&&g.state!=='DONE'
  const owner=g.owner
  const navigation=useNavigation()
  const activity=useActivity(access==='active' && !g.restricted)
  const unreadDirect=g.restricted ? undefined : activity.byThread.get(g.applicationId)
  const groupCount=g.hasGroup ? activity.byThread.get(g.taskId) : undefined
  const messages=owner ? activity.byTask.get(g.taskId) : unreadDirect
  function go(path:string){close();router.push(path)}
  function select(key:SectionName) {
    if (!owner) {choose(key);return}
    const path='/zadatak/'+g.taskId+'?tab='+key
    const stack=navigation.getState()
    const previous=stack?.routes[stack.index-1]
    // Reuse only the adjacent task. An earlier task may sit behind the inbox.
    if (previous?.name==='zadatak/[id]' && previous.params && 'id' in previous.params && previous.params.id===g.taskId) {
      router.dismissTo(path)
    } else router.replace(path)
  }
  const heading=(menu?:()=>void)=><Sections current={owner?'agreements':g.restricted?'overview':section} select={select}
    sections={owner?ownerTabs:g.restricted?['overview']:workerTabs} options={menu} counts={{messages}}/>
  const expired=useDeadline(decisionDeadline(g),access!=='hidden')
  const steps=actions(g)
  const direct=steps.filter(a=>['submit','review','confirm','accept','decline','object'].includes(a) &&
    (a!=='object'||g.state==='AWAITING'))
  const other=steps.filter(a=>!direct.includes(a))
  const canCancel=steps.includes('cancel')
  const chooseEnding=canCancel && steps.includes('propose')
  // Keep a typed review available to its author until they close it.
  const reviewExpired=expired && panel==='review' && g.state==='DONE' && g.mayReview
  const action=panel && panel!=='menu' && panel!=='history' && panel!=='ending' && (steps.includes(panel)||reviewExpired)?panel:undefined
  const person=g.person ? <PersonName person={g.person} link prominent/> : <T muted>{t('Kontakt nije dostupan')}</T>
  const group=g.hasGroup?<Row icon={ChatCircleIcon} testID="agreement-group" label={t('Zajednički razgovor')}
    detail={groupCount?t('Nepročitane poruke')+' · '+countMark(groupCount):undefined}
    onPress={()=>go('/razgovor/'+g.taskId)}/>:undefined
  if (!owner && section==='messages' && !g.restricted) {
    return <Room id={g.applicationId} navigation={heading} groupId={g.hasGroup?g.taskId:undefined}/>
  }
  return <Screen testID="agreement-detail" arrived={access==='active' && !g.restricted} scrollFooterOnShortScreen header={heading(()=>open('menu'))}
    footer={direct.length?<>{direct.map((step,i)=>{
      const label=actionLabel(step,g,t)
      return i===0?<Button key={step} label={label} testID={'step-'+step}
        onPress={()=>open(step)}/>:<LinkButton key={step} label={label} testID={'step-'+step}
          style={{alignSelf:'center'}} onPress={()=>open(step)}/>
    })}</>:undefined}>
    <Reveal style={{gap:17}}>
      {expired ? <View style={[s.line,{flexWrap:'wrap'}]}>
        <AgreementTag item={g} detail/>
        {g.state==='CANCEL_PENDING' && <LinkButton label={t('Osvežite prikaz')} onPress={reload} disabled={access!=='active'}/>}
      </View> : <Status g={g}/>}
      <T tone="title" accessibilityRole="header">{job.title}</T>
      {g.restricted ? person : <ProviderDisclosure key={g.id+'-'+owner+'-'+g.capacity}
        capacity={g.capacity} mine={!owner} agreement={{person,named:!!g.person?.name}}/>}
      <JobFacts job={job} agreed={g} covers={g.covers} timeAction={dateActive ? {
        testID:'agreement-schedule',label:t('Lični unos u rasporedu'),onPress:()=>go('/raspored?agreementId='+g.id),
      }:undefined}/>
      {owner&&!g.restricted && <Button icon={ChatCircleIcon} variant="soft" label={t('Privatan razgovor')+(unreadDirect?' · '+countMark(unreadDirect):'')}
        testID="agreement-private" onPress={()=>go('/razgovor/'+g.applicationId)}/>}
      {group}
      {g.reviews.length>0 && <><Rule/><Opinions g={g}/></>}
      <Rule/>
      <Description description={g.description?.trim()===job.title.trim()?null:g.description} mediaIds={g.mediaIds}
        places={access==='hidden'||access==='offline'?[]:job.places} exactPlaces={agreementStops(g,access==='active')}
        checkingPlaces={access==='checking' && dateActive && !g.restricted && job.mode==='ON_SITE'}/>
      {access==='offline' && job.mode==='ON_SITE' && <T muted tone="detail">{t('Proverite vezu sa internetom.')}</T>}
      <Rule/>
      <View>
        <Row icon={ClockCounterClockwiseIcon} label={t('Tok dogovora')} onPress={()=>open('history')}/>
        {canCancel && <Row testID="agreement-ending" icon={XCircleIcon}
          label={chooseEnding?t('Prekid dogovora'):t('Jednostrani prekid')}
          detail={chooseEnding?t('Sporazumni ili jednostrani'):undefined}
          onPress={()=>open(chooseEnding?'ending':'cancel')}/>}
      </View>
    </Reveal>
    <Sheet visible={panel==='history'} onClose={close} title={t('Tok dogovora')}><History g={g}/></Sheet>
    <Sheet visible={panel==='ending' && chooseEnding} testID="ending-options" onClose={close} title={t('Prekid dogovora')}>
      <View>
        <Row testID="ending-propose" icon={HandshakeIcon} label={t('Sporazumni prekid')}
          detail={t('Dogovor prestaje ako druga strana prihvati predlog.')} onPress={()=>open('propose')}/>
        <Row testID="ending-cancel" icon={XCircleIcon} danger label={t('Jednostrani prekid')}
          detail={t('Dogovor prestaje čim potvrdite prekid.')} onPress={()=>open('cancel')}/>
      </View>
    </Sheet>
    <Sheet visible={panel==='menu'} onClose={close} title={t('Opcije')}>
      <View>
        {other.map(step=><Row key={step} testID={'step-'+step}
          icon={step==='cancel'?XCircleIcon:step==='propose'?HandshakeIcon:step==='retract'?ArrowBendUpLeftIcon:InfoIcon}
          danger={step==='cancel'} label={actionLabel(step,g,t)} onPress={()=>open(step)}/>)}
        <Row icon={FlagIcon} label={t('Prijavite problem podršci')} onPress={()=>go('/podrska?agreementId='+g.id)}/>
      </View>
    </Sheet>
    {action && <ActionSheet key={action} action={action} g={g} close={close} reload={reload}/>}
  </Screen>
}

export function AgreementPage({id,tab}: {id:string;tab?:string}) {
  const {t}=useLocale()
  const cache=useQueryClient()
  const focused=useIsFocused()
  const status=useSyncExternalStore(observeAccess,agreementAccess,agreementAccess)
  const access=focused?status:'hidden'
  const enabled=access==='active'
  // A transient error removes the private detail tree. Retain only the
  // requested tab so the authorized response restores the user's place.
  const [section,choose]=useState<SectionName>(tab==='messages'?'messages':'overview')
  useEffect(()=>choose(tab==='messages'?'messages':'overview'),[id,tab])
  const result=useRead<AgreementDetail>('agreements.get',{id},enabled,detailFreshness(cache,id))
  useEffect(()=>{
    if (!enabled) hideAgreement(cache,id)
    else return ()=>hideAgreement(cache,id)
  },[cache,id,enabled])
  useEffect(()=>{if (result.data?.restricted) choose('overview')},[result.data?.restricted])
  const reload=()=>void result.refetch({cancelRefetch:false})
  if (!result.data || result.data.id!==id || result.isError) return <Screen title={t('Dogovor')} onBack={back}>
    {access==='offline'?<Empty title={t('Proverite vezu sa internetom.')}/>:
      result.isPending||result.isFetching?<ListLoading variant="detail" count={1}/>:<Retry error={result.error} reload={reload}/>}
  </Screen>
  return <Detail g={result.data} section={section} choose={choose} reload={reload}
    access={access==='active' && result.fetchStatus!=='idle'?'checking':access}/>
}

const s=StyleSheet.create({
  status:{gap:6,paddingBottom:15,borderBottomWidth:StyleSheet.hairlineWidth,borderBottomColor:color.line},
  event:{flexDirection:'row',alignItems:'flex-start',gap:12},
  dot:{width:8,height:8,borderRadius:5,backgroundColor:color.green,marginTop:6},
  line:{flexDirection:'row',alignItems:'center',gap:8},
})
