import { useEffect, useState } from 'react'
import { FlatList, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { ChatCircleIcon, CheckIcon } from 'phosphor-react-native'
import { back, Retry, useVisit } from '@/account/shared'
import { useCommand, useRead } from '@/data/requests'
import { usePages } from '@/data/pages'
import { useLocale } from '@/i18n'
import { countText, timeAgo } from '@/i18n/quantities'
import { Button, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { card, color } from '@/ui/theme'
import { Fact, JobFacts, PersonName, PriceLine, Tag } from './card'
import { applyState, agreementState } from './format'
import { issue } from './problem'
import { agreementReads, offerActions, taskReads, type OfferAction } from './offer'
import type { Application, Job } from './models'

function OfferLabel({item}: {item:Application}) {
  const {t}=useLocale()
  const state=item.state
  const title=item.agreementState?agreementState(item.agreementState,!item.mine,t):
    state==='DECLINED' && !item.mine ? t('Odbijena') : state==='PENDING' && !item.mine?t('Nova prijava'):applyState(state,t)
  return <Tag label={title} tick={state==='SELECTED'} tone={state==='SELECTED'||state==='PENDING'?'green':'gray'}/>
}

function Candidate({item,job}: {item:Application;job:Job}) {
  const {t,language}=useLocale()
  const amount=item.selectionAmount??item.amount
  return <Touch testID={'candidate-'+item.id} style={[card,s.item]} onPress={()=>
    router.push(item.agreementId?'/dogovor/'+item.agreementId:'/prijava/'+item.id)}>
    {item.worker?<PersonName person={item.worker} detail={timeAgo(item.appliedAt,language,job.zone)} />:
      <T muted>{t('Kontakt nije dostupan')}</T>}
    {!item.blocked && <>
      <PriceLine price={{...item,amount}} small suffix={job.people>1?
        <T tone="small" muted>· {countText('person',item.covers,language)}</T>:undefined}/>
      {!!item.note && <T numberOfLines={3}>{item.note}</T>}
    </>}
    {item.state!=='PENDING' && <OfferLabel item={item}/>}
  </Touch>
}

export function Applications({job,focusId}: {job:Job;focusId?:string}) {
  const {t}=useLocale()
  const result=usePages<Application>('applications.list',{taskId:job.id},
    last=>({before:last.appliedAt,beforeId:last.id}))
  const page=result.items
  const position=focusId?page.findIndex(x=>x.id===focusId):-1
  const items=position>0?[page[position],...page.slice(0,position),...page.slice(position+1)]:page
  if (result.isPending) return <ListLoading/>
  if (result.isError&&!result.isFetchNextPageError) return <Retry error={result.error} reload={()=>void result.refetch()}/>
  return <Reveal style={{flex:1}}>
    <FlatList data={items} keyExtractor={x=>x.id} testID="candidates" contentContainerStyle={s.list}
      ListHeaderComponent={focusId && position<0 ? <LinkButton label={t('Pogledajte prijavu')}
        onPress={()=>router.push('/prijava/'+focusId)} />:undefined}
      onRefresh={()=>void result.refetch()} refreshing={result.isRefetching}
      onEndReached={result.more} onEndReachedThreshold={.4}
      ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
        <Retry error={result.error} reload={()=>void result.fetchNextPage()}/>:undefined}
      ListEmptyComponent={<Empty art="applications" title={t('Još nema prijava')}/>}
      renderItem={({item})=><Candidate item={item} job={job}/>}/>
  </Reveal>
}

function ConfirmOffer({item,action,visible,close,reload}: {
  item:Application;action:OfferAction;visible:boolean;close:()=>void;reload:()=>void
}) {
  const {t,language}=useLocale()
  const visit=useVisit()
  const {run,pending,error}=useCommand()
  const select=action==='select'
  const cancel=action==='withdraw'
  const label=select?t('Potvrdite dogovor'):cancel?t('Povucite prijavu'):t('Odbijte prijavu')
  const person=item.blocked?null:item.mine?item.task?.owner:item.worker
  const submit=async()=>{
    if (!visible || pending || !offerActions(item).includes(action)) return
    const current=visit()
    const result=await run('applications.'+action,{id:item.id,version:item.version,
      ...(select?{taskVersion:item.taskVersion,amount:item.selectionAmount,confirm:true}:{})},
      select?agreementReads:taskReads)
    if (!current()) return
    if (!result) {reload();return}
    close()
    if (select) router.replace('/dogovor/'+result.id)
    else back()
  }
  return <Sheet visible={visible} title={label} onClose={()=>{if (!pending) close()}}
    footer={<Button testID="confirm-offer" label={label} loading={pending} variant={select?'primary':'destructive'} onPress={submit}/>}>
    {!!item.task && <Fact art="applications"><T tone="action">{item.task.title}</T></Fact>}
    {person && <PersonName person={person} detail={countText('person',item.covers,language)}/>}
    {select ? <>
      <View style={s.quote}><PriceLine price={{...item,amount:item.selectionAmount}}/></View>
      {item.task?.mode==='ON_SITE' && <Fact art="pin" small>
        <T muted tone="detail">{t('Izabrana osoba će videti tačnu lokaciju.')}</T>
      </Fact>}
    </> : <Notice kind="warning" text={cancel?t('Za ovaj zadatak se ne možete ponovo prijaviti.'):
      t('Ovu prijavu kasnije ne možete prihvatiti.')}/>}
    <Notice text={issue(error,t,language)}/>
    <LinkButton label={t('Odustanite')} style={s.middle} onPress={close} disabled={pending}/>
  </Sheet>
}

export function ApplicationDetail({id}: {id:string}) {
  const {t,language}=useLocale()
  const focused=useIsFocused()
  const result=useRead<Application>('applications.get',{id},focused)
  const [action,choose]=useState<{
    key:number;id:string;version:number;taskVersion:number;blocked:boolean
    amount:number|null;name:OfferAction;visible:boolean
  }>()
  useEffect(()=>{
    if (!focused) choose(undefined)
  },[focused])
  const present=(item:Application,name:OfferAction)=>choose(previous=>({
    key:(previous?.key??0)+1,id:item.id,version:item.version,taskVersion:item.taskVersion,
    amount:item.selectionAmount,blocked:item.blocked,name,visible:true,
  }))
  const close=()=>choose(current=>current && {...current,visible:false})
  const item=result.data
  const reload=()=>void result.refetch({cancelRefetch:false})
  if (!item || result.isError) return <Screen title={t('Prijava')} onBack={back}>
    {result.isPending?<ListLoading variant="detail" count={1}/>:<Retry error={result.error} reload={reload}/>}
  </Screen>
  const job=item.task
  const person=item.mine?job?.owner:item.worker
  const available=offerActions(item)
  const contact=!item.blocked&&!!person
  const seats=job && job.people>1?countText('person',item.covers,language):undefined
  const agreed={...item,amount:item.selectionAmount??item.amount}
  const current=action?.id===item.id && action.version===item.version && action.taskVersion===item.taskVersion &&
    action.blocked===item.blocked && action.amount===item.selectionAmount && available.includes(action.name)
  const chat=()=>router.push('/razgovor/'+id)
  return <Screen title={item.mine?t('Moja prijava'):t('Prijava')} onBack={back} testID="application"
    end={contact?<IconButton testID="application-chat" plain icon={ChatCircleIcon} onPress={chat} label={t('Poruke')}/>:undefined}
    footer={item.agreementId ? <Button label={t('Pogledajte dogovor')} onPress={()=>router.replace('/dogovor/'+item.agreementId)}/>:
      available.length ? <>
        {available.includes('select') && <Button testID="offer-select" icon={CheckIcon} label={t('Izaberite osobu')}
          onPress={()=>present(item,'select')}/>}
        {available.includes('withdraw') && <LinkButton testID="offer-withdraw" style={{alignSelf:'center'}} danger label={t('Povucite prijavu')}
          onPress={()=>present(item,'withdraw')}/>}
        {available.includes('decline') && <LinkButton testID="offer-decline" style={{alignSelf:'center'}} danger label={t('Odbijte prijavu')}
          onPress={()=>present(item,'decline')}/>}
      </>:undefined}>
    <Reveal style={{gap:16}}>
      {(item.mine||item.state!=='PENDING') && <OfferLabel item={item}/>}
      {!!job && <T tone="title" accessibilityRole="header">{job.title}</T>}
      {person ? <PersonName person={person} link detail={seats}/> : <T muted>{t('Kontakt nije dostupan')}</T>}
      {job && <JobFacts job={job} agreed={agreed} minimum={item.selectionAmount==null ? item.minimum : undefined}/>}
      {!item.mine && contact && <T muted tone="detail">{item.capacity==='PRIVATE'?t('Privatno lice'):t('Poslovni korisnik')}</T>}
      {!item.blocked && !!item.note && <View style={s.message}>
        <Fact art="chat" small><T tone="action">{t('Poruka uz prijavu')}</T></Fact>
        <T selectable>{item.note}</T>
      </View>}
      {job && <>
        <Rule/>
        <Row art="document" label={t('Pogledajte zadatak')} testID="application-open-job" onPress={()=>router.push('/zadatak/'+job.id)}/>
      </>}
      {action?.visible && !current && <Notice kind="warning" text={t('Podaci su se promenili. Proverite prijavu.')}/>}
    </Reveal>
    {action && current && <ConfirmOffer key={action.key} item={item} action={action.name}
      visible={action.visible && focused} close={close} reload={reload}/>}
  </Screen>
}
const s=StyleSheet.create({
  item:{padding:17,gap:13},
  middle:{alignSelf:'center'},
  quote:{backgroundColor:color.tint,paddingVertical:12,paddingHorizontal:14,borderRadius:16},
  message:{backgroundColor:color.wash,padding:14,borderRadius:17,gap:8},
  list:{paddingHorizontal:19,paddingVertical:18,gap:14,maxWidth:760,alignSelf:'center',width:'100%',flexGrow:1},
})
