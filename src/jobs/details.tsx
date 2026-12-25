import { useEffect, useRef, useState, type ComponentRef, type ReactNode, type RefObject } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { type ScrollView, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { ThreadCounts, useActivity } from '@/alerts/use-activity'
import { DotsThreeIcon } from '@/ui/icons'
import { back, Retry, useVisit } from '@/account/shared'
import { AgreementList } from '@/agreements/list'
import { useAccount } from '@/auth/account'
import { useCommand, useRead } from '@/data/requests'
import { useLocale } from '@/i18n'
import { timeAgo } from '@/i18n/quantities'
import { Inbox } from '@/messages/inbox'
import { PublicQuestions } from '@/questions'
import { formatDateTime, localDateTime } from '@/region'
import { validDate } from '@/schedule/dates'
import { Button, IconButton, Notice, Row, T } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Rule, Screen, Sheet } from '@/ui/page'
import { Applications } from './applications'
import { Apply } from './apply'
import { Fact, JobFacts, PersonName, Slots, Tag } from './card'
import { Description } from './description'
import { JobPhotos } from './photos'
import { ownerStops } from './stops'
import { jobState } from './format'
import { applyStatus, taskActions, taskReads, type TaskAction } from './offer'
import { deadlinePassed } from './deadline.ts'
import { useDeadline } from './use-deadline'
import { issue } from './problem'
import { ownerTabs, Sections, type SectionName } from './sections'
import type { Job } from './models'

function TaskOptions({job,visible,close,reload}:{job:Job;visible:boolean;close:()=>void;reload:()=>void}) {
  const {t,language}=useLocale()
  const visit=useVisit()
  const {run,error,pending,clear}=useCommand()
  const [requested,choose]=useState<{action:TaskAction;state:Job['state'];version:number}>()
  const request=(action:TaskAction)=>choose({action,state:job.state,version:job.version})
  const actions=taskActions(job)
  const search=actions.find(action=>action!=='cancel')
  const showMap=job.state==='OPEN' && job.mode==='ON_SITE' && !job.restricted &&
    job.places.length>0 && !deadlinePassed(job.closesAt)
  const confirm=requested && requested.state===job.state && requested.version===job.version && actions.includes(requested.action)
    ? requested.action : undefined
  const heading=!confirm?t('Opcije zadatka'):confirm==='cancel'?t('Otkazujete zadatak?'):
    confirm==='close'?t('Zatvarate prijave?'):t('Ponovo otvarate prijave?')
  const title=(action:TaskAction)=>action==='close'?t('Zatvorite prijave'):action==='reopen'?t('Ponovo otvorite prijave'):t('Otkažite zadatak')
  const text=confirm==='close'?t('Preostale prijave se zatvaraju. Postojeći dogovori ostaju otvoreni.'):
    confirm==='reopen' ? job.closesAt
      ? t('Prijave će biti otvorene do popune mesta, najkasnije do {date}.',{
          date:formatDateTime(job.closesAt,job.zone,language,true),
        })
      : t('Prijave će biti otvorene do popune mesta.')
    : t('Zadatak se uklanja iz pretrage. Sve prijave se zatvaraju. Otkazivanje ne možete poništiti.')
  function go(path:string) { close();router.push(path) }
  async function submit() {
    if (!visible || pending || !confirm || !taskActions(job).includes(confirm)) return
    const current=visit()
    const receipt=await run('tasks.'+confirm,{id:job.id,version:job.version,confirm:true},taskReads)
    if (!current()) return
    if (receipt) close()
    else reload()
  }
  return <Sheet visible={visible} title={heading} testID="task-options"
    scrollFooterOnShortScreen onClose={()=>{if (!pending) close()}}
    footer={confirm && <View style={s.decisions}>
      <Button variant="secondary" testID="task-back" disabled={pending} label={t('Nazad')}
        onPress={()=>{clear();choose(undefined)}}/>
      <Button label={title(confirm)} loading={pending} onPress={submit}
        testID="task-confirm" variant={confirm==='reopen'?'primary':'destructive'}/>
    </View>}>
    {confirm ? <>
      <Fact art="tasks"><T tone="action">{job.title}</T></Fact>
      <T muted>{text}</T>
      {confirm==='reopen' && <T tone="detail" muted>{t('Ranije prijave ostaju zatvorene.')}</T>}
      <Notice text={issue(error,t,language)}/>
    </> : <>
      {showMap &&
        <Row testID="task-map" label={t('Prikažite na mapi')} art="map" onPress={()=>go('/zadaci?selectedId='+job.id)}/>}
      {search && <Row testID={'task-'+search} label={title(search)} art="applications"
        onPress={()=>request(search)}/>}
      <Row testID="task-support" art="support" label={job.mine?t('Pomoć i podrška'):t('Prijavite nepravilnost')}
        onPress={()=>go('/podrska?taskId='+job.id+(job.mine?'&topic=SERVICE':''))}/>
      {actions.includes('cancel') && <>
        <Rule/>
        <Row testID="task-cancel" art="cancelTask" label={title('cancel')} danger onPress={()=>request('cancel')}/>
      </>}
    </>}
  </Sheet>
}

function Overview({job,expired,questionId,scrollRef}: {
  job:Job;expired:boolean;questionId?:string;scrollRef:RefObject<ComponentRef<typeof ScrollView>|null>
}) {
  const {t,language}=useLocale()
  return <Reveal style={s.overview}>
    {job.state!=='OPEN' && <Tag tone="gray" label={jobState(job.state,t)}/>}
    {job.state==='OPEN' && expired && <Tag tone="gray" label={t('Istekao rok')}/>}
    {!!job.mediaIds?.length && <JobPhotos ids={job.mediaIds}/>}
    <T tone="title" accessibilityRole="header">{job.title}</T>
    <JobFacts job={job}/>
    {!job.mine ? <PersonName person={job.owner} detail={timeAgo(job.publishedAt,language,job.zone)}
      more={<Slots job={job}/>} link/>:
      <View style={s.meta}>
        <T style={s.time} muted tone="detail">{timeAgo(job.publishedAt,language,job.zone)}</T><Slots job={job}/>
      </View>}
    <Rule/>
    <Description description={job.description?.trim()===job.title.trim()?null:job.description} handoff={job.handoff}
      places={job.places} exactPlaces={ownerStops(job)}/>
    {!job.restricted && <><Rule/><PublicQuestions job={job} focusId={questionId} scrollRef={scrollRef}/></>}
  </Reveal>
}

type TaskParams={tab?:string;applicationId?:string;questionId?:string}

function Task({job,tab,applicationId,questionId,reload,offline}:TaskParams & {job:Job;reload:()=>void;offline?:ReactNode}) {
  const scrollRef=useRef<ComponentRef<typeof ScrollView>>(null)
  const {t}=useLocale()
  const cache=useQueryClient()
  // The route is the single source of truth on return from an agreement.
  const section=tab==='queue' ? 'applications' : ownerTabs.find(key=>key===tab)??'overview'
  function view(key:SectionName) { router.setParams({tab:key,applicationId:undefined,questionId:undefined}) }
  const focused=useIsFocused()
  const activity=useActivity(focused && job.mine)
  const expired=useDeadline(job.state==='OPEN'||job.state==='CLOSED'?job.closesAt:null,focused)
  // Opening task options must not replace an applicant's suspended draft.
  const [menu,setMenu]=useState<{key:number;version:number|null}>()
  const [panel,setPanel]=useState<{key:number;state:'open'|'closed'|'paused';version:number}>()
  const menuVisible=!offline && focused && menu?.version!=null && menu.version===job.version
  const closeMenu=()=>setMenu(current=>current && {...current,version:null})
  useEffect(()=>{
    if (menu?.version!=null && !menuVisible) closeMenu()
  },[menu,menuVisible])
  function openApplication() {
    if (menuVisible || applyStatus(job)!=='available') return
    setPanel(previous=>({state:'open',version:job.version,
      key:previous?.state==='paused' ? previous.key : (previous?.key??0)+1}))
  }
  const close=()=>setPanel(current=>current && {...current,state:'closed'})
  const current=job.mine?section:'overview'
  function options() {
    if (!visible) setMenu(last=>({key:(last?.key??0)+1,version:job.version}))
  }
  function checkOnReturn(path:string) {
    // Refetch this task when it regains focus, even after a brief visit.
    // A late response from before this visit would mark a stale conflict fresh.
    const query={queryKey:['tasks.get',{id:job.id}],exact:true}
    void cache.cancelQueries(query)
    void cache.invalidateQueries({...query,refetchType:'none'})
    router.push(path)
  }
  const availability=applyStatus(job)
  // A revision returns the applicant to the current task. Only an explicit
  // reopen in this visit may resume typing, never the prior consent to send.
  const timedOut=expired && availability==='closed' && job.state==='OPEN' && !job.restricted && job.free>0
  const visible=!offline && focused && panel?.state==='open' && panel.version===job.version &&
    !menuVisible && (availability==='available'||timedOut)
  const paused=!visible && focused && !!panel && panel.state!=='closed' && availability==='available'
  useEffect(()=>{
    if (!panel || visible) return
    const state=paused?'paused':'closed'
    if (panel.state!==state) setPanel({...panel,state})
  },[panel,visible,paused])
  let footer:ReactNode
  switch (availability) {
    case 'agreed': footer=<Button label={t('Pogledajte dogovor')} onPress={()=>router.push('/dogovor/'+job.agreementId)}/>; break
    case 'applied': footer=<Button label={t('Moja prijava')} onPress={()=>router.push('/prijava/'+job.applicationId)}/>; break
    case 'profile': footer=<Button label={t('Otvorite radni profil')} onPress={()=>checkOnReturn('/radni-profil')}/>; break
    case 'conflict': footer=<>
      <Notice kind="warning" text={t('Termin se preklapa sa aktivnim dogovorom. Lični unos to ne menja.')}/>
      <Button testID="task-schedule" variant="soft" label={t('Pogledajte raspored')} onPress={()=>{
        const day=validDate(job.calendarConflictDate)?job.calendarConflictDate:
          job.startsAt?localDateTime(job.startsAt,job.zone).date:undefined
        checkOnReturn(day?'/raspored?date='+day:'/raspored')
      }}/>
    </>; break
    case 'unavailable': footer=<>
      <Notice kind="warning" text={t('Za ovaj zadatak trenutno ne možete da se prijavite ni privatno ni kao trgovac.')}/>
      <Button testID="task-capacity-help" variant="soft" label={t('Pomoć i podrška')}
        onPress={()=>checkOnReturn('/podrska?taskId='+job.id+'&topic=SERVICE')}/>
    </>; break
    case 'available': footer=<Button testID="apply" label={job.priceMode==='OFFERS'?t('Pošaljite ponudu'):t('Prijavite se za zadatak')}
      onPress={openApplication}/>; break
  }
  const header=job.mine?<Sections current={current} select={view} sections={ownerTabs} options={options}
    counts={{applications:job.pending,agreements:job.agreementCount,messages:activity.byTask.get(job.id)}}/>:undefined
  const page=<Screen header={header} title="" onBack={back} scroll={current==='overview'} scrollRef={scrollRef} footer={footer}
    scrollFooterOnShortScreen={availability==='conflict' || availability==='unavailable'}
    testID="job-detail" arrived={!questionId && !job.restricted && current==='overview'} end={<IconButton plain testID="detail-more" label={t('Opcije')} icon={DotsThreeIcon} onPress={options}/>}>
    {current==='overview' ? <Overview job={job} expired={expired} questionId={questionId} scrollRef={scrollRef}/> : current==='agreements' ? <ThreadCounts.Provider value={activity.byThread}>
        <AgreementList taskId={job.id}/>
      </ThreadCounts.Provider> :
      current==='applications' ? <Applications job={job} focusId={applicationId} expired={expired} queue={tab==='queue' && !applicationId}/> :
      <Inbox taskId={job.id} hasGroup={job.hasGroup}/>}
    {menu && <TaskOptions key={menu.key} job={job} visible={menuVisible}
      close={closeMenu} reload={reload}/>}
  </Screen>
  // Keep the draft mounted across a network retry, but never expose a stale task.
  return <>
    {offline ?? page}
    {panel && <Apply key={panel.key} job={job} visible={visible} paused={paused}
      close={close} reload={reload}/>}
  </>
}

export function JobDetail({id,tab,applicationId,questionId,verify}:TaskParams & {id:string;verify?:boolean}) {
  const {account}=useAccount()
  const focused=useIsFocused()
  // A linked answer or a withdrawal can be newer than a still-fresh cached task.
  const fresh=!!questionId || !!verify
  const result=useRead<Job>('tasks.get',{id},focused,fresh?0:20_000)
  const checking=fresh && !result.isFetchedAfterMount && !result.isError
  const reload=()=>void result.refetch({cancelRefetch:false})
  const fallback=<Screen title="" onBack={back}>
    {(checking ? !result.isPaused : result.isPending)?<ListLoading variant="detail" count={1}/>:<Retry error={result.error} reload={reload}/>}
  </Screen>
  if (checking || result.data?.id!==id) return fallback
  const interrupted=result.isError && result.error && typeof result.error==='object' &&
    'code' in result.error && result.error.code==='NETWORK'
  if (result.isError && (!interrupted || result.data.mine)) return fallback
  return <Task key={account.userId+'-'+id} job={result.data} tab={tab} applicationId={applicationId} questionId={questionId}
    reload={reload} offline={interrupted ? fallback : undefined}/>
}

const s=StyleSheet.create({
  overview:{gap:15},
  decisions:{gap:8},
  meta:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:12,flexWrap:'wrap'},
  time:{flexShrink:1},
})
