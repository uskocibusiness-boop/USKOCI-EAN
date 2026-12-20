import { useCallback, useMemo, useRef, useState, type ComponentRef, type ReactNode } from 'react'
import { FlatList, Keyboard, StyleSheet, TextInput, View, useWindowDimensions, type ListRenderItem } from 'react-native'
import { router } from 'expo-router'
import {
  ArrowDownIcon, ArrowLeftIcon, ChatTextIcon, DotsThreeIcon, FlagIcon, UserIcon,
} from 'phosphor-react-native'
import { useT } from '@/i18n'
import { useAccount } from '@/auth/account'
import { back, Portrait, Retry } from '@/account/shared'
import { MediaPhoto } from '@/media'
import { Art } from '@/ui/art'
import { ListLoading } from '@/ui/loading'
import { IconButton, LinkButton, Row, T, Touch } from '@/ui/controls'
import { Empty, Loading, Screen, Sheet } from '@/ui/page'
import { color, lift } from '@/ui/theme'
import { contextLink, delivery, postSelection, type Post, type Thread } from './models'
import { Bubble } from './bubble'
import { Composer } from './composer'
import { useThread } from './use-thread'

const readView = { viewAreaCoveragePercentThreshold:20, minimumViewTime:90 }
function RoomTitle({ thread, menu }: { thread:Thread; menu:()=>void }) {
  const t=useT()
  const name=thread.partner?.name || (thread.kind==='GROUP'?t('Zajednički razgovor'):t('Bivši korisnik'))
  return <View style={s.header}>
    <IconButton icon={ArrowLeftIcon} label={t('Nazad')} plain onPress={back}/>
    <Touch style={s.headline} onPress={menu} quiet accessibilityLabel={name+', '+t('Opcije razgovora')}>
      {thread.partner ? <Portrait name={name} avatarId={thread.partner.avatarId} size={38} flat/> :
        <Art name="people" size={35}/>}
      <View style={{flex:1,gap:2}}>
        <T tone="action" numberOfLines={1}>{name}</T>
        {!thread.restricted && <T tone="small" numberOfLines={1} muted>{thread.title}</T>}
      </View>
    </Touch>
    <IconButton testID="thread-menu" icon={DotsThreeIcon} size={27} label={t('Opcije razgovora')} plain onPress={menu}/>
  </View>
}

type RoomProps={ id:string; navigation?:(menu:()=>void)=>ReactNode; groupId?:string }
export function Room(props:RoomProps) {
  const {account}=useAccount()
  return <Conversation key={account.userId+'-'+props.id} {...props}/>
}

const anchoring={minIndexForVisible:0,autoscrollToTopThreshold:45}
const postKey=(post:Post)=>post.id
function Conversation({id,navigation,groupId}:RoomProps) {
  const t=useT()
  const [menu,setMenu]=useState(false)
  const [selected,select]=useState<string>()
  const [reporting,report]=useState(false)
  const [canWrite,ready]=useState(true)
  const input=useRef<ComponentRef<typeof TextInput>>(null)
  const list=useRef<FlatList<Post>>(null)
  const {width,height}=useWindowDimensions()
  const photoWidth=Math.min(275,Math.max(112,Math.floor((width-68)*.78)))
  const result=useThread(id,menu || !!selected || reporting)
  const {thread,posts,near,reach,sent,unreadId}=result
  const group=thread?.kind==='GROUP'
  const through=thread?.otherReadThrough ?? null
  // Resolve the current authorized row on each revision. Never keep a copy
  // of a removed message, portrait or attachment in an open sheet.
  const selection=postSelection(posts,selected)
  const target=selection?.post
  const picture=selection?.picture
  const reducedList=useMemo(()=>reporting?posts.filter(p=>!p.mine):[],[reporting,posts])
  const close=()=>{setMenu(false);select(undefined);report(false)}
  const latest=useCallback(() => {
    requestAnimationFrame(()=>list.current?.scrollToOffset({offset:0,animated:false}))
  },[])
  const afterSend=useCallback((position:number)=>{sent(position);latest()},[sent,latest])
  const open=(path:string)=>{close();router.push(path)}
  const showMenu=()=>{Keyboard.dismiss();setMenu(true)}
  const showPost=useCallback((messageId:string)=>{Keyboard.dismiss();select(messageId)},[])
  const write=()=>{close();requestAnimationFrame(()=>input.current?.focus())}
  const renderPost=useCallback<ListRenderItem<Post>>(({item,index})=>
    <Bubble message={item} newer={posts[index-1]} older={posts[index+1]}
      status={delivery(item,group,through)} group={group} select={showPost} photoWidth={photoWidth}
      unread={unreadId===item.id} nextUnread={!!unreadId && unreadId===posts[index-1]?.id}/>,
    [posts,group,through,showPost,photoWidth,unreadId])
  const more=()=>{
    if (result.active && result.hasNextPage && !result.isFetching && !result.isError && !near)
      void result.fetchNextPage({ cancelRefetch:false })
  }
  if (!thread || (result.isError && !result.isFetchNextPageError)) {
    return <Screen header={navigation?.(back)} title={t('Poruke')} onBack={back}>
      {result.isPending ? <ListLoading count={1} variant="chat"/> :
        <Retry error={result.error} reload={()=>void result.refetch()}/>}
    </Screen>
  }
  const path=contextLink(thread)
  const him=thread.partner
  const waiting=thread.kind==='APPLICATION' && !thread.owner && !thread.last && !thread.restricted
  const reportAction=target && !target.mine ?
    <Row danger icon={FlagIcon} label={t('Prijavite poruku')} onPress={()=>open('/podrska?messageId='+target.id)}/> : null
  return <Screen testID="room" keyboard scroll={false} style={s.surface}
    header={navigation?.(showMenu)??<RoomTitle thread={thread} menu={showMenu}/>}
    footer={thread.writable ? <Composer id={id} sent={afterSend} input={input} ready={ready}/> :
      <T muted tone="detail" style={{textAlign:'center'}}>{waiting ? t('Možete odgovoriti kada vam se javi osoba koja je objavila zadatak.') :
        t('Ovaj razgovor je zatvoren.')}</T>}>
    {!posts.length ? <Empty art={group?'people':'chat'} title={group ? t('Zajednički razgovor') : t('Privatan razgovor')}
      detail={group ? t('Poruke ovde vide učesnici grupe. Lične podatke razmenite privatno.') :
        t('Ove poruke ostaju između vas dvoje i posle izbora.')}/> :
      <FlatList testID="thread-posts" ref={list} inverted data={posts} keyExtractor={postKey}
        viewabilityConfig={readView} onViewableItemsChanged={result.onViewableItemsChanged}
        keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" initialNumToRender={14}
        windowSize={7} onScroll={e=>reach(e.nativeEvent.contentOffset.y)} scrollEventThrottle={96}
        contentContainerStyle={s.list} maintainVisibleContentPosition={anchoring}
        onEndReached={more} onEndReachedThreshold={.28}
        ListFooterComponent={result.isFetchingNextPage ? <Loading/> :
          result.isFetchNextPageError ? <Retry error={result.error} reload={()=>void result.fetchNextPage()}/> :
          result.hasNextPage ? <LinkButton label={t('Starije poruke')} disabled={result.isFetching}
            onPress={()=>void result.fetchNextPage({cancelRefetch:false})}/> :
          group ? <T tone="small" style={s.groupTitle} muted>{t('Zajednički razgovor')}</T> : undefined}
        renderItem={renderPost}/>}
    {!near && <IconButton style={s.jump} icon={ArrowDownIcon} label={t('Najnovije poruke')}
      onPress={latest} badge={thread.unread} ink={color.green}/>}
    <Sheet visible={menu || !!selected} onClose={close}
      title={picture?t('Fotografija'):selected||reporting?t('Prijavite poruku'):t('Opcije razgovora')}>
      {selected && !target ? <T muted>{t('Ovaj sadržaj više nije dostupan.')}</T> :
        picture ? <>
          <MediaPhoto mediaId={picture} label={t('Fotografija')} fit="contain"
            style={{width:'100%',height:Math.max(165,Math.min(height*.55,width*1.15)),borderRadius:14}}/>
          {thread.writable && canWrite && <Row icon={ChatTextIcon} testID="photo-write" label={t('Napišite poruku')} onPress={write}/>}
          {reportAction}
        </> : target ? <>
          <T numberOfLines={3}>{target.text || t('Glasovna poruka')}</T>
          {reportAction}
        </> : reporting ? <>
          {reducedList.map(p=><Row key={p.id} label={p.text?.slice(0,94) || (p.kind==='MESSAGE_PHOTO' ?
            t('Fotografija'):t('Glasovna poruka'))} detail={p.author.name ?? undefined}
            onPress={()=>select(p.id)}/>)}
        </> : <>
          {!thread.restricted && <T tone="card">{thread.title}</T>}
          {groupId && <Row art="people" label={t('Zajednički razgovor')} onPress={()=>open('/razgovor/'+groupId)}/>}
          {path && !navigation && <Row label={thread.agreementId?t('Pogledajte dogovor'):t('Pogledajte zadatak')}
            art={thread.agreementId?'agreements':'document'} onPress={()=>open(path)} />}
          {him?.name && <Row icon={UserIcon} label={him.name} onPress={()=>open('/osoba/'+him.id)}/>}
          {group && <T tone="detail" muted>{t('Učesnici razgovora')}</T>}
          {thread.members?.map(person=><Row key={person.id} label={person.name || t('Bivši korisnik')}
            icon={UserIcon} detail={person.owner?t('Objavio zadatak'):undefined}
            disabled={!person.name} onPress={()=>open('/osoba/'+person.id)}/>)}
          {posts.some(p=>!p.mine) && <Row icon={FlagIcon} label={t('Prijavite poruku')} onPress={()=>report(true)}/>}
          {him?.id && <Row icon={FlagIcon} label={t('Prijavite osobu')} onPress={()=>open('/podrska?personId='+him.id)}/>}
        </>}
    </Sheet>
  </Screen>
}

const s=StyleSheet.create({
  header:{flexDirection:'row',paddingHorizontal:7,paddingVertical:5,alignItems:'center',gap:4,
    borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  headline:{flexDirection:'row',alignItems:'center',flex:1,gap:10,minHeight:47},
  surface:{backgroundColor:color.wash},
  list:{paddingHorizontal:12,paddingTop:12,paddingBottom:18,maxWidth:750,width:'100%',alignSelf:'center'},
  groupTitle:{textAlign:'center',alignSelf:'center',paddingVertical:10},
  jump:{...lift,position:'absolute',bottom:14,right:17},
})
