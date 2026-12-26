import { memo, useEffect, useMemo, useRef, useState } from 'react'
import { FlatList, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useQueryClient } from '@tanstack/react-query'
import { CaretDownIcon, CaretRightIcon, ChatCircleIcon, CheckCircleIcon, CheckIcon, CircleIcon, SortAscendingIcon } from '@/ui/icons'
import { accountId } from '@/account/logic'
import { capacityLabel, ProviderDisclosure } from '@/account/service-capacity'
import { PersonDialog } from '@/account/person-dialog'
import { back, Retry, useVisit } from '@/account/shared'
import { useAccount } from '@/auth/account'
import { useCommand, useRead } from '@/data/requests'
import { usePages } from '@/data/pages'
import { useLocale, type Translator } from '@/i18n'
import { countText, timeAgo } from '@/i18n/quantities'
import { Button, IconButton, LinkButton, Notice, Row, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen, Sheet } from '@/ui/page'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { applicantShortcut, orderedApplicants, type ApplicantOrder } from './applicant-order'
import { ownSubmission } from './application-history'
import { Fact, JobFacts, MyApplicationTerms, OfferNote, OfferTerms, PersonName, PriceLine, Tag, TeamSize, offerColumns } from './card'
import { applicationBadge, applicationPrice, candidateBadge, submittedLabel } from './format'
import { issue } from './problem'
import { agreementReads, offerActions, offerSnapshot, sameOffer, selectionBody, taskReads, type OfferAction } from './offer'
import { useDeadline } from './use-deadline'
import type { Application, Job } from './models'

const Candidate=memo(function Candidate({item,job,linked,expired}: {item:Application;job:Job;linked:boolean;expired:boolean}) {
  const {t,language}=useLocale()
  const {price,minimum}=applicationPrice(item)
  const {width,fontScale}=useWindowDimensions()
  const columns=offerColumns(width,fontScale,price.amount??item.amount,minimum)
  const status=candidateBadge(item,job.state,expired,t)
  const badge=status ?? applicationBadge(item,t)
  const open=()=>router.push(item.agreementId?'/dogovor/'+item.agreementId:'/prijava/'+item.id)
  const worker=!item.blocked && item.worker
  const chosen=item.state==='SELECTED' && (!item.agreementState || item.agreementState==='ACTIVE')
  const person=worker ? <Touch quiet onPress={open} testID={'candidate-person-'+item.id}>
    <PersonName person={worker} spokenStatus={badge.label} centered={columns}/>
  </Touch> : <T muted>{t('Kontakt nije dostupan')}</T>
  const terms=!item.blocked && <Touch quiet testID={'candidate-'+item.id} onPress={open}>
    <OfferTerms price={price} minimum={minimum} covers={item.covers} columns={columns}
      mark={chosen ? <CheckCircleIcon size={21} weight="fill" color={color.green}/> :
        <CaretRightIcon size={18} color={color.secondary}/>}/>
  </Touch>
  return <View style={[s.item,linked && s.linked]}>
    {item.blocked ? person : <ProviderDisclosure key={item.id+item.capacity} capacity={item.capacity}
      agreement={{person,named:!!worker && !!worker.name,terms,columns}}/>}
    {!item.blocked && !!item.note?.trim() &&
      <Touch quiet style={s.excerpt} testID={'candidate-note-'+item.id} onPress={()=>router.push('/prijava/'+item.id)}>
        <OfferNote note={item.note}/>
      </Touch>}
    <View style={s.sent}>
      {status && !chosen && <Tag {...status}/>}
      <T tone="small" muted>{timeAgo(item.appliedAt,language,job.zone)}</T>
    </View>
  </View>
})

function orderLabel(order:ApplicantOrder,t:Translator) {
  if (order==='PRICE') return t('Najniža cena prvo')
  if (order==='RATING') return t('Najviša ocena prvo')
  return t('Najpre podnete')
}

const choices:ApplicantOrder[]=['SUBMITTED','PRICE','RATING']

export function Applications({job,focusId,expired,queue}: {job:Job;focusId?:string;expired:boolean;queue?:boolean}) {
  const {t,language}=useLocale()
  const focused=useIsFocused()
  const list=useRef<FlatList<Application>>(null)
  const dragged=useRef(false)
  const [requested,choose]=useState<ApplicantOrder>('SUBMITTED')
  const [sheet,show]=useState(false)
  // Only the shortcut on the owner's card enters the queue. Keep the
  // ordinary tab and links to one past application in the full history.
  const [all,showAll]=useState(false)
  const pending=!!queue && !all && !focusId && !expired && job.state==='OPEN' && job.free>0
  const result=usePages<Application>('applications.list',{taskId:job.id,firstSubmitted:true,omitWithdrawn:true,...(pending && {pending:true})},
    last=>({before:last.appliedAt,beforeId:last.id}))
  const complete=!!result.data && !result.hasNextPage && !result.isError
  const {items,order,price,rating}=useMemo(()=>orderedApplicants(result.items,complete,requested),
    [result.items,complete,requested])
  const linked=accountId(focusId)
  const shortcut=applicantShortcut(result.items,complete,linked??undefined)
  const sorting=items.length>1 || (items.length===1 && !complete)
  useEffect(()=>{
    if (!focused || !sorting) show(false)
  },[focused,sorting])
  useEffect(()=>{
    if (order!==requested) choose(order)
  },[order,requested])
  useEffect(()=>{dragged.current=false},[focused,result.dataUpdatedAt])

  if (result.isPending) return <ListLoading/>
  if (result.isError&&!result.isFetchNextPageError) return <Retry error={result.error} reload={()=>void result.refetch()}/>
  const more=()=>{
    dragged.current=false
    if (!focused || result.isFetching || !result.hasNextPage) return
    if (result.isFetchNextPageError) void result.fetchNextPage({cancelRefetch:false})
    else result.more()
  }
  const pick=(value:ApplicantOrder)=>{
    if (!complete || (value==='PRICE' && !price) || (value==='RATING' && !rating)) return
    show(false)
    if (order===value) return
    choose(value)
    list.current?.scrollToOffset({offset:0,animated:false})
  }
  const extra=<LinkButton label={t('Prikažite još prijava')} testID="more-applications" style={s.middle}
    onPress={more} disabled={result.isFetching}/>
  return <Reveal style={{flex:1}}>
    {(items.length>0 || pending) && <View style={s.tools}>
      {pending ? <>
        <T tone="detail" muted style={s.count}>{t('Na čekanju')}{complete && ' · '+items.length}</T>
        <LinkButton testID="all-applicants" label={t('Sve prijave')} onPress={()=>{choose('SUBMITTED');showAll(true)}}/>
      </> : complete && <T tone="detail" muted style={[s.count,!sorting && s.single]}>{countText('application',items.length,language)}</T>}
      {sorting && <Touch quiet style={[s.order,pending && s.shortOrder]} testID="applicant-order" onPress={()=>show(true)}
        accessibilityState={{expanded:sheet}} accessibilityLabel={t('Redosled prijava')+', '+orderLabel(order,t)}>
        <SortAscendingIcon color={color.green} size={19}/>
        {!pending && <>
          <T tone="detail" ink={color.green} style={s.label}>{items.length>1?orderLabel(order,t):t('Redosled prijava')}</T>
          <CaretDownIcon color={color.green} size={15}/>
        </>}
      </Touch>}
    </View>}
    <FlatList ref={list} data={items} keyExtractor={x=>x.id} testID="candidates" contentContainerStyle={[s.list,items.length>0 && s.sorted]}
      ListHeaderComponent={shortcut ? <LinkButton label={shortcut.startsWith('/dogovor/')?t('Pogledajte dogovor'):t('Pogledajte prijavu')}
        onPress={()=>router.push(shortcut)} />:undefined}
      onRefresh={()=>void result.refetch({cancelRefetch:false})} refreshing={result.isRefetching}
      onScrollBeginDrag={()=>{dragged.current=true}}
      onEndReached={()=>{if (dragged.current && !result.isError) more()}} onEndReachedThreshold={.4}
      ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
        <Retry error={result.error} reload={more}/>:result.hasNextPage?extra:undefined}
      ListEmptyComponent={complete?<Empty art="applications" title={pending?t('Nema novih prijava'):t('Još nema prijava')}/>:undefined}
      renderItem={({item})=><Candidate item={item} job={job} expired={expired} linked={item.id===linked}/>}/>
    <Sheet visible={sheet && focused && sorting} title={t('Redosled prijava')} onClose={()=>show(false)}>
      <T tone="detail" testID="ranking-info">
        {t('Prve su ranije prijave. Ako izaberete cenu ili ocenu, prednost ima niža cena ili viša prosečna ocena. Kada su jednake, ranija prijava ostaje ispred. Redosled se ne plaća.')}
      </T>
      {!complete ? <>
        <T>{t('Za promenu redosleda učitajte sve prijave.')}</T>
        <Button variant="soft" label={t('Prikažite još prijava')} loading={result.isFetching}
          onPress={()=>{show(false);more()}}/>
      </> : items.length>1 && <View accessibilityRole="radiogroup" accessibilityLabel={t('Redosled prijava')}>
        {choices.map(value=>{
          const hint=value==='PRICE' && !price?t('Cene nisu uporedive.'):
            value==='RATING' && !rating?t('Nemaju svi ocenu.'):undefined
          const checked=value===order
          return <Touch key={value} quiet accessibilityRole="radio" accessibilityState={{checked}}
            testID={'order-'+value} onPress={()=>pick(value)} disabled={!!hint}
            style={[s.option,checked && s.chosen]}>
            <View style={s.explanation}>
              <T ink={checked?color.green:color.ink}>{orderLabel(value,t)}</T>
              {!!hint && <T tone="small">{hint}</T>}
            </View>
            {checked?<CheckCircleIcon size={23} color={color.green} weight="fill"/>:
              <CircleIcon size={23} color={color.strongLine}/>}
          </Touch>
        })}
      </View>}
    </Sheet>
  </Reveal>
}

type PanelProps={item:Application;visible:boolean;close:()=>void;reload:()=>void;visit:ReturnType<typeof useVisit>}

function ConfirmOffer({item,action,visible,close,reload,visit}: PanelProps & {action:OfferAction}) {
  const {t,language}=useLocale()
  const {run,pending,error}=useCommand()
  const cache=useQueryClient()
  const select=action==='select'
  const cancel=action==='withdraw'
  const label=select?t('Potvrdite izbor'):cancel?t('Povucite prijavu'):t('Odbijte prijavu')
  const job=item.blocked || item.task?.restricted || (item.mine && !item.task?.owner?.id) ? null : item.task
  const person=job ? item.mine?job.owner:item.worker : null
  const submit=async()=>{
    if (!visible || pending || !offerActions(item).includes(action)) return
    const body=select?selectionBody(item):{id:item.id,version:item.version}
    if (!body) return
    const current=visit()
    const affected=select?agreementReads:taskReads
    const result=await run('applications.'+action,body,affected)
    if (!result) {
      // Another device may already have filled the last place. Mark both
      // lists and counts stale, but only reload the visible application now.
      void cache.invalidateQueries({
        predicate:q=>affected.some(key=>q.queryKey[0]===key),refetchType:'none',
      })
      if (current()) reload()
      return
    }
    if (!current()) return
    close()
    if (select) router.replace('/dogovor/'+result.id)
    else back()
  }
  if (!visible) return null
  return <PersonDialog person={person} subtitle={job?.title} label={label}
    pending={pending} destructive={!select} error={issue(error,t,language)}
    testID="offer-confirmation" submitID="confirm-offer" onSubmit={submit} onClose={close}>
    {select ? <>
      <View style={s.quote}>
        <PriceLine price={{...item,amount:item.selectionAmount}}/>
        <TeamSize covers={item.covers}/>
        {job && <JobFacts job={job} hidePrice/>}
        {item.covers>1 && <T tone="detail" muted>{t('Jedan dogovor važi za celu ekipu. Prekid oslobađa sva mesta iz ove prijave.')}</T>}
      </View>
      {!!item.note && <T selectable>{item.note}</T>}
      <ProviderDisclosure capacity={item.capacity} selecting/>
      {item.capacity==='BUSINESS' && <LinkButton testID="ask-trader" label={t('Pošaljite poruku')}
        disabled={pending} onPress={()=>{if (visible && !pending) { close();router.push('/razgovor/'+item.id) }}}/>}
      {job?.mode==='ON_SITE' && <Fact art="pin" small>
        <T muted tone="detail">{t('Izabrana osoba će videti označeno mesto na mapi.')}</T>
      </Fact>}
      <T muted tone="detail">{t('Iznos je predlog. Konačnu cenu i uslove usaglašavate u Dogovoru. USKOČI ne naplaćuje niti rezerviše novac.')}</T>
    </> : <T>{cancel?t('Možete ponovo da se prijavite dok je zadatak otvoren i ima slobodnih mesta.'):
      t('Ovu prijavu kasnije ne možete prihvatiti.')}</T>}
  </PersonDialog>
}

export function ApplicationDetail({id}: {id:string}) {
  const {t,language}=useLocale()
  const {account}=useAccount()
  const focused=useIsFocused()
  const cache=useQueryClient()
  // A change notification may update the row and remove a sheet before
  // the server receipt arrives. Track the visit on this route instead.
  const visit=useVisit()
  const result=useRead<Application>('applications.get',{id},focused)
  const [action,choose]=useState<{key:number;item:ReturnType<typeof offerSnapshot>;name:OfferAction;visible:boolean}>()
  useEffect(()=>{
    if (!focused) choose(undefined)
  },[focused])
  const present=(item:Application,name:OfferAction)=>choose(previous=>({
    key:(previous?.key??0)+1,item:offerSnapshot(item),name,visible:true,
  }))
  const close=()=>choose(current=>current && current.key===action?.key ? {...current,visible:false} : current)
  const item=result.data
  const withdrawn=item?.mine && item.state==='WITHDRAWN'
  const expired=useDeadline(item?.state==='PENDING'?item.task?.closesAt:null,focused)
  const reload=()=>void result.refetch({cancelRefetch:false})
  const privateOnly=item?.mine && (item.blocked || !item.task || item.task.restricted || !item.task.owner?.id)
  const history=privateOnly ? ownSubmission(item,account.userId,account.profile.market,language) : undefined
  if (!item || item.id!==id || result.isError || (privateOnly && !history)) return <Screen title={t('Prijava')} onBack={back}>
    {result.isPending?<ListLoading variant="detail" count={1}/>:<Retry error={result.error} reload={reload}/>}
  </Screen>
  const job=history ? null : item.task
  const person=item.blocked?null:item.mine?job?.owner:item.worker
  const available=offerActions(item)
  const submitted=history ? history.date && t('Podneta {date}',{date:history.date}) : submittedLabel(item,language,t)
  const note=history ? history.note : item.blocked ? undefined : item.note
  const contact=!item.blocked&&!!person
  const suggestion=!expired && item.mine && contact && item.state==='PENDING' && !item.agreementId && job && !job.restricted
    ? item.suggestedService?.trim() : undefined
  const openWork=()=>{
    // Refetch only on return, including after a quick pause or edit.
    void cache.invalidateQueries({queryKey:['applications.get',{id}],exact:true,refetchType:'none'})
    router.push('/radni-profil')
  }
  const {price:agreed,minimum}=applicationPrice(item)
  const status=job ? candidateBadge(item,job.state,expired,t) : applicationBadge(item,t)
  const showStatus=status && !(item.state==='SELECTED' && item.agreementId &&
    (!item.agreementState || item.agreementState==='ACTIVE'))
  const identity=person ? <PersonName person={person} prominent link
    spokenStatus={!showStatus ? applicationBadge(item,t).label : undefined}/> : <T muted>{t('Kontakt nije dostupan')}</T>
  const sent=submitted ? <T tone="small" muted>{submitted}</T> : null
  // In my application the profile belongs to the customer. Put my
  // declaration with the submission date, never beside the customer's name.
  const statement=contact && <ProviderDisclosure key={item.id+item.capacity} capacity={item.capacity} mine={item.mine}
    agreement={item.mine ? {person:sent,named:!!submitted} : {person:identity,named:!!person?.name}}/>
  const current=action && sameOffer(action.item,item) && available.includes(action.name)
  const chat=()=>router.push('/razgovor/'+id)
  const openJob=()=>job && router.push('/zadatak/'+job.id+(withdrawn?'?from=withdrawal':''))
  return <Screen title={item.mine?t('Moja prijava'):t('Prijava')} onBack={back} testID="application" arrived={!result.isFetching} scrollFooterOnShortScreen
    end={contact && !available.includes('select')?<IconButton testID="application-chat" plain icon={ChatCircleIcon} onPress={chat} label={t('Poruke')}/>:undefined}
    footer={item.agreementId ? <Button testID="application-agreement" label={t('Pogledajte dogovor')} onPress={()=>router.replace('/dogovor/'+item.agreementId)}/>:
      !item.mine && available.length ? <>
        {available.includes('select') && <Button testID="offer-select" icon={CheckIcon} label={item.covers>1?t('Izaberite ekipu'):t('Izaberite osobu')}
          onPress={()=>present(item,'select')}/>}
        {available.includes('decline') && <LinkButton testID="offer-decline" style={{alignSelf:'center'}} danger label={t('Odbijte prijavu')}
          onPress={()=>present(item,'decline')}/>}
      </>:undefined}>
    <Reveal style={{gap:16}}>
      {!item.mine && (statement || identity)}
      {showStatus && <Tag {...status}/>}
      {job && item.mine && <>
        <Touch quiet testID="application-open-job" onPress={openJob} accessibilityLabel={job.title+', '+t('Pogledajte zadatak')}>
          <T tone="card" accessibilityRole="header">{job.title}</T>
          <View style={{minHeight:48,flexDirection:'row',alignItems:'center',gap:8}}>
            <T tone="action" ink={color.green} style={{flex:1}}>{t('Ceo zadatak')}</T>
            <CaretRightIcon size={18} color={color.green}/>
          </View>
        </Touch>
        <MyApplicationTerms item={item} job={job} expired={expired} detail/>
        <Rule/>
        <JobFacts job={job} hidePrice/>
        {identity}
        <Rule/>
      </>}
      {job && !item.mine && <View style={s.offer}>
        <T tone="card" accessibilityRole="header">{job.title}</T>
        <JobFacts job={job} agreed={agreed} covers={item.covers} minimum={minimum}/>
      </View>}
      {history && <T muted>{t('Zadatak nije dostupan')}</T>}
      {!!history?.price && <>
        <PriceLine price={history.price} minimum={history.minimum}/>
        <TeamSize covers={item.covers}/>
      </>}
      {!!note && <View style={item.mine ? {gap:6} : s.message}>
        {item.mine ? <T tone="action">{t('Poruka uz prijavu')}</T> :
          <Fact art="chat" small><T tone="action">{t('Poruka uz prijavu')}</T></Fact>}
        <T selectable>{note}</T>
      </View>}
      {item.mine && statement ? statement : sent}
      {!!history?.capacity && <T tone="detail">{t('Vi')} · {history.capacity==='PRIVATE'?t('Privatno lice'):capacityLabel(history.capacity,t,true)}</T>}
      {contact && available.includes('select') &&
        <Button variant="soft" icon={ChatCircleIcon} label={t('Pošaljite poruku')} testID="application-ask" onPress={chat}/>}
      {job && (!item.mine || suggestion) && <>
        <Rule/>
        {suggestion && <Row art="workProfile" label={t('Dopunite radni profil')} detail={suggestion}
          testID="application-suggest-service" onPress={openWork}/>}
        {!item.mine && <Row art="overview" label={t('Pogledajte zadatak')} testID="application-open-job" onPress={openJob}/>}
      </>}
      {available.includes('withdraw') && <LinkButton testID="offer-withdraw" style={s.middle} danger label={t('Povucite prijavu')}
        onPress={()=>present(item,'withdraw')}/>}
      {action?.visible && !current && !expired && <Notice kind="warning" text={t('Podaci su se promenili. Proverite prijavu.')}/>}
    </Reveal>
    {action && current && <ConfirmOffer key={action.key} item={item} action={action.name}
      visible={action.visible && focused} close={close} reload={reload} visit={visit}/>}
  </Screen>
}
const s=StyleSheet.create({
  item:{gap:6,paddingBottom:15,borderBottomColor:color.line,borderBottomWidth:StyleSheet.hairlineWidth},
  sent:{flexDirection:'row',alignItems:'center',flexWrap:'wrap',gap:6},
  excerpt:{minHeight:48,justifyContent:'center'},
  linked:{borderLeftColor:color.green,borderLeftWidth:2,paddingLeft:10},
  tools:{flexDirection:'row',alignItems:'center',justifyContent:'flex-end',flexWrap:'wrap',columnGap:12,
    maxWidth:760,width:'100%',alignSelf:'center',paddingHorizontal:19,paddingTop:5},
  count:{marginRight:'auto',flexShrink:1},
  single:{paddingVertical:7},
  shortOrder:{width:48,justifyContent:'center'},
  order:{flexDirection:'row',alignItems:'center',minHeight:48,gap:7,flexShrink:1},
  label:{flexShrink:1},
  option:{flexDirection:'row',alignItems:'center',gap:12,paddingHorizontal:12,paddingVertical:13,minHeight:51,borderRadius:16},
  chosen:{backgroundColor:color.tint},
  explanation:{flex:1,gap:3},
  sorted:{paddingTop:4},
  offer:{gap:10,paddingTop:14,borderTopWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  middle:{alignSelf:'center'},
  quote:{backgroundColor:color.tint,paddingVertical:12,paddingHorizontal:14,borderRadius:16,gap:9},
  message:{backgroundColor:color.wash,padding:14,borderRadius:17,gap:8},
  list:{paddingHorizontal:19,paddingVertical:18,gap:14,maxWidth:760,alignSelf:'center',width:'100%',flexGrow:1},
})
