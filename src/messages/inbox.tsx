import { memo, useCallback, useState, type ReactNode } from 'react'
import { FlatList, StyleSheet, View, useWindowDimensions, type ListRenderItem } from 'react-native'
import { router } from 'expo-router'
import { ImageIcon, MicrophoneIcon } from 'phosphor-react-native'
import { useLocale, useT, type Translator } from '@/i18n'
import { usePages, useTerm } from '@/data/pages'
import { Portrait, Retry } from '@/account/shared'
import { Art } from '@/ui/art'
import { Chip, T, Touch } from '@/ui/controls'
import { MainHeader } from '@/ui/main-header'
import { ListLoading } from '@/ui/loading'
import { SearchBar } from '@/ui/search'
import { Empty, Loading, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { Receipt } from './bubble'
import { compactTime, delivery, threadLink, type Conversation } from './models'

function preview(item:Conversation,t:Translator) {
  const p = item.last
  if (!p) return t('Otvorite razgovor')
  const body = p.kind === 'MESSAGE_VOICE' ? t('Glasovna poruka') :
    p.kind === 'MESSAGE_PHOTO' ? t('Fotografija') : p.text?.replace(/\s+/g,' ') ?? ''
  if (p.mine) return t('Vi: {text}',{ text:body })
  if (item.kind==='GROUP' && p.author.name) return t('{name}: {text}',{ name:p.author.name,text:body })
  return body
}

const ConversationLine = memo(function ConversationLine({ item, context = false }: {
  item: Conversation; context?:boolean
}) {
  const { language,t } = useLocale()
  const name = item.kind==='GROUP' ? t('Zajednički razgovor') : item.partner?.name || t('Bivši korisnik')
  const last = item.last
  const unread = item.unread>0
  const status = last && delivery(last,item.kind==='GROUP',item.otherReadThrough)
  const Attachment = last?.kind==='MESSAGE_VOICE'?MicrophoneIcon:last?.kind==='MESSAGE_PHOTO'?ImageIcon:null
  return <Touch testID={'thread-'+item.id} style={s.row} quiet onPress={() => router.push(threadLink(item))}>
    {item.kind==='GROUP' ? <View style={s.group}><Art name="people" size={36}/></View> :
      <Portrait flat size={53} name={name} avatarId={item.partner?.avatarId ?? null} />}
    <View style={s.summary}>
      <View style={s.line}>
        <T tone="action" style={s.fill} numberOfLines={1}>{name}</T>
        {last && <T tone={unread?'label':'small'} style={s.time} ink={unread?color.green:color.secondary}>{compactTime(last.at,language)}</T>}
      </View>
      {!context && !item.restricted && <T tone="small" muted numberOfLines={1}>{item.title}</T>}
      <View style={s.line}>
        {status && <Receipt status={status}/>}
        {Attachment && <Attachment size={16} color={unread?color.green:color.secondary}/>}
        <T style={s.fill} tone={unread?'action':'detail'} muted={!unread} numberOfLines={1}>{preview(item,t)}</T>
        {unread && <View style={s.dot}><T tone="label" ink={color.paper}>{item.unread>99?'99+':item.unread}</T></View>}
      </View>
    </View>
  </Touch>
})

export function Inbox({ taskId, starter, search }: { taskId?:string; starter?:ReactNode; search?:{ open:boolean; value:string } }) {
  const t = useT()
  const [text,change] = useState('')
  const [unread,select] = useState(false)
  const [refreshing,refresh] = useState(false)
  const { width,fontScale } = useWindowDimensions()
  const stack = width<365 || fontScale>1.2
  const term=(search?.value ?? text).slice(0,120)
  const query = useTerm(term)
  const searching = query!==term.trim()
  const result = usePages<Conversation>('messages.list',{taskId,unread,query:query||undefined},
    last => ({beforeAt:last.last?.at,beforeId:last.id}),{staleTime:15_000,enabled:!searching})
  const data = result.items
  const filtered = !!query || unread
  const reload=async () => {
    if (searching || result.isFetching) return
    refresh(true)
    try { await result.refetch({cancelRefetch:false}) } finally { refresh(false) }
  }
  const renderRow=useCallback<ListRenderItem<Conversation>>(({item})=>
    <ConversationLine item={item} context={!!taskId}/>,[taskId])
  const empty = filtered ? t('Nema razgovora za ovaj izbor') : t('Još nema poruka')
  const explanation = query ? t('Proverite ime ili naslov zadatka.') :
    unread ? t('Pročitali ste sve poruke.') : taskId ? t('Razgovor možete započeti uz prijavu ili dogovor.') :
    t('Ovde ćete pronaći razgovore uz prijave i dogovore.')
  return <View style={s.fill}>
    {starter}
    <View style={[s.tools,!search&&stack&&s.stack]}>
      {!search ? <View style={stack?s.full:s.fill}><SearchBar text={text} change={change} limit={120}
        testID="messages-search" hint={taskId?t('Ime osobe'):t('Ime ili zadatak')} /></View> :
        <Chip testID="all-conversations" label={t('Svi razgovori')} selected={!unread} onPress={()=>select(false)}/>}
      <Chip testID="unread-only" label={t('Nepročitane')} selected={unread}
        onPress={()=>select(value=>!value)}/>
    </View>
    {result.isPending ? <View style={s.loading}><ListLoading variant="messages" count={3}/></View> :
      result.isError && !result.isFetchNextPageError ? <Retry error={result.error} reload={()=>void result.refetch()}/> :
      <FlatList key={JSON.stringify([taskId,query,unread])} testID="inbox" data={data} keyExtractor={key}
        keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" initialNumToRender={10}
        contentContainerStyle={s.list} onRefresh={()=>void reload()} refreshing={refreshing}
        onEndReached={searching?undefined:result.more} onEndReachedThreshold={.45} ItemSeparatorComponent={Divider}
        ListEmptyComponent={searching?undefined:<Empty title={empty} detail={explanation} art={filtered?undefined:'chat'}
          action={filtered&&!search?.value?t('Svi razgovori'):undefined} onPress={()=>{change('');select(false)}}/>}
        ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
          <Retry error={result.error} reload={()=>void result.fetchNextPage()}/>:undefined}
        renderItem={renderRow}/>}
  </View>
}

const key=(row:Conversation)=>row.id
function Divider() { return <View style={s.divider}/> }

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
  row:{flexDirection:'row',gap:12,paddingVertical:12,alignItems:'center'},
  summary:{flex:1,gap:2},
  line:{flexDirection:'row',gap:6,alignItems:'center'},
  time:{fontVariant:['tabular-nums']},
  divider:{height:StyleSheet.hairlineWidth,backgroundColor:color.line,marginLeft:65},
  group:{width:53,height:53,borderRadius:27,backgroundColor:color.tint,alignItems:'center',justifyContent:'center'},
  dot:{alignItems:'center',justifyContent:'center',minWidth:22,minHeight:22,borderRadius:20,paddingHorizontal:6,backgroundColor:color.green},
})
