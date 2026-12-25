import { useCallback, useEffect, useMemo, useRef, useState, type ComponentRef, type ReactNode } from 'react'
import { FlatList, Keyboard, ScrollView, StyleSheet, TextInput, View, useWindowDimensions, type ListRenderItem } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { router } from 'expo-router'
import {
  ArrowDownIcon, ArrowLeftIcon, ArrowBendUpLeftIcon, ChatTextIcon, DotsThreeIcon, FlagIcon, ProhibitIcon,
} from '@/ui/icons'
import { useQuery } from '@tanstack/react-query'
import { useLocale, useT } from '@/i18n'
import { read } from '@/data/rpc'
import { BlockDialog } from '@/account/block-dialog'
import { useAccount } from '@/auth/account'
import { back, Portrait, Retry } from '@/account/shared'
import { MediaPhoto, VoicePlayer } from '@/media'
import { Art } from '@/ui/art'
import { ListLoading } from '@/ui/loading'
import { IconButton, LinkButton, Row, T, Touch } from '@/ui/controls'
import { Empty, Loading, Rule, Screen, Sheet } from '@/ui/page'
import { color, lift } from '@/ui/theme'
import { agreementGroup, contextLink, delivery, postSelection, postTime, reportTime, type Post, type Thread } from './models'
import { Bubble, SubmissionBubble } from './bubble'
import { Composer } from './composer'
import { useThread } from './use-thread'
import { pauseComposer, writableRoom } from './refresh'
import { originalPost, resolveReply, sameOriginal, targetFor, voiceTime, type Original, type ReplyTarget } from './reply'

const roomWidth=750
const readView = { viewAreaCoveragePercentThreshold:20, minimumViewTime:90 }
type Faces = NonNullable<Thread['members']>

// The list of messages may include former members. Use only the people
// the current viewer can still see in the latest group response.
function GroupPortraits({ faces, narrow }: { faces:Faces; narrow:boolean }) {
  if (!faces.length) return null
  const stacked=narrow && faces.length===3
  const size=stacked?22:narrow?27:32
  return <View testID="group-portraits" style={stacked?s.cluster:s.faces}
    accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
    {faces.map((person,i)=>
      <View key={person.id} style={[s.ring,stacked?positions[i]:i>0 && {marginLeft:-12}]}>
        <Portrait name={person.name!} avatarId={person.avatarId} flat size={size}/>
      </View>)}
  </View>
}
const positions=[{left:0,top:1},{right:0,top:1},{left:10,top:19}].map(offset=>({
  position:'absolute' as const,...offset,
}))

function RoomTitle({ thread, menu, short, faces, textWidth, low }: {
  thread:Thread; menu:()=>void; short:boolean; faces:Faces; textWidth:number; low:boolean
}) {
  const t=useT()
  const narrow=textWidth<330
  const group=thread.kind==='GROUP'
  const person=thread.restricted?null:thread.partner
  const name=group?t('Zajednički razgovor'):thread.restricted?t('Kontakt nije dostupan'):person?.name || t('Bivši korisnik')
  const topic=!thread.restricted && thread.title!==name?thread.title:''
  const primary=group && topic?topic:name
  const secondary=group && topic?name:topic
  const heading=group && low && topic?t('Grupa')+' · '+topic:primary
  return <View style={s.header}>
    <IconButton icon={ArrowLeftIcon} label={t('Nazad')} plain onPress={back}/>
    <Touch style={[s.headline,narrow&&s.tight]} onPress={menu} quiet
      accessibilityLabel={[primary,secondary,t('Opcije razgovora')].filter(Boolean).join(', ')}>
      {group ? <GroupPortraits faces={faces} narrow={narrow}/> :
        <Portrait name={name} avatarId={person?.avatarId??null} size={narrow?38:42} flat/>}
      <View style={{flex:1,gap:2}}>
        <T tone="action" numberOfLines={narrow&&!short&&!low?2:1}>{group && short?t('Grupa'):heading}</T>
        {!short && !low && !!secondary && <T tone="small" numberOfLines={1} muted>{group && textWidth<280?t('Grupa'):secondary}</T>}
      </View>
    </Touch>
    <IconButton testID="thread-menu" icon={DotsThreeIcon} size={27} label={t('Opcije razgovora')} plain onPress={menu}/>
  </View>
}

function AgreementTitle({thread,menu,groupPath,short,textWidth}:{
  thread:Thread;menu:()=>void;groupPath?:string;short:boolean;textWidth:number
}) {
  const t=useT()
  const compact=textWidth<310
  const person=thread.restricted?null:thread.partner
  const name=thread.restricted?t('Kontakt nije dostupan'):person?.name || t('Bivši korisnik')
  return <View style={[s.header,s.channels]}>
    <Touch quiet style={[s.headline,compact&&s.tight]} onPress={menu}
      accessibilityLabel={[name,t('Privatan razgovor'),t('Opcije razgovora')].join(', ')}>
      <Portrait name={name} avatarId={person?.avatarId??null} size={compact?36:42} flat/>
      <View style={{flex:1,gap:1}}>
        <T tone="action" numberOfLines={compact&&!short?2:1}>{name}</T>
        {!short && <T tone="small" muted>{t('Privatan razgovor')}</T>}
      </View>
    </Touch>
    {groupPath && <Touch testID="thread-group" quiet accessibilityLabel={t('Zajednički razgovor')}
      style={s.groupLink} onPress={()=>{Keyboard.dismiss();router.push(groupPath)}}>
      <Art name="people" size={28}/>
      {!compact && <T tone="label" ink={color.green}>{t('Grupa')}</T>}
    </Touch>}
  </View>
}

type RoomProps={ id:string; navigation?:(menu?:()=>void)=>ReactNode; groupId?:string }
export function Room(props:RoomProps) {
  const {account}=useAccount()
  return <Conversation key={account.userId+'-'+props.id} actor={account.userId} {...props}/>
}

const anchoring={minIndexForVisible:0,autoscrollToTopThreshold:45}
const postKey=(post:Post)=>post.id
function Conversation({id,navigation,groupId,actor}:RoomProps & {actor:string}) {
  const {language,t}=useLocale()
  const [replyTarget,replyTo]=useState<ReplyTarget>()
  const [originalOf,openOriginal]=useState<string>()
  const [jump,go]=useState<{id:string; retry:boolean}>()
  const [menu,setMenu]=useState(false)
  const [selected,select]=useState<string>()
  const [reporting,report]=useState(false)
  const [blocking,block]=useState<{id:string;author:string}|'done'>()
  const [canWrite,ready]=useState(true)
  const input=useRef<ComponentRef<typeof TextInput>>(null)
  const list=useRef<FlatList<Post>>(null)
  const {width:windowWidth,height,fontScale}=useWindowDimensions()
  const {top,bottom,left,right}=useSafeAreaInsets()
  const width=Math.min(roomWidth,windowWidth-2*Math.max(left,right))
  const textWidth=width/fontScale
  const photoWidth=Math.min(275,Math.max(112,Math.floor((width-68)*.78)))
  const result=useThread(id,menu || !!selected || !!originalOf || reporting || !!blocking,!!replyTarget || !!jump)
  const {thread,posts,near,reach,sent,unreadId}=result
  const [keyboardY,setKeyboardY]=useState(()=>Keyboard.metrics()?.screenY)
  useEffect(()=>{
    if (!result.active) return
    const show=Keyboard.addListener('keyboardDidShow',event=>setKeyboardY(event.endCoordinates.screenY))
    const resize=Keyboard.addListener('keyboardDidChangeFrame',event=>setKeyboardY(event.endCoordinates.screenY))
    const hide=Keyboard.addListener('keyboardDidHide',()=>setKeyboardY(undefined))
    setKeyboardY(Keyboard.metrics()?.screenY)
    return ()=>{show.remove();resize.remove();hide.remove()}
  },[result.active])
  const short=keyboardY!==undefined && Math.min(height,keyboardY)<390+180*(Math.min(fontScale,2)-1)
  // A short split window may have a hardware keyboard. Keep its bottom inset.
  const low=keyboardY===undefined && height-top-bottom<320*Math.max(1,Math.min(1.25,fontScale))
  const wide=(short||low) && width>=640
  const group=thread?.kind==='GROUP'
  const through=thread?.otherReadThrough ?? null
  // Resolve the current authorized row on each revision. Never keep a copy
  // of a removed message, portrait or attachment in an open sheet.
  const answer=resolveReply(posts,replyTarget,!group && !!thread?.writable)
  const selection=postSelection(posts,selected,!group)
  const link=originalOf && !group ? posts.find(p=>p.id===originalOf)?.reply : undefined
  const loaded=link?.available?posts.find(p=>sameOriginal(link,p)):undefined
  const original=useQuery({
    queryKey:['messages.original',{id,replyId:originalOf}],
    enabled:result.enabled && !!link?.available && !loaded,
    staleTime:0,gcTime:0,retry:false,
    queryFn:({signal})=>read<Original>('messages.original',{id,replyId:originalOf},signal),
  })
  const pendingOriginal=!!link?.available && !loaded && original.isFetching
  const remote=original.isError || pendingOriginal ? undefined : originalPost(link,original.data)
  const target=originalOf ? loaded ?? remote : selection?.post
  const sender=target && !target.mine && target.author.id!==actor && target.author.name &&
    thread?.id===id && !thread.restricted ? target : undefined
  const confirming=blocking && blocking!=='done' && sender?.id===blocking.id && sender.author.id===blocking.author
  useEffect(()=>{
    if (blocking && blocking!=='done' && !confirming) block(undefined)
  },[blocking,confirming])
  const picture=target?.kind==='MESSAGE_PHOTO'?target.mediaId:undefined
  const sheetPostId=target?.id
  const partner=thread?.partner?.name ?? null
  const writable=writableRoom(id,thread,actor)
  const previous=result.data?.pages[0]
  const paused=!thread && pauseComposer(id,result,previous,actor)
  useEffect(()=>{
    if (!writable && !paused) replyTo(undefined)
  },[writable,paused])
  const reducedList=useMemo(()=>reporting?posts.filter(p=>!p.mine):[],[reporting,posts])
  const close=()=>{setMenu(false);select(undefined);report(false);openOriginal(undefined);block(undefined)}
  const latest=useCallback(() => {
    requestAnimationFrame(()=>list.current?.scrollToOffset({offset:0,animated:false}))
  },[])
  const afterSend=useCallback((position:number)=>{sent(position);latest()},[sent,latest])
  const open=(path:string)=>{close();router.push(path)}
  const showMenu=()=>{Keyboard.dismiss();setMenu(true)}
  const showPost=useCallback((messageId:string)=>{Keyboard.dismiss();select(messageId)},[])
  const showOriginal=useCallback((replyId:string)=>{Keyboard.dismiss();openOriginal(replyId)},[])
  const write=()=>{
    if (!group && target && writable && canWrite) replyTo(targetFor(target,originalOf))
    close()
    requestAnimationFrame(()=>input.current?.focus())
  }
  const reveal=()=>{
    if (!loaded) return
    close()
    go({id:loaded.id,retry:false})
  }
  useEffect(()=>{
    if (!jump) return
    const index=posts.findIndex(p=>p.id===jump.id)
    if (index<0) { go(undefined); return }
    const move=setTimeout(()=>list.current?.scrollToIndex({index,viewPosition:.45,animated:false}),jump.retry?170:0)
    const clear=setTimeout(()=>go(undefined),1900)
    return ()=>{clearTimeout(move);clearTimeout(clear)}
  },[jump,posts])
  const missed=({index,averageItemLength}:{index:number;averageItemLength:number})=>{
    if (!jump || posts[index]?.id!==jump.id) return
    if (jump.retry) { go(undefined);showPost(jump.id);return }
    list.current?.scrollToOffset({offset:Math.max(0,index*averageItemLength-height*.4),animated:false})
    go({...jump,retry:true})
  }
  const renderPost=useCallback<ListRenderItem<Post>>(({item,index})=>
    <Bubble message={item} newer={posts[index-1]} older={posts[index+1]}
      status={delivery(item,group,through)} group={group} select={showPost} photoWidth={photoWidth}
      showOriginal={showOriginal} partner={partner} marked={jump?.id===item.id}
      playingInSheet={sheetPostId===item.id} writable={writable}
      unread={unreadId===item.id} nextUnread={!!unreadId && unreadId===posts[index-1]?.id}/>,
    [posts,group,through,showPost,photoWidth,unreadId,showOriginal,partner,jump,sheetPostId,writable])
  const more=()=>{
    if (result.active && result.hasNextPage && !result.isFetching && !result.isError && !near)
      void result.fetchNextPage({ cancelRefetch:false })
  }
  const composer=(writable || paused) ? <Composer key={(thread??previous)?.kind==='GROUP'?'group':'private'} id={id} paused={paused} short={short} low={low} wide={wide} sent={afterSend} input={input} ready={ready}
    reply={answer} partner={partner} clearReply={()=>replyTo(undefined)}/> : undefined
  if (blocking==='done') return <Screen title={t('Poruke')} onBack={back}>
    <Empty title={t('Osoba je blokirana.')} action={t('Nazad')} onPress={back}/>
  </Screen>
  if (!thread) {
    return <Screen header={navigation?.()} title={t('Poruke')} onBack={back} footer={composer}>
      {result.isPending || result.isFetching ? <ListLoading count={1} variant="chat"/> :
        <Retry error={result.error} reload={()=>void result.refetch({cancelRefetch:false})}/>}
    </Screen>
  }
  const intro=result.note && <SubmissionBubble note={result.note} owner={thread.owner} partner={thread.partner}/>
  const path=contextLink(thread)
  const groupPath=navigation && agreementGroup(thread,id,groupId)
  const faces=group && !thread.restricted && thread.members ?
    thread.members.filter(person=>person.id && person.name).slice(0,3) : []
  const him=thread.partner
  const canReportPost=posts.some(p=>!p.mine)
  const waiting=thread.waitingForOwner === true && !thread.restricted
  const reportAction=target && !target.mine ?
    <Row danger icon={FlagIcon} label={t('Prijavite poruku')} onPress={()=>open('/podrska?messageId='+target.id)}/> : null
  return <Screen testID="room" keyboard scroll={false} style={s.surface}
    header={navigation ? <View style={[s.surface,wide&&s.pair]}>
      <View style={wide&&s.half}>{navigation(showMenu)}</View>
      <View style={wide&&s.half}>
        <AgreementTitle short={short||low} textWidth={wide?textWidth/2:textWidth} thread={thread} menu={showMenu} groupPath={groupPath}/>
      </View>
    </View> : <View style={s.surface}>
      <RoomTitle short={short} low={low} textWidth={textWidth} thread={thread} faces={faces} menu={showMenu}/>
    </View>}
    footer={composer ??
      <T muted tone="detail" style={{textAlign:'center'}}>{waiting ? t('Možete odgovoriti kada vam se javi osoba koja je objavila zadatak.') :
        t('Ovaj razgovor je zatvoren.')}</T>}>
    {!posts.length ? <ScrollView keyboardDismissMode="on-drag" contentContainerStyle={intro && [s.list,s.noteOnly]}>
      {group ? <T tone="detail" muted style={s.groupPrivacy}>
        {t('Poruke ovde vide učesnici grupe. Lične podatke razmenite privatno.')}
      </T> : intro ?? <Empty art="chat" title={t('Privatan razgovor')}
        detail={t('Ove poruke ostaju između vas dvoje i posle izbora.')}/>}
    </ScrollView> :
      <FlatList testID="thread-posts" ref={list} inverted data={posts} keyExtractor={postKey}
        viewabilityConfig={readView} onViewableItemsChanged={result.onViewableItemsChanged}
        keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" initialNumToRender={14}
        windowSize={7} onScroll={e=>reach(e.nativeEvent.contentOffset.y)} scrollEventThrottle={96}
        contentContainerStyle={s.list} maintainVisibleContentPosition={anchoring}
        onEndReached={more} onEndReachedThreshold={.28} onScrollToIndexFailed={missed}
        ListFooterComponent={result.isFetchingNextPage ? <Loading/> :
          result.isFetchNextPageError ? <Retry error={result.error} reload={()=>void result.fetchNextPage({cancelRefetch:false})}/> :
          result.hasNextPage ? <LinkButton label={t('Starije poruke')} disabled={result.isFetching}
            onPress={()=>void result.fetchNextPage({cancelRefetch:false})}/> : intro}
        renderItem={renderPost}/>}
    {!near && <IconButton style={s.jump} icon={ArrowDownIcon} label={t('Najnovije poruke')}
      onPress={latest} badge={thread.unread} ink={color.green}/>}
    {confirming && sender ? <BlockDialog key={sender.id} person={sender.author} messageId={sender.id}
      onClose={close} onBlocked={()=>{close();block('done')}}/> :
    <Sheet visible={menu || !!selected || !!originalOf} onClose={close}
      title={originalOf?t('Izvorna poruka'):picture?t('Fotografija'):selected?t('Poruka'):
        reporting?t('Prijavite poruku'):t('Opcije razgovora')}>
      {pendingOriginal?<Loading/>:originalOf && link?.available && !loaded && original.isError ?
        <Retry error={original.error} reload={()=>void original.refetch()}/> :
        (selected || originalOf) && !target ? <T muted>{t('Ovaj sadržaj više nije dostupan.')}</T> :
        target ? <>
          <T tone="label" muted>{target.mine?t('Vi'):target.author.name || t('Bivši korisnik')} · {postTime(target.at,language)}</T>
          {picture ? <MediaPhoto key={picture} mediaId={picture} label={t('Fotografija')} fit="contain" retryDownload
            style={{width:'100%',height:Math.max(165,Math.min(height*.5,width*1.15)),borderRadius:14}}/> :
            target.kind==='MESSAGE_VOICE' && target.mediaId ?
              <VoicePlayer key={target.mediaId} mediaId={target.mediaId} durationMs={target.durationMs}/> :
              <T selectable>{target.text}</T>}
          {writable && canWrite && !group && <Row icon={ArrowBendUpLeftIcon} testID="message-reply"
            label={t('Odgovorite')} onPress={write}/>}
          {writable && canWrite && group && !!picture && <Row icon={ChatTextIcon} testID="photo-write"
            label={t('Napišite poruku')} onPress={write}/>}
          {originalOf && loaded && <Row icon={ChatTextIcon} testID="reveal-source" label={t('Prikažite u razgovoru')}
            onPress={reveal}/>}
          {reportAction}
          {sender && <Row testID="message-block" icon={ProhibitIcon} label={t('Blokirajte osobu')}
            onPress={()=>block({id:sender.id,author:sender.author.id})}/>}
        </> : reporting ? <>
          {reducedList.map(p=><Row key={p.id} label={p.text?.slice(0,94) || (p.kind==='MESSAGE_PHOTO' ?
            t('Fotografija'):t('Glasovna poruka'))}
            detail={[p.author.name,reportTime(p.at,language),p.kind==='MESSAGE_VOICE' && voiceTime(p.durationMs)]
              .filter(Boolean).join(' · ')}
            onPress={()=>select(p.id)}/>)}
        </> : <>
          {!thread.restricted && <T tone="card">{thread.title}</T>}
          {groupPath && <Row art="people" label={t('Zajednički razgovor')} onPress={()=>open(groupPath)}/>}
          {path && !navigation && <Row label={thread.agreementId?t('Pogledajte dogovor'):t('Pogledajte zadatak')}
            art={thread.agreementId?'agreements':'overview'} onPress={()=>open(path)} />}
          {!thread.restricted && him?.name && <Row leading={<Portrait name={him.name} avatarId={him.avatarId} flat size={32}/>}
            label={him.name} onPress={()=>open('/osoba/'+him.id)}/>}
          {group && <T tone="detail" muted>{t('Učesnici razgovora')}</T>}
          {!thread.restricted && thread.members?.map(person=><Row key={person.id} label={person.name || t('Bivši korisnik')}
            leading={person.name?<Portrait name={person.name} flat size={32}
              avatarId={faces.includes(person)?person.avatarId:null}/>:undefined} detail={person.owner?t('Objavio zadatak'):undefined}
            disabled={!person.name} onPress={()=>open('/osoba/'+person.id)}/>)}
          {(canReportPost || !!him?.id) && <Rule/>}
          {canReportPost && <Row icon={FlagIcon} label={t('Prijavite poruku')} onPress={()=>report(true)}/>}
          {him?.id && <Row icon={FlagIcon} label={t('Prijavite osobu')} onPress={()=>open('/podrska?personId='+him.id)}/>}
        </>}
    </Sheet>}
  </Screen>
}

const s=StyleSheet.create({
  header:{flexDirection:'row',paddingHorizontal:7,paddingVertical:5,alignItems:'center',gap:4,
    borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  headline:{flexDirection:'row',alignItems:'center',flex:1,gap:10,minHeight:48},
  channels:{paddingHorizontal:14,gap:8},
  faces:{flexDirection:'row',alignItems:'center'},
  cluster:{width:46,height:46},
  ring:{padding:2,backgroundColor:color.paper,borderRadius:24},
  groupLink:{flexDirection:'row',alignItems:'center',justifyContent:'center',gap:5,
    minWidth:48,minHeight:48,paddingHorizontal:9,borderRadius:24,backgroundColor:color.tint},
  tight:{gap:7},
  pair:{flexDirection:'row',alignItems:'flex-end'},
  half:{flex:1},
  surface:{backgroundColor:color.paper,maxWidth:roomWidth,width:'100%',alignSelf:'center'},
  list:{paddingHorizontal:12,paddingTop:12,paddingBottom:18,width:'100%',alignSelf:'center'},
  noteOnly:{flexGrow:1,justifyContent:'flex-end'},
  groupPrivacy:{textAlign:'center',alignSelf:'center',maxWidth:440,paddingHorizontal:28,paddingVertical:24},
  jump:{...lift,position:'absolute',bottom:14,right:17},
})
