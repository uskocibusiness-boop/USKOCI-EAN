import { useEffect, useState } from 'react'
import { FlatList, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useLocalSearchParams } from 'expo-router'
import { CalendarBlankIcon, CheckIcon, SlidersHorizontalIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { usePages, useTerm } from '@/data/pages'
import { useResults } from '@/messages/use-results'
import { Retry } from '@/account/shared'
import { IconButton, Row } from '@/ui/controls'
import { Empty, Loading, Screen, Sheet } from '@/ui/page'
import { SwitchTabs } from '@/ui/switch-tabs'
import { MainHeader } from '@/ui/main-header'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { AgreementCard } from './card'
import type { Agreement } from './models'

type Role = 'OWNER'|'WORKER'|undefined

export function AgreementList({ taskId, role, text='', active=true }: {
  taskId?:string; role?:Role; text?:string; active?:boolean
}) {
  const term=text.slice(0,100)
  const query = useTerm(term)
  const searching=term.trim()!==query
  const {width}=useWindowDimensions()
  const result = usePages<Agreement>('agreements.list',{ taskId,role,active,query:query||undefined },
    row => ({ before:row.updatedAt,beforeId:row.id }),{enabled:!searching})
  const filterKey=JSON.stringify([taskId,active,query,role])
  const list=useResults(result,filterKey,result.items.length,searching)
  const t = useT()
  if (list.loading) return <ListLoading/>
  if (list.failed) return <Retry reload={list.reload} error={result.error} />
  return <Reveal style={{flex:1}}>
    <FlatList testID="agreements-list" keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
      key={filterKey}
      data={result.items} keyExtractor={row => row.id} contentContainerStyle={[s.list,width<360&&s.narrow]}
      onRefresh={list.refresh} refreshing={list.refreshing}
      onEndReached={list.more} onEndReachedThreshold={.4}
      ListFooterComponent={result.isFetchingNextPage ? <Loading /> : result.isFetchNextPageError ?
        <Retry error={result.error} reload={list.next} /> : undefined}
      ListEmptyComponent={<Empty art="agreements"
        title={query ? t('Nema dogovora za ovu pretragu.') : role ? t('Nema dogovora u ovoj ulozi.') :
          taskId ? t('Još niste izabrali osobu za ovaj zadatak.') :
          active ? t('Nemate aktivnih dogovora.') : t('Još nema prethodnih dogovora')}
        detail={active && !taskId && !role && !query ?
          t('Kad odaberete osobu ili neko izabere vas, ovde ćete videti dogovor.') : undefined} />}
      renderItem={({item}) => <AgreementCard item={item} sameJob={!!taskId}/>}/>
  </Reveal>
}

export function Agreements() {
  const {view}=useLocalSearchParams<{view?:string}>()
  const {width,fontScale}=useWindowDimensions()
  const stack=width/fontScale<315
  const t = useT()
  const [active,choose] = useState(view!=='previous')
  const [text,type] = useState('')
  const [search,toggle] = useState(false)
  const [role,select] = useState<Role>()
  const [sheet,open] = useState(false)
  useEffect(() => choose(view!=='previous'),[view])
  return <Screen tab testID="agreements" scroll={false} header={<MainHeader title={t('Dogovori')}
    search={{ open:search,toggle,value:text,onChange:type,hint:t('Ime ili zadatak'),testID:'agreements-search' }} />}>
    <View style={[s.tools,stack&&s.wrap]}>
      <View style={stack?s.full:s.fill}><SwitchTabs first={t('Aktivni')} second={t('Prethodni')} active={active} change={choose}
        prefix="agreements"/></View>
      <IconButton testID="agreements-schedule" plain icon={CalendarBlankIcon} label={t('Moj raspored')} onPress={() => router.push('/raspored')} />
      <IconButton testID="agreements-role" plain icon={SlidersHorizontalIcon} label={t('Uloga u dogovoru')}
        badge={role?1:0} onPress={() => open(true)} />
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
  tools:{ flexDirection:'row',alignItems:'center',gap:2,paddingHorizontal:12,paddingBottom:1,
    alignSelf:'center',width:'100%',maxWidth:760 },
  fill:{flex:1},
  full:{width:'100%'},
  wrap:{flexWrap:'wrap',justifyContent:'flex-end'},
  list:{ flexGrow:1,paddingHorizontal:16,paddingTop:13,paddingBottom:18,gap:12,maxWidth:760,width:'100%',alignSelf:'center' },
  narrow:{paddingHorizontal:12,gap:10,paddingTop:10},
})
