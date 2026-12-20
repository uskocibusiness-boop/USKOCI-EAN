import { useEffect, useState, type ReactNode } from 'react'
import { View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { ArrowsClockwiseIcon, DotsThreeIcon, FlagIcon, MapPinIcon, XCircleIcon } from 'phosphor-react-native'
import { back, Retry, useVisit } from '@/account/shared'
import { AgreementList } from '@/agreements/list'
import { useCommand, useRead } from '@/data/requests'
import { useLocale } from '@/i18n'
import { timeAgo } from '@/i18n/quantities'
import { Inbox } from '@/messages/inbox'
import { PublicQuestions } from '@/questions'
import { Button, IconButton, Notice, Row, T } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Rule, Screen, Sheet } from '@/ui/page'
import { Applications } from './applications'
import { Apply } from './apply'
import { JobFacts, PersonName, Slots, Tag } from './card'
import { Description } from './description'
import { jobState } from './format'
import { applyStatus, taskAction, taskReads, type TaskAction } from './offer'
import { issue } from './problem'
import { ownerTabs, Sections, type SectionName } from './sections'
import type { Job } from './models'

function TaskOptions({job,close,reload}:{job:Job;close:()=>void;reload:()=>void}) {
  const {t,language}=useLocale()
  const visit=useVisit()
  const {run,error,pending}=useCommand()
  const [confirm,choose]=useState<TaskAction>()
  const action=taskAction(job)
  const title=action==='close'?t('Zatvorite prijave'):action==='reopen'?t('Ponovo otvorite prijave'):t('Otkažite zadatak')
  const text=action==='close'?t('Dogovori ostaju na snazi. Preostale prijave se zatvaraju.'):
    action==='reopen'?t('Zadatak će biti vidljiv dok ima slobodnih mesta i traje rok.'):
      t('Zadatak se uklanja iz pretrage. Sve prijave se zatvaraju.')
  function go(path:string) { close();router.push(path) }
  async function submit() {
    if (!confirm || confirm!==action) return
    const current=visit()
    const receipt=await run('tasks.'+confirm,{id:job.id,version:job.version,confirm:true},taskReads)
    if (!current()) return
    if (receipt) close()
    else reload()
  }
  return <Sheet visible title={confirm?title:t('Opcije')} testID="task-options" onClose={()=>{if (!pending) close()}}
    footer={confirm && <Button label={title} loading={pending} disabled={confirm!==action} onPress={submit}
      testID="task-confirm" variant={confirm==='reopen'?'primary':'destructive'}/>}>
    {confirm ? <>
      <T tone="action">{job.title}</T><T>{text}</T>
      <Notice text={issue(error,t,language)}/>
    </> : <>
      {job.state==='OPEN' && job.mode==='ON_SITE' &&
        <Row label={t('Prikažite na mapi')} icon={MapPinIcon} onPress={()=>go('/zadaci?selectedId='+job.id)}/>}
      {action && <Row testID={'task-'+action} label={title} icon={action==='reopen'?ArrowsClockwiseIcon:XCircleIcon}
        danger={action==='cancel'} onPress={()=>choose(action)}/>}
      {!job.mine && <Row icon={FlagIcon} label={t('Prijavite zadatak')} onPress={()=>go('/podrska?taskId='+job.id)}/>}
      {job.mine && <Row art="support" label={t('Pomoć i podrška')} onPress={()=>go('/podrska?taskId='+job.id)}/>}
    </>}
  </Sheet>
}

function Overview({job}: {job:Job}) {
  const {t,language}=useLocale()
  return <Reveal style={{gap:17}}>
    {job.state!=='OPEN' && <Tag tone="gray" label={jobState(job.state,t)}/>}
    <T tone="title" accessibilityRole="header">{job.title}</T>
    <JobFacts job={job}/>
    {!job.mine ? <PersonName person={job.owner} detail={timeAgo(job.publishedAt,language,job.zone)}
      more={<Slots job={job}/>} link/>:
      <View style={{flexDirection:'row',justifyContent:'space-between',gap:12,alignItems:'center'}}>
        <T muted tone="detail">{timeAgo(job.publishedAt,language,job.zone)}</T><Slots job={job}/>
      </View>}
    <Rule/>
    <Description description={job.description?.trim()===job.title.trim()?null:job.description} handoff={job.handoff} mediaIds={job.mediaIds}
      places={job.places} exactPlaces={job.mine?job.exactPlaces:null}/>
    {!job.restricted && <><Rule/><PublicQuestions job={job}/></>}
  </Reveal>
}

function Task({job,tab,applicationId,reload}:{job:Job;tab?:string;applicationId?:string;reload:()=>void}) {
  const {t}=useLocale()
  const initial=ownerTabs.find(key=>key===tab)??'overview'
  const [section,view]=useState<SectionName>(initial)
  const [menu,show]=useState(false)
  const [applying,apply]=useState(false)
  const current=job.mine?section:'overview'
  useEffect(()=>view(initial),[initial,applicationId])
  const options=()=>show(true)
  const availability=applyStatus(job)
  let footer:ReactNode
  switch (availability) {
    case 'agreed': footer=<Button label={t('Pogledajte dogovor')} onPress={()=>router.push('/dogovor/'+job.agreementId)}/>; break
    case 'applied': footer=<Button label={t('Moja prijava')} onPress={()=>router.push('/prijava/'+job.applicationId)}/>; break
    case 'profile': footer=<Button label={t('Otvorite radni profil')} onPress={()=>router.push('/radni-profil')}/>; break
    case 'conflict': footer=<Notice kind="warning" text={t('Termin se preklapa sa već dogovorenim poslom.')}/>; break
    case 'unavailable': footer=<Notice kind="warning" text={t('Proverite u kom svojstvu možete da radite ovaj posao.')}/>; break
    case 'available': footer=<Button testID="apply" label={job.priceMode==='OFFERS'?t('Pošaljite ponudu'):t('Prijavite se za zadatak')}
      onPress={()=>apply(true)}/>; break
  }
  const header=job.mine?<Sections current={current} select={view} sections={ownerTabs} options={options}
    counts={{applications:job.pending,agreements:job.agreementCount}}/>:undefined
  return <Screen header={header} title={t('Zadatak')} onBack={back} scroll={current==='overview'} footer={footer}
    testID="job-detail" end={<IconButton plain testID="detail-more" label={t('Opcije')} icon={DotsThreeIcon} onPress={options}/>}>
    {current==='overview' ? <Overview job={job}/> : current==='agreements' ? <AgreementList taskId={job.id}/> :
      current==='applications' ? <Applications job={job} focusId={applicationId}/> :
      <Inbox taskId={job.id} starter={job.hasGroup?<View style={{paddingHorizontal:20}}>
        <Row testID="task-group" label={t('Zajednički razgovor')} art="people" onPress={()=>router.push('/razgovor/'+job.id)}/>
      </View>:undefined}/>}
    {menu && <TaskOptions job={job} close={()=>show(false)} reload={reload}/>}
    {applying && availability==='available' && <Apply job={job} close={()=>apply(false)} reload={reload}/>}
  </Screen>
}

export function JobDetail({id,tab,applicationId}:{id:string;tab?:string;applicationId?:string}) {
  const {t}=useLocale()
  const focused=useIsFocused()
  const result=useRead<Job>('tasks.get',{id},focused,20_000)
  const reload=()=>void result.refetch({cancelRefetch:false})
  if (!result.data || result.isError) return <Screen title={t('Zadatak')} onBack={back}>
    {result.isPending?<ListLoading variant="detail" count={1}/>:<Retry error={result.error} reload={reload}/>}
  </Screen>
  return <Task job={result.data} tab={tab} applicationId={applicationId} reload={reload}/>
}
