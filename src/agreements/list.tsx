import { useEffect, useState } from 'react'
import { FlatList, Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { router, useLocalSearchParams } from 'expo-router'
import { CalendarBlankIcon, CheckIcon, SlidersHorizontalIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { usePages, useTerm } from '@/data/pages'
import { useResults } from '@/messages/use-results'
import { Retry } from '@/account/shared'
import { IconButton, Row, Touch } from '@/ui/controls'
import { Empty, Loading, Screen, Sheet } from '@/ui/page'
import { SwitchTabs } from '@/ui/switch-tabs'
import { MainHeader } from '@/ui/main-header'
import { SearchBar } from '@/ui/search'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { AgreementCard } from './card'
import type { Agreement } from './models'

type Role = 'OWNER'|'WORKER'|undefined

export function AgreementList({ taskId, role, text='', active=true }: {
  taskId?:string; role?:Role; text?:string; active?:boolean
}) {
  const [local,change]=useState('')
  const [focused,focus]=useState(false)
  const term=(taskId ? local : text).slice(0,100)
  const query = useTerm(term)
  const searching=term.trim()!==query
  const {width}=useWindowDimensions()
  const result = usePages<Agreement>('agreements.list',{ taskId,role,active,query:query||undefined },
    row => ({ before:row.updatedAt,beforeId:row.id }),{enabled:!searching})
  const filterKey=JSON.stringify([taskId,active,query,role])
  const list=useResults(result,filterKey,result.items.length,searching)
  const t = useT()
  // The owner has nothing to search until the first agreement exists.
  // Keep the input mounted while typing, including an empty result or retry.
  const taskSearch=!!taskId && !!(result.items.length || term || query || focused)
  return <>
    {taskSearch && <View style={s.tools}><View style={s.fill}>
      <SearchBar text={local} change={change} onFocusChange={focus} testID="task-agreements-search"
        hint={t('Traži')} accessibilityLabel={t('Ime ili zadatak')}/>
    </View></View>}
    {list.loading ? <ListLoading/> : list.failed ? <Retry reload={list.reload} error={result.error} /> :
      <Reveal style={s.fill}>
        <FlatList testID="agreements-list" keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
          key={filterKey}
          data={result.items} keyExtractor={row => row.id} contentContainerStyle={[s.list,width<360&&s.narrow]}
          onRefresh={list.refresh} refreshing={list.refreshing}
          onEndReached={list.more} onEndReachedThreshold={.4}
          ListFooterComponent={result.isFetchingNextPage ? <Loading /> : result.isFetchNextPageError ?
            <Retry error={result.error} reload={list.next} /> : undefined}
          ListEmptyComponent={<Empty art={query || role ? undefined : 'agreements'}
            title={query ? t('Nema dogovora za ovu pretragu.') : role ? t('Nema dogovora u ovoj ulozi.') :
              taskId ? t('Još nema dogovora za ovaj zadatak.') :
              active ? t('Nemate aktivnih dogovora.') : t('Još nema prethodnih dogovora')}
            detail={query || !active ? undefined : taskId || role==='OWNER' ?
              t('Dogovor nastaje kad u prijavi potvrdite izbor osobe.') : role==='WORKER' ?
              t('Dogovor nastaje kad autor zadatka prihvati vašu prijavu.') :
              t('Dogovor nastaje kad autor zadatka potvrdi izbor osobe koja se prijavila.')} />}
          renderItem={({item}) => <AgreementCard item={item} sameJob={!!taskId}/>}/>
      </Reveal>}
  </>
}

export function Agreements() {
  const {view}=useLocalSearchParams<{view?:string}>()
  const {width,fontScale}=useWindowDimensions()
  const {left,right}=useSafeAreaInsets()
  const short=Math.min(760,width-2*Math.max(left,right))<145+155*fontScale
  const t = useT()
  const [active,choose] = useState(view!=='previous')
  const [text,type] = useState('')
  const [role,select] = useState<Role>()
  const [sheet,open] = useState(false)
  useEffect(() => choose(view!=='previous'),[view])
  const hint=t('Ime ili zadatak')
  const roleName=role==='OWNER'?t('Vi ste objavili'):role==='WORKER'?t('Vi uskačete'):undefined
  return <Screen tab testID="agreements" scroll={false} header={<MainHeader title={t('Dogovori')}
    actions={<IconButton testID="agreements-schedule" plain style={s.action} icon={CalendarBlankIcon}
      label={t('Moj raspored')} onPress={() => router.push('/raspored')} />} />}>
    <View style={s.tools} testID="agreements-tools">
      <View style={s.fill}><SearchBar text={text} change={type} testID="agreements-search"
        hint={short?t('Traži'):hint} accessibilityLabel={hint}/></View>
      <Touch testID="agreements-role" style={s.action} accessibilityState={{selected:!!role}}
        accessibilityLabel={[t('Uloga u dogovoru'),roleName].filter(Boolean).join(', ')}
        onPress={()=>{Keyboard.dismiss();open(true)}}>
        <View style={[s.filter,!!role && s.selected]}>
          <SlidersHorizontalIcon size={23} color={role?color.paper:color.green}/>
          {role && <View style={s.mark}><CheckIcon size={11} weight="bold" color={color.green}/></View>}
        </View>
      </Touch>
    </View>
    <View style={s.tabs}>
      <SwitchTabs first={t('Aktivni')} second={t('Prethodni')} active={active} change={choose} prefix="agreements"/>
    </View>
    <AgreementList active={active} text={text} role={role} />
    <Sheet title={t('Uloga u dogovoru')} visible={sheet} onClose={() => open(false)}>
      {([undefined,'OWNER','WORKER'] as const).map(key => <Row key={key??'both'}
        label={key==='OWNER'?t('Vi ste objavili'):key==='WORKER'?t('Vi uskačete'):t('Svi dogovori')}
        trailing={role===key?<CheckIcon color={color.green} size={23}/>:<View/>}
        onPress={() => {select(key);open(false)}} />)}
    </Sheet>
  </Screen>
}
const s = StyleSheet.create({
  fill:{flex:1},
  tools:{paddingHorizontal:18,paddingTop:5,paddingBottom:7,flexDirection:'row',alignItems:'center',
    gap:8,maxWidth:760,alignSelf:'center',width:'100%'},
  action:{width:48,height:48,alignItems:'center',justifyContent:'center'},
  filter:{width:44,height:44,borderRadius:22,alignItems:'center',justifyContent:'center',backgroundColor:color.tint},
  selected:{backgroundColor:color.green},
  mark:{position:'absolute',right:2,bottom:2,width:16,height:16,alignItems:'center',justifyContent:'center',
    borderRadius:8,backgroundColor:color.paper,borderWidth:1.5,borderColor:color.green},
  tabs:{paddingHorizontal:12,paddingBottom:1,alignSelf:'center',width:'100%',maxWidth:760},
  list:{ flexGrow:1,paddingHorizontal:16,paddingTop:13,paddingBottom:18,gap:12,maxWidth:760,width:'100%',alignSelf:'center' },
  narrow:{paddingHorizontal:12,gap:10,paddingTop:10},
})
