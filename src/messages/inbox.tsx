import { memo, useState, type ReactNode } from 'react'
import { FlatList, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router } from 'expo-router'
import { ChecksIcon } from 'phosphor-react-native'
import { useLocale, useT, type Translator } from '@/i18n'
import { usePages, useTerm } from '@/data/pages'
import { Portrait, Retry } from '@/account/shared'
import { Art } from '@/ui/art'
import { Chip, T, Touch } from '@/ui/controls'
import { MainHeader } from '@/ui/main-header'
import { ListLoading, Reveal } from '@/ui/loading'
import { SearchBar } from '@/ui/search'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'
import { compactTime, threadLink, type Conversation } from './models'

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
  const confirmed = last?.mine && item.otherReadThrough!=null && last.position<=item.otherReadThrough
  return <Touch testID={'thread-'+item.id} style={s.row} quiet onPress={() => router.push(threadLink(item))}>
    {item.kind==='GROUP' ? <View style={s.group}><Art name="people" size={32}/></View> :
      <Portrait size={46} name={name} avatarId={item.partner?.avatarId ?? null} />}
    <View style={{flex:1,gap:4}}>
      <View style={s.line}>
        <T tone={unread?'card':'action'} style={{flex:1}} numberOfLines={1}>{name}</T>
        {last && <T tone="small" ink={unread?color.green:color.secondary}>{compactTime(last.at,language)}</T>}
      </View>
      {!context && <T tone="detail" numberOfLines={2}>{item.title}</T>}
      <View style={s.line}>
        {confirmed && <ChecksIcon size={17} color={color.green}/>}
        <T style={{flex:1}} tone={unread?'action':'detail'} muted={!unread} numberOfLines={2}>{preview(item,t)}</T>
        {unread && <View style={s.dot}><T tone="label" ink={color.paper}>{item.unread>99?'99+':item.unread}</T></View>}
      </View>
    </View>
  </Touch>
})

export function Inbox({ taskId, starter, search }: { taskId?:string; starter?:ReactNode; search?:{ open:boolean; value:string } }) {
  const t = useT()
  const [text,change] = useState('')
  const [unread,select] = useState(false)
  const { width,fontScale } = useWindowDimensions()
  const stack = width<365 || fontScale>1.2
  const term=search?.value ?? text
  const query = useTerm(term)
  const result = usePages<Conversation>('messages.list',{taskId,unread,query:query||undefined},
    last => ({beforeAt:last.last?.at,beforeId:last.id}),{staleTime:15_000})
  const data = result.items
  const filtered = !!query || unread
  const searching = query!==term.trim()
  const empty = filtered ? t('Nema razgovora za ovaj izbor') : t('Još nema poruka')
  const explanation = query ? t('Proverite ime ili naslov zadatka.') :
    unread ? t('Pročitali ste sve poruke.') : taskId ? t('Razgovor možete započeti uz prijavu ili dogovor.') :
    t('Ovde ćete pronaći razgovore uz prijave i dogovore.')
  return <View style={{ flex:1 }}>
    {starter}
    {(!search || search.open || unread || data.some(item => item.unread>0) || result.hasNextPage) &&
    <View style={[s.tools,(stack||!!search) && {flexDirection:'column',alignItems:'stretch'}]}>
      {!search && <View style={!stack && {flex:1}}><SearchBar text={text} change={change} limit={120}
        testID="messages-search" hint={taskId ? t('Ime osobe') : t('Ime ili zadatak')} /></View>}
      <Chip testID="unread-only" label={t('Nepročitane')} selected={unread}
        style={stack||search ? {alignSelf:'flex-start'} : undefined} onPress={() => select(value => !value)}/>
    </View>}
    {result.isPending || searching ? <ListLoading variant="messages" count={3} /> :
      result.isError && !result.isFetchNextPageError ? <Retry error={result.error} reload={() => void result.refetch()} /> :
      <Reveal style={{flex:1}}>
        <FlatList key={JSON.stringify([taskId,query,unread])} testID="inbox" data={data} keyExtractor={row => row.id}
          keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" initialNumToRender={10}
          contentContainerStyle={s.list} onRefresh={() => void result.refetch()} refreshing={result.isRefetching}
          onEndReached={result.more} onEndReachedThreshold={.45} ItemSeparatorComponent={Rule}
          ListEmptyComponent={<Empty title={empty} detail={explanation} art={filtered ? undefined : 'chat'}
            action={filtered && !search?.value ? t('Svi razgovori') : undefined} onPress={() => {change('');select(false)}} />}
          ListFooterComponent={result.isFetchingNextPage ? <Loading /> : result.isFetchNextPageError ?
            <Retry error={result.error} reload={() => void result.fetchNextPage()} /> : undefined}
          renderItem={({item}) => <ConversationLine item={item} context={!!taskId}/>} />
      </Reveal>}
  </View>
}

export function Messages() {
  const t = useT()
  const [open,toggle]=useState(false)
  const [value,onChange]=useState('')
  return <Screen testID="messages" tab scroll={false} header={<MainHeader title={t('Poruke')}
    search={{open,toggle,value,onChange,hint:t('Ime ili zadatak'),testID:'messages-search'}}/>}>
    <Inbox search={{open,value}} />
  </Screen>
}
const s = StyleSheet.create({
  tools:{ paddingHorizontal:19,paddingTop:7,paddingBottom:13,flexDirection:'row',alignItems:'center',
    gap:9,maxWidth:760,alignSelf:'center',width:'100%' },
  list:{ flexGrow:1,paddingHorizontal:19,paddingBottom:20,maxWidth:760,width:'100%',alignSelf:'center' },
  row:{ flexDirection:'row',gap:14,paddingVertical:17,alignItems:'flex-start' },
  line:{ flexDirection:'row',gap:6,alignItems:'center' },
  group:{ width:48,height:48,borderRadius:24,backgroundColor:color.tint,alignItems:'center',justifyContent:'center' },
  dot:{ alignItems:'center',justifyContent:'center',minWidth:23,minHeight:23,borderRadius:20,paddingHorizontal:6,backgroundColor:color.green },
})
