import { useEffect, useState } from 'react'
import { FlatList, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useQueryClient } from '@tanstack/react-query'
import { TrashSimpleIcon } from '@/ui/icons'
import { Art } from '@/ui/art'
import { back, Retry, useVisit } from '@/account/shared'
import { usePages } from '@/data/pages'
import { useCommand } from '@/data/requests'
import { useLocale } from '@/i18n'
import { timeAgo } from '@/i18n/quantities'
import { useAccount } from '@/auth/account'
import { forgetInterview, interviewJournal } from '@/interview/journal'
import { useLocalHistory, type Conversation } from '@/interview/local-history'
import { invalidateInterview } from '@/interview/home-resume'
import { markets } from '@/region'
import type { DraftSummary } from '@/interview/models'
import { Button, IconButton, Notice, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading, Rule, Screen, Sheet } from '@/ui/page'
import { issue } from './problem'

function DraftIcon({work}:{work:boolean}) {
  return <Art name={work ? 'workProfile' : 'publish'} size={38}/>
}

function DraftLine({item,remove}: {item:Conversation;remove:()=>void}) {
  const {t,language}=useLocale()
  const work=item.role==='WORKER'
  const published=item.stage==='PUBLISHED'
  const kind=work?t('Radni profil'):t('Zadatak')
  const stage=item.local ? item.local.waiting?t('Proverite ishod'):t('Nacrt na uređaju · 24 h') :
    published ? work?t('Potvrđeno'):t('Objavljen') :
    item.historyStatus==='PENDING' ? t('Proverite ishod') :
    item.historyStatus==='FAILED' ? t('Slanje nije uspelo') :
    item.historyStatus==='NO_REPLY' || item.stage==='EMPTY' ? t('Bez odgovora') :
    item.historyStatus==='POINTS' ? t('Čeka potvrdu mesta') :
    item.historyStatus==='READY' ? t('Spremno za pregled') : t('Nacrt')
  const when=timeAgo(item.updatedAt,language,markets[item.market].timeZone)
  const title=item.title||kind
  const changed=published ? when : t('Poslednja izmena {time}',{time:when})
  return <View style={s.row}>
    <Touch accessibilityLabel={[title,stage,changed].join(', ')} quiet style={[s.row,{flex:1,paddingVertical:15}]} testID={'draft-'+item.id}
      onPress={()=>router.push('/nova?role='+item.role+'&draftId='+item.id)}>
      <DraftIcon work={work}/>
      <View style={{flex:1,gap:5}}>
        <T tone="action" numberOfLines={2}>{title}</T>
        <T tone="small" muted>{stage} · {when}</T>
      </View>
    </Touch>
    {!item.local?.waiting && <IconButton plain icon={TrashSimpleIcon} size={21} testID={'remove-'+item.id} label={t('Obrišite razgovor')+', '+title}
      onPress={remove}/>}
  </View>
}

export function Drafts() {
  const {t,language}=useLocale()
  const visit=useVisit()
  const {account}=useAccount()
  const query=useQueryClient()
  const action=useCommand()
  const focused=useIsFocused()
  const [target,select]=useState<Conversation>()
  const [localState,setLocal]=useState<'removing'|'failed'>()
  useEffect(()=>{
    if (!focused) select(undefined)
  },[focused])
  const result=usePages<DraftSummary>('drafts.list',{},last=>({before:last.updatedAt,beforeId:last.id}),{size:50})
  const history=useLocalHistory(account.userId,account.profile?.market ?? 'RS',focused,result.items)
  const reload=()=>{history.refresh();void result.refetch()}
  const pending=action.pending || localState==='removing'
  const close=()=>{if (!pending) select(undefined)}
  const remove=async()=>{
    if (!target || !focused || pending) return
    const current=visit()
    if (target.local) {
      setLocal('removing')
      const removed=await interviewJournal(account.userId,target.role).removeLocal(target.local).catch(()=>false)
      if (current()) {
        setLocal(removed ? undefined : 'failed')
        history.refresh()
        if (removed) select(undefined)
      }
      return
    }
    const ok=await action.run('drafts.remove',{id:target.id,version:target.version})
    if (ok) {
      invalidateInterview(query,target.role)
      await forgetInterview(account.userId,target.role,target.id).catch(()=>{})
      if (current()) select(undefined)
    }
  }
  return <Screen title={t('AI razgovori')} onBack={back} scroll={false}>
    {history.failed && <Retry error={{code:'INTERVIEW_DRAFT'}} reload={history.refresh}/>}
    {result.isPending && !history.items.length ? <ListLoading count={4} variant="messages"/> :
      result.isError && !history.items.length ? <Retry error={result.error} reload={reload}/> :
      <Reveal style={{flex:1}}><FlatList data={history.items} keyExtractor={x=>x.id} contentContainerStyle={s.list}
        refreshing={result.isRefetching} onRefresh={reload} ItemSeparatorComponent={Rule}
        onEndReached={result.more} onEndReachedThreshold={.4} testID="drafts"
        ListEmptyComponent={<Empty title={t('Još nema razgovora')} art="resume" action={t('Objavi zadatak')} onPress={()=>router.push('/nova')}/>}
        renderItem={({item})=><DraftLine item={item} remove={()=>{action.clear();setLocal(undefined);select(item)}}/>}
        ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isError?
          <Retry error={result.error} reload={result.isFetchNextPageError ? ()=>void result.fetchNextPage() : reload}/>:undefined}/></Reveal>}
    <Sheet visible={focused && !!target} onClose={close} title={t('Obrišite razgovor')}
      footer={<Button variant="destructive" testID="confirm-remove" label={t('Obrišite')} onPress={remove} loading={pending}/>}>
      {target && <>
        <View style={s.row}>
          <DraftIcon work={target.role==='WORKER'}/>
          <T tone="action" style={s.name}>{target.title || (target.role==='WORKER'?t('Radni profil'):t('Zadatak'))}</T>
        </View>
        <Notice kind="warning" text={target.stage==='PUBLISHED'?(target.role==='WORKER' ? t('Radni profil ostaje sačuvan.') :
          t('Objavljeni zadatak ostaje sačuvan.')):t('Brišete nacrt i ceo razgovor. Ovu radnju nije moguće opozvati.')}/>
        <Notice text={issue(localState==='failed' ? {code:'INTERVIEW_DRAFT'} : action.error,t,language)}/>
      </>}
    </Sheet>
  </Screen>
}
const s=StyleSheet.create({
  list:{paddingHorizontal:18,paddingBottom:24,maxWidth:740,alignSelf:'center',width:'100%'},
  name:{flex:1},
  row:{flexDirection:'row',alignItems:'center',gap:12},
})
