import { memo, useCallback, useMemo, useRef, useState, type ReactNode } from 'react'
import { FlatList, Keyboard, StyleSheet, View } from 'react-native'
import { router } from 'expo-router'
import {
  ArrowDownIcon, ArrowLeftIcon, CheckIcon, ChecksIcon, DotsThreeIcon, FlagIcon, UserIcon,
} from 'phosphor-react-native'
import { useLocale, useT } from '@/i18n'
import { localeTags, type Language } from '@/region'
import { back, Portrait, Retry } from '@/account/shared'
import { MediaPhoto, VoicePlayer } from '@/media'
import { Art } from '@/ui/art'
import { ListLoading } from '@/ui/loading'
import { IconButton, LinkButton, Row, T, Touch } from '@/ui/controls'
import { Empty, Loading, Screen, Sheet } from '@/ui/page'
import { color, lift } from '@/ui/theme'
import { contextLink, type Post, type Thread } from './models'
import { Composer } from './composer'
import { useThread } from './use-thread'

const readView = { viewAreaCoveragePercentThreshold:20, minimumViewTime:90 }
const clocks=new Map<Language,Intl.DateTimeFormat>()
function time(iso:string,lang:Language) {
  if (!clocks.has(lang)) clocks.set(lang,new Intl.DateTimeFormat(localeTags[lang],{hour:'2-digit',minute:'2-digit',hourCycle:'h23'}))
  return clocks.get(lang)!.format(new Date(iso))
}

function RoomTitle({ thread, menu }: { thread:Thread; menu:()=>void }) {
  const t=useT()
  const name=thread.partner?.name || (thread.kind==='GROUP'?t('Zajednički razgovor'):t('Bivši korisnik'))
  return <View style={s.header}>
    <IconButton icon={ArrowLeftIcon} label={t('Nazad')} plain onPress={back}/>
    <Touch style={s.headline} onPress={menu} quiet>
      {thread.partner ? <Portrait name={name} avatarId={thread.partner.avatarId} size={35}/> :
        <Art name="people" size={35}/>}
      <View style={{flex:1,gap:2}}>
        <T tone="action" numberOfLines={1}>{name}</T>
        <T tone="small" numberOfLines={1} muted>{thread.title}</T>
      </View>
    </Touch>
    <IconButton testID="thread-menu" icon={DotsThreeIcon} size={27} label={t('Opcije razgovora')} plain onPress={menu}/>
  </View>
}

const Bubble=memo(function Bubble({ message:p, older, newer, read, group, options, photo }: {
  message:Post; older?:Post; newer?:Post; read:boolean; group:boolean; options:(p:Post)=>void; photo:(id:string)=>void
}) {
  const {language,t}=useLocale()
  const own=p.mine
  const date=new Date(p.at)
  const stamp=!older || date.toDateString()!==new Date(older.at).toDateString()
  const start=stamp || older?.author.id!==p.author.id
  const last=!newer || newer.author.id!==p.author.id
  const Icon=read ? ChecksIcon : CheckIcon
  return <View style={{gap:6}}>
    {stamp && <T tone="small" muted style={s.date}>
      {date.toLocaleDateString(localeTags[language],{year:'numeric',month:'short',day:'numeric'})}
    </T>}
    <View style={[s.bubble,own?s.mine:s.theirs,{marginTop:start?10:3},last&&(own?s.mineTail:s.theirTail)]}>
      {group && !own && start && <T tone="label" ink={color.green}>{p.author.name || t('Bivši korisnik')}</T>}
      {p.text ? <T selectable onLongPress={own ? undefined : () => options(p)}>{p.text}</T> :
        p.mediaId && p.kind==='MESSAGE_PHOTO' ?
          <Touch accessibilityLabel={t('Uvećajte fotografiju')} onPress={() => photo(p.mediaId!)}
            onLongPress={() => options(p)}><MediaPhoto mediaId={p.mediaId} label={t('Fotografija')}
              style={s.photo} /></Touch> :
        p.mediaId && p.kind==='MESSAGE_VOICE' ? <VoicePlayer mediaId={p.mediaId} durationMs={p.durationMs}/> : null}
      <View style={s.stamp}>
        <T tone="small" muted>{time(p.at,language)}</T>
        {own && !group && <View accessible accessibilityLabel={read?t('Pročitano'):t('Poslato')}>
          <Icon size={16} color={read?color.green:color.secondary}/></View>}
      </View>
    </View>
  </View>
})

export function Room({ id, navigation, groupId }: {
  id:string; navigation?:(menu:()=>void)=>ReactNode; groupId?:string
}) {
  const t=useT()
  const [menu,setMenu]=useState(false)
  const [target,options]=useState<Post>()
  const [picture,photo]=useState<string>()
  const [reporting,report]=useState(false)
  const result=useThread(id,menu || !!target || !!picture || reporting)
  const {thread,posts,near,reach}=result
  const reducedList = useMemo(() => posts.filter(p => !p.mine),[posts])
  const close = () => {setMenu(false);options(undefined);photo(undefined);report(false)}
  const list=useRef<FlatList<Post>>(null)
  const latest = useCallback(() => {
    requestAnimationFrame(() => list.current?.scrollToOffset({offset:0,animated:false}))
    reach(0)
  },[reach])
  const open=(path:string) => { close(); router.push(path) }
  const showMenu=() => { Keyboard.dismiss(); setMenu(true) }
  if (!thread || (result.isError && !result.isFetchNextPageError)) {
    return <Screen header={navigation?.(back)} title={t('Poruke')} onBack={back}>
      {result.isPending ? <ListLoading count={1} variant="chat"/> :
        <Retry error={result.error} reload={() => void result.refetch()}/>}
    </Screen>
  }
  const group=thread.kind==='GROUP'
  const path=contextLink(thread)
  const him=thread.partner
  const waiting=thread.kind==='APPLICATION' && !thread.owner && !thread.last
  const canReport=!!target && !target.mine
  return <Screen testID="room" keyboard scroll={false}
    header={navigation?.(showMenu)??<RoomTitle thread={thread} menu={showMenu}/>}
    footer={thread.writable ? <Composer id={id} sent={latest}/> :
      <T muted tone="detail" style={{textAlign:'center'}}>{waiting ? t('Možete odgovoriti kada vam se javi osoba koja je objavila zadatak.') :
        t('Ovaj razgovor je zatvoren.')}</T>}>
    {!posts.length ? <Empty art={group?'people':'chat'} title={group ? t('Zajednički razgovor') : t('Privatan razgovor')}
      detail={group ? t('Poruke ovde vide učesnici grupe. Lične podatke razmenite privatno.') :
        t('Ove poruke ostaju između vas dvoje i posle izbora.')}/> :
      <FlatList key={id} testID="thread-posts" ref={list} inverted data={posts} keyExtractor={p => p.id}
        viewabilityConfig={readView} onViewableItemsChanged={result.onViewableItemsChanged}
        keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" initialNumToRender={14}
        windowSize={7} onScroll={e => reach(e.nativeEvent.contentOffset.y)} scrollEventThrottle={96}
        contentContainerStyle={s.list} maintainVisibleContentPosition={{minIndexForVisible:0,autoscrollToTopThreshold:45}}
        ListFooterComponent={result.isFetchingNextPage ? <Loading/> :
          result.isFetchNextPageError ? <Retry error={result.error} reload={() => void result.fetchNextPage()}/> :
          result.hasNextPage ? <LinkButton label={t('Starije poruke')} onPress={() => void result.fetchNextPage()}/> :
          group ? <T tone="small" style={s.date} muted>{t('Zajednički razgovor')}</T> : undefined}
        renderItem={({item,index}) => <Bubble message={item} newer={posts[index-1]} older={posts[index+1]}
          group={group} options={options} photo={photo} read={(thread.otherReadThrough??0)>=item.position} />} />}
    {!near && <IconButton style={s.jump} icon={ArrowDownIcon} label={t('Najnovije poruke')}
      onPress={latest} badge={thread.unread} ink={color.green}/>}
    <Sheet visible={menu||!!target||!!picture} onClose={close}
      title={picture?t('Fotografija'):target||reporting?t('Prijavite poruku'):t('Opcije razgovora')}>
      {picture ? <MediaPhoto mediaId={picture} label={t('Fotografija')} fit="contain" style={{width:'100%',aspectRatio:1}}/> :
        canReport ? <>
          <T numberOfLines={3}>{target.text || (target.kind==='MESSAGE_PHOTO' ? t('Fotografija') : t('Glasovna poruka'))}</T>
          <Row danger icon={FlagIcon} label={t('Prijavite poruku')} onPress={() => open('/podrska?messageId='+target.id)}/>
        </> : reporting ? <>
          {reducedList.map(p => <Row key={p.id} label={p.text?.slice(0,94) || (p.kind==='MESSAGE_PHOTO' ?
            t('Fotografija'):t('Glasovna poruka'))} detail={p.author.name ?? undefined}
            onPress={() => options(p)}/>)}
        </> : <>
          <T tone="card">{thread.title}</T>
          {groupId && <Row art="people" label={t('Zajednički razgovor')} onPress={()=>open('/razgovor/'+groupId)}/>}
          {path && !navigation && <Row label={thread.agreementId?t('Pogledajte dogovor'):t('Pogledajte zadatak')}
            art={thread.agreementId?'agreements':'document'} onPress={() => open(path)} />}
          {him?.name && <Row icon={UserIcon} label={him.name} onPress={() => open('/osoba/'+him.id)}/>}
          {group && <T tone="detail" muted>{t('Učesnici razgovora')}</T>}
          {thread.members?.map(person => <Row key={person.id} label={person.name || t('Bivši korisnik')}
            icon={UserIcon} detail={person.owner?t('Objavio zadatak'):undefined}
            disabled={!person.name} onPress={() => open('/osoba/'+person.id)} />)}
          {reducedList.length>0 && <Row icon={FlagIcon} label={t('Prijavite poruku')} onPress={() => report(true)}/>}
          {him?.id && <Row icon={FlagIcon} label={t('Prijavite osobu')} onPress={() => open('/podrska?personId='+him.id)}/>}
        </>}
    </Sheet>
  </Screen>
}
const s=StyleSheet.create({
  header:{flexDirection:'row',paddingHorizontal:8,paddingVertical:8,alignItems:'center',gap:6,
    borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  headline:{flexDirection:'row',alignItems:'center',flex:1,gap:10,minHeight:47},
  list:{paddingHorizontal:17,paddingVertical:14,maxWidth:750,width:'100%',alignSelf:'center'},
  date:{textAlign:'center',alignSelf:'center',paddingVertical:10},
  bubble:{maxWidth:'87%',paddingHorizontal:13,paddingVertical:9,borderRadius:19,gap:3},
  mine:{alignSelf:'flex-end',backgroundColor:color.tint},
  theirs:{alignSelf:'flex-start',backgroundColor:'#F2F4F5'},
  mineTail:{borderBottomRightRadius:5},
  theirTail:{borderBottomLeftRadius:5},
  stamp:{alignSelf:'flex-end',gap:4,flexDirection:'row',alignItems:'center'},
  photo:{width:205,height:220,borderRadius:14},
  jump:{...lift,position:'absolute',bottom:14,right:17},
})
