import { memo, useCallback, useMemo, useState } from 'react'
import { FlatList, StyleSheet, View, useWindowDimensions, type ListRenderItem } from 'react-native'
import { router } from 'expo-router'
import { ImageIcon, MicrophoneIcon } from '@/ui/icons'
import { useLocale, useT, type Translator } from '@/i18n'
import { usePages, useTerm } from '@/data/pages'
import { Portrait, Retry } from '@/account/shared'
import { Art } from '@/ui/art'
import { Chip, Row, T, Touch } from '@/ui/controls'
import { MainHeader } from '@/ui/main-header'
import { ListLoading } from '@/ui/loading'
import { SearchBar } from '@/ui/search'
import { Empty, Loading, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { Receipt } from './bubble'
import { useResults } from './use-results'
import { compactTime, delivery, inboxChannels, threadLink, type Conversation } from './models'

function preview(item:Conversation,t:Translator) {
  const p = item.last
  if (!p) return t('Otvorite razgovor')
  const body = p.kind === 'MESSAGE_VOICE' ? t('Glasovna poruka') :
    p.kind === 'MESSAGE_PHOTO' ? t('Fotografija') : p.text?.replace(/\s+/g,' ') ?? ''
  if (p.mine) return t('Vi: {text}',{ text:body })
  if (item.kind==='GROUP' && p.author.name) return t('{name}: {text}',{ name:p.author.name,text:body })
  return body
}

const ConversationLine = memo(function ConversationLine({ item, context, narrow, stacked }: {
  item: Conversation; context:boolean; narrow:boolean; stacked:boolean
}) {
  const { language,t } = useLocale()
  const group=item.kind==='GROUP'
  const name = group ? t('Zajednički razgovor') : item.restricted ? t('Kontakt nije dostupan') :
    item.partner?.name || t('Bivši korisnik')
  const last = item.last
  const unread = item.unread>0
  const status = last && delivery(last,item.kind==='GROUP',item.otherReadThrough)
  const size=narrow?48:56
  const message=preview(item,t)
  const topic=!context && !item.restricted && item.title!==name && item.title!==message ? item.title : ''
  const primary=group && topic?topic:name
  const secondary=group && topic?name:topic
  const time=last?compactTime(last.at,language):''
  const badge=unread && <View style={s.dot}>
    <T tone="label" ink={color.paper}>{item.unread>99?'99+':item.unread}</T>
  </View>
  const stamp=!!time && <T tone={unread?'label':'small'} style={s.time}
    ink={unread?color.green:color.secondary}>{time}</T>
  const Attachment = last?.kind==='MESSAGE_VOICE'?MicrophoneIcon:last?.kind==='MESSAGE_PHOTO'?ImageIcon:null
  return <Touch testID={'thread-'+item.id} style={[s.row,narrow&&s.tight]} quiet onPress={() => router.push(threadLink(item))}
    accessibilityLabel={[primary,secondary,message,time,unread?t('Nepročitane poruke')+' '+item.unread:
      status==='read'?t('Pročitano'):status?t('Poslato'):''].filter(Boolean).join(', ')}>
    {group ? <View style={[s.group,{width:size,height:size}]}><Art name="people" size={size-12}/></View> :
      <Portrait flat size={size} name={name} avatarId={item.restricted?null:item.partner?.avatarId ?? null} />}
    <View style={s.summary}>
      <View style={s.line}>
        <T tone="action" style={[s.fill,s.name]} numberOfLines={stacked?2:1}>{primary}</T>
        {!stacked && stamp}
      </View>
      {!!secondary && <T tone="small" muted numberOfLines={1}>{secondary}</T>}
      <View style={s.line}>
        {status && <Receipt status={status}/>}
        {Attachment && <Attachment size={16} color={unread?color.green:color.secondary}/>}
        <T style={s.fill} tone={unread?'action':'detail'} muted={!unread} numberOfLines={stacked?2:1}>{message}</T>
        {!stacked && badge}
      </View>
      {stacked && (!!time || unread) && <View style={s.meta}>{stamp}{badge}</View>}
    </View>
  </Touch>
})

export function Inbox({ taskId, hasGroup=false, search }: { taskId?:string; hasGroup?:boolean; search?:{ open:boolean; value:string } }) {
  const t = useT()
  const [text,change] = useState('')
  const [unread,select] = useState(false)
  const { width,fontScale } = useWindowDimensions()
  const stack = width<365 || fontScale>1.2
  const narrow=width<360 || fontScale>1.25
  const stacked=width/fontScale<295
  const term=(search?.value ?? text).slice(0,120)
  const query = useTerm(term)
  const searching = query!==term.trim()
  const result = usePages<Conversation>('messages.list',{taskId,unread,query:query||undefined},
    last => ({beforeAt:last.last?.at,beforeId:last.id}),{staleTime:15_000,enabled:!searching})
  const filtered = !!query || unread
  const {rows:data,starter}=useMemo(()=>inboxChannels(result.items,taskId,hasGroup,filtered),
    [result.items,taskId,hasGroup,filtered])
  const filterKey=JSON.stringify([taskId,query,unread])
  const list=useResults(result,filterKey,data.length,searching)
  const renderRow=useCallback<ListRenderItem<Conversation>>(({item})=>
    <ConversationLine item={item} context={!!taskId} narrow={narrow} stacked={stacked}/>,[taskId,narrow,stacked])
  const divider=useCallback(()=><View style={[s.divider,{marginLeft:narrow?58:68}]}/>,[narrow])
  const empty = filtered ? t('Nema razgovora za ovaj izbor') : t('Još nema poruka')
  const explanation = query ? t('Proverite ime ili naslov zadatka.') :
    unread ? t('Pročitali ste sve poruke.') : taskId ? t('Razgovor možete započeti uz prijavu ili dogovor.') :
    t('Ovde ćete pronaći razgovore uz prijave i dogovore.')
  return <View style={s.fill}>
    <View style={[s.tools,!search&&stack&&s.stack]}>
      {!search ? <View style={stack?s.full:s.fill}><SearchBar text={text} change={change} limit={120}
        testID="messages-search" hint={taskId?t('Ime osobe'):t('Ime ili zadatak')} /></View> :
        <Chip testID="all-conversations" label={t('Svi razgovori')} selected={!unread} onPress={()=>select(false)}/>}
      <Chip testID="unread-only" label={t('Nepročitane')} selected={unread}
        onPress={()=>select(value=>!value)}/>
    </View>
    {list.loading ? <View style={s.loading}><ListLoading variant="messages" count={3}/></View> :
      list.failed ? <Retry error={result.error} reload={list.reload}/> :
      <FlatList key={filterKey} testID="inbox" data={data} keyExtractor={key}
        keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" initialNumToRender={10}
        contentContainerStyle={s.list} onRefresh={list.refresh} refreshing={list.refreshing}
        onEndReached={list.more} onEndReachedThreshold={.45} ItemSeparatorComponent={divider}
        ListHeaderComponent={starter && !searching ? <Row testID="task-group" label={t('Zajednički razgovor')}
          art="people" onPress={()=>router.push('/razgovor/'+taskId)}/> : undefined}
        ListEmptyComponent={searching?undefined:<Empty title={empty} detail={explanation} art={filtered?undefined:'chat'}
          action={filtered&&!search?.value?t('Svi razgovori'):undefined} onPress={()=>{change('');select(false)}}/>}
        ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
          <Retry error={result.error} reload={list.next}/>:undefined}
        renderItem={renderRow}/>}
  </View>
}

const key=(row:Conversation)=>row.id

export function Messages() {
  const t = useT()
  const [open,toggle]=useState(false)
  const [value,onChange]=useState('')
  return <Screen testID="messages" tab scroll={false} header={<MainHeader title={t('Poruke')}
    search={{open,toggle,value,onChange,hint:t('Ime ili zadatak'),testID:'messages-search'}}/>}>
    <Inbox search={{open,value}} />
  </Screen>
}

const s=StyleSheet.create({
  fill:{flex:1},
  full:{width:'100%'},
  stack:{flexDirection:'column',alignItems:'flex-start'},
  tools:{paddingHorizontal:18,paddingTop:5,paddingBottom:7,flexDirection:'row',alignItems:'center',
    flexWrap:'wrap',gap:8,maxWidth:760,alignSelf:'center',width:'100%'},
  list:{flexGrow:1,paddingHorizontal:18,paddingBottom:20,maxWidth:760,width:'100%',alignSelf:'center'},
  loading:{paddingHorizontal:18,paddingTop:6},
  row:{flexDirection:'row',gap:12,paddingVertical:13,alignItems:'center'},
  tight:{gap:10,paddingVertical:10},
  name:{fontSize:17,lineHeight:26},
  summary:{flex:1,gap:2},
  line:{flexDirection:'row',gap:6,alignItems:'center'},
  meta:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:6,flexWrap:'wrap'},
  time:{fontVariant:['tabular-nums']},
  divider:{height:StyleSheet.hairlineWidth,backgroundColor:color.line},
  group:{borderRadius:28,backgroundColor:color.tint,alignItems:'center',justifyContent:'center'},
  dot:{alignItems:'center',justifyContent:'center',minWidth:22,minHeight:22,borderRadius:20,paddingHorizontal:6,backgroundColor:color.green},
})
