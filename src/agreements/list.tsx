import { useEffect, useState } from 'react'
import { FlatList, Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { router, useLocalSearchParams } from 'expo-router'
import { CalendarBlankIcon, SlidersHorizontalIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { usePages, useTerm } from '@/data/pages'
import { useResults } from '@/messages/use-results'
import { Retry } from '@/account/shared'
import { Button, Chip, IconButton, LinkButton, T } from '@/ui/controls'
import { Empty, Loading, Screen, Sheet } from '@/ui/page'
import { SwitchTabs } from '@/ui/switch-tabs'
import { MainHeader } from '@/ui/main-header'
import { SearchBar } from '@/ui/search'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { AgreementCard } from './card'
import type { AgreementState } from '@/jobs/models'
import type { Agreement } from './models'

type Role = 'OWNER' | 'WORKER'
type Filters = { role?: Role; state?: AgreementState }
type Selection = Filters & { text?: string }
const current: AgreementState[] = ['ACTIVE','AWAITING','PROBLEM','CANCEL_PENDING']
const previous: AgreementState[] = ['DONE','CANCELLED']

function AgreementFilters({ active, value, apply }: {
  active:boolean; value:Filters; apply:(filters:Filters)=>void
}) {
  const t = useT()
  const [draft, edit] = useState<Filters>()
  const close = () => edit(undefined)
  const roleName = (role?:Role) => role === 'OWNER' ? t('Vi ste objavili') :
    role === 'WORKER' ? t('Vi uskačete') : t('Sve uloge')
  const stateName = (state?:AgreementState) => {
    switch (state) {
      case 'ACTIVE': return t('U toku')
      case 'AWAITING': return t('Čeka se potvrda')
      case 'PROBLEM': return t('Prijavljen problem')
      case 'CANCEL_PENDING': return t('Predlog prekida')
      case 'DONE': return t('Završeno')
      case 'CANCELLED': return t('Prekinuto')
      default: return t('Sva stanja')
    }
  }
  const count = Number(!!value.role) + Number(!!value.state)
  const label = [t('Filteri dogovora'), value.role && roleName(value.role),
    value.state && stateName(value.state)].filter(Boolean).join(', ')
  return <>
    <IconButton plain testID="agreements-filters" label={label} icon={SlidersHorizontalIcon} badge={count}
      ink={color.green} style={s.filter} onPress={()=>{Keyboard.dismiss();edit({ role:value.role, state:value.state })}} />
    <Sheet title={t('Filteri dogovora')} visible={!!draft} onClose={close} testID="agreements-filter-sheet"
      scrollFooterOnShortScreen footer={<>
        <Button label={t('Prikažite dogovore')} testID="agreements-filter-apply"
          onPress={()=>{if (draft) apply(draft); close()}} />
        <LinkButton label={t('Obrišite izbor')} testID="agreements-filter-reset" style={{alignSelf:'center'}}
          disabled={!draft?.role && !draft?.state && !count} onPress={()=>{apply({});close()}} />
      </>}>
      <T tone="card" accessibilityRole="header">{t('Uloga u dogovoru')}</T>
      <View style={s.options}>
        {([undefined,'OWNER','WORKER'] as const).map(role=>
          <Chip key={role??'all'} testID={'agreements-filter-role-'+(role??'all')} label={roleName(role)}
            selected={draft?.role===role} onPress={()=>edit({...draft,role})} />)}
      </View>
      <T tone="card" accessibilityRole="header">{t('Stanje dogovora')}</T>
      <View style={s.options}>
        {[undefined,...(active ? current : previous)].map(state=>
          <Chip key={state??'all'} testID={'agreements-filter-state-'+(state??'all')} label={stateName(state)}
            selected={draft?.state===state} onPress={()=>edit({...draft,state})} />)}
      </View>
    </Sheet>
  </>
}

export function AgreementList({ taskId, active=true, selection, update }: {
  taskId?:string; active?:boolean; selection?:Selection; update?:(value:Selection)=>void
}) {
  const [local,change]=useState('')
  const [focused,focus]=useState(false)
  const { role,state,text=local }=selection??{}
  const term=text.slice(0,100)
  const query=useTerm(term)
  const searching=term.trim()!==query
  const {width,fontScale}=useWindowDimensions()
  const {left,right}=useSafeAreaInsets()
  const short=!!taskId || Math.min(760,width-2*Math.max(left,right))<145+155*fontScale
  const result=usePages<Agreement>('agreements.list',{ taskId,role,state,active,query:query||undefined },
    row=>({ before:row.updatedAt,beforeId:row.id }),{enabled:!searching})
  const filterKey=JSON.stringify([taskId,active,query,role,state])
  const list=useResults(result,filterKey,result.items.length,searching)
  const t=useT()
  const filtered=!!(role || state || query)
  // Leave a genuinely empty tab clear. Keep the editor on a miss, during a retry and while clearing.
  const showTools=!!(result.items.length || term || filtered || focused)
  const hint=t('Ime ili zadatak')
  return <>
    {showTools && <View style={s.tools} testID="agreements-tools">
      <View style={s.fill}>
        <SearchBar text={text} change={update ? next=>update({role,state,text:next}) : change} onFocusChange={focus}
          testID={taskId?'task-agreements-search':'agreements-search'}
          hint={short?t('Traži'):hint} accessibilityLabel={hint}/>
      </View>
      {update && <AgreementFilters key={String(active)} active={active} value={{role,state}}
        apply={filters=>update({...filters,text})}/>}
    </View>}
    {list.loading ? <ListLoading/> : list.failed ? <Retry reload={list.reload} error={result.error} /> :
      <Reveal style={s.fill}>
        <FlatList testID="agreements-list" keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
          key={filterKey}
          data={result.items} keyExtractor={row => row.id} contentContainerStyle={[s.list,width<360&&s.narrow]}
          onRefresh={list.refresh} refreshing={list.refreshing}
          onEndReached={list.more} onEndReachedThreshold={.4}
          ListFooterComponent={result.isFetchingNextPage ? <Loading /> : result.isFetchNextPageError ?
            <Retry error={result.error} reload={list.next} /> : undefined}
          ListEmptyComponent={<Empty art={filtered ? undefined : 'agreements'}
            title={query || state ? t('Nema dogovora za ovu pretragu.') : role ? t('Nema dogovora u ovoj ulozi.') :
              taskId ? t('Još nema dogovora za ovaj zadatak.') :
              active ? t('Nemate aktivnih dogovora.') : t('Još nema prethodnih dogovora')}
            action={filtered ? t('Obrišite izbor') : undefined}
            onPress={filtered ? ()=>{ Keyboard.dismiss(); update ? update({}) : change('') } : undefined} />}
          renderItem={({item}) => <AgreementCard item={item} sameJob={!!taskId}/>}/>
      </Reveal>}
  </>
}

export function Agreements() {
  const {view}=useLocalSearchParams<{view?:string}>()
  const [active,choose]=useState(view!=='previous')
  const [selection,update]=useState<Selection>({})
  const t=useT()
  const switchTab=(next:boolean)=>{
    if (next===active) return
    choose(next)
    // The role and search carry over, the two sets of states are disjoint.
    update(({text,role})=>({text,role}))
  }
  useEffect(()=>{switchTab(view!=='previous')},[view])
  return <Screen tab testID="agreements" scroll={false} header={<MainHeader title={t('Dogovori')}
    actions={<IconButton testID="agreements-schedule" plain style={s.action} icon={CalendarBlankIcon}
      label={t('Moj raspored')} onPress={() => router.push('/raspored')} />} />}>
    <View style={s.tabs}>
      <SwitchTabs first={t('Aktivni')} second={t('Prethodni')} active={active} change={switchTab} prefix="agreements"/>
    </View>
    <AgreementList active={active} selection={selection} update={update} />
  </Screen>
}
const s = StyleSheet.create({
  fill:{flex:1},
  tools:{paddingHorizontal:18,paddingTop:5,paddingBottom:7,flexDirection:'row',alignItems:'center',
    gap:8,maxWidth:760,alignSelf:'center',width:'100%'},
  action:{width:48,height:48,alignItems:'center',justifyContent:'center'},
  filter:{width:48,height:48,borderRadius:24,backgroundColor:color.tint},
  options:{flexDirection:'row',flexWrap:'wrap',gap:8},
  tabs:{paddingHorizontal:12,paddingBottom:1,alignSelf:'center',width:'100%',maxWidth:760},
  list:{ flexGrow:1,paddingHorizontal:16,paddingTop:13,paddingBottom:18,gap:12,maxWidth:760,width:'100%',alignSelf:'center' },
  narrow:{paddingHorizontal:12,gap:10,paddingTop:10},
})
