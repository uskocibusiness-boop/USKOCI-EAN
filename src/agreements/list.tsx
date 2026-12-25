import { useCallback, useEffect, useMemo, useState } from 'react'
import { FlatList, type FlatListProps, Keyboard, StyleSheet, View, useWindowDimensions } from 'react-native'
import { useSafeAreaInsets } from 'react-native-safe-area-context'
import { router, useLocalSearchParams } from 'expo-router'
import { CalendarDotsIcon, CaretDownIcon, CaretUpIcon, SlidersHorizontalIcon } from '@/ui/icons'
import { useLocale, useT } from '@/i18n'
import { useAccount } from '@/auth/account'
import { localDateTime, markets } from '@/region'
import { DateRangePicker } from '@/discovery/calendar'
import { dateLabel, type DateSpan } from '@/discovery/dates'
import { usePages, useTerm } from '@/data/pages'
import { useResults } from '@/messages/use-results'
import { Retry } from '@/account/shared'
import { Button, Chip, IconButton, LinkButton, T, Touch } from '@/ui/controls'
import { Empty, Loading, Screen, Sheet } from '@/ui/page'
import { SwitchTabs } from '@/ui/switch-tabs'
import { SearchBar } from '@/ui/search'
import { ListLoading, Reveal } from '@/ui/loading'
import { color } from '@/ui/theme'
import { AgreementCard, TaskAgreementsCard } from './card'
import { agreementRows, type AgreementListItem } from './groups'
import type { AgreementState } from '@/jobs/models'

type AgreementRow = ReturnType<typeof agreementRows>[number]
const visibleCard = {itemVisiblePercentThreshold:12,minimumViewTime:120}

type Role = 'OWNER' | 'WORKER'
type Filters = { role?: Role; state?: AgreementState; dates?: DateSpan }
type Selection = Filters & { text?: string }
const current: AgreementState[] = ['ACTIVE','AWAITING','PROBLEM','CANCEL_PENDING']
const previous: AgreementState[] = ['DONE','CANCELLED']

function AgreementFilters({ active, value, apply }: {
  active:boolean; value:Filters; apply:(filters:Filters)=>void
}) {
  const { t, language } = useLocale()
  const { account } = useAccount()
  const today = localDateTime(Date.now(),markets[account.profile.market].timeZone).date
  const [expanded, expand] = useState(false)
  const Chevron = expanded ? CaretUpIcon : CaretDownIcon
  const dateTitle = active ? t('Datum sklapanja') : t('Datum završetka ili prekida')
  const [draft, edit] = useState<Filters>()
  const close = () => { edit(undefined); expand(false) }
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
  const count = Number(!!value.role) + Number(!!value.state) + Number(!!value.dates)
  const label = [t('Filteri dogovora'), value.role && roleName(value.role),
    value.state && stateName(value.state), value.dates && dateTitle + ', ' + dateLabel(value.dates,language)].filter(Boolean).join(', ')
  return <>
    <IconButton plain testID="agreements-filters" label={label} icon={SlidersHorizontalIcon} badge={count}
      ink={count?color.green:color.ink} size={24} style={count?s.applied:s.action}
      onPress={()=>{Keyboard.dismiss();edit(value)}} />
    <Sheet title={t('Filteri dogovora')} visible={!!draft} onClose={close} testID="agreements-filter-sheet"
      scrollFooterOnShortScreen footer={<>
        <Button label={t('Prikažite dogovore')} testID="agreements-filter-apply"
          onPress={()=>{if (draft) apply(draft); close()}} />
        <LinkButton label={t('Obrišite izbor')} testID="agreements-filter-reset" style={{alignSelf:'center'}}
          disabled={!draft?.role && !draft?.state && !draft?.dates && !count} onPress={()=>{apply({});close()}} />
      </>}>
      <Touch quiet testID="agreements-dates" style={s.dateRow} accessibilityState={{expanded}}
        onPress={()=>expand(!expanded)}>
        <View style={s.fill}>
          <T tone="card">{dateTitle}</T>
          {!expanded && <T tone="detail" ink={draft?.dates?color.green:color.secondary}>
            {draft?.dates ? dateLabel(draft.dates,language) : t('Bilo kada')}
          </T>}
        </View>
        <Chevron size={20} color={expanded?color.green:color.secondary}/>
      </Touch>
      {draft && expanded && <View>
        <DateRangePicker value={draft.dates} onChange={dates=>edit({...draft,dates})}
          today={today} maxDate={today}/>
        <LinkButton label={t('Obrišite datume')} testID="agreements-clear-dates" disabled={!draft.dates}
          onPress={()=>{edit({...draft,dates:undefined});expand(false)}}/>
      </View>}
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

export function AgreementList({ taskId, active=true, selection, update, switchTab }: {
  taskId?:string; active?:boolean; selection?:Selection; update?:(value:Selection)=>void; switchTab?:(active:boolean)=>void
}) {
  const [local,change]=useState('')
  const [focused,focus]=useState(false)
  const { role,state,dates,text=local }=selection??{}
  const term=text.slice(0,100)
  const query=useTerm(term)
  const searching=term.trim()!==query
  const {width,fontScale}=useWindowDimensions()
  const {left,right}=useSafeAreaInsets()
  const short=!!taskId || Math.min(760,width-2*Math.max(left,right))<190+165*fontScale
  const result=usePages<AgreementListItem>('agreements.list',{
    ...(taskId ? {taskId,withApplicationNote:true} : {byTask:true}),role,state,active,...dates,query:query||undefined,
  },
    row=>({ before:row.updatedAt,beforeId:row.id }),{enabled:!searching})
  const rows=useMemo(()=>agreementRows(result.items,taskId),[result.items,taskId])
  const filterKey=JSON.stringify([taskId,active,query,role,state,dates?.fromDate,dates?.toDate])
  // Mounted rows can extend well beyond the viewport. A prior filter may
  // show the same task with a different set of people.
  const [visible,setVisible]=useState<{key:string;ids:Set<string>}>()
  const track=useCallback<NonNullable<FlatListProps<AgreementRow>['onViewableItemsChanged']>>(({viewableItems})=>{
    const ids=new Set(viewableItems.filter(row=>'ownerSummary' in row.item.item).map(row=>row.key))
    setVisible(previous=>!ids.size && !previous?.ids.size ? previous : {key:filterKey,ids})
  },[filterKey])
  const list=useResults(result,filterKey,result.items.length,searching)
  const t=useT()
  const filtered=!!(role || state || dates || query)
  // Leave a genuinely empty tab clear. Keep the editor on a miss, during a retry and while clearing.
  const showTools=!!(result.items.length || term || filtered || focused)
  const hint=t('Ime ili zadatak')
  const calendar = switchTab && <IconButton testID="agreements-schedule" plain size={25}
    style={s.action} icon={CalendarDotsIcon} label={t('Moj raspored')}
    onPress={()=>{ Keyboard.dismiss(); router.push('/raspored') }}/>
  const tabs = switchTab && <SwitchTabs first={t('Aktivni')} second={t('Prethodni')}
    active={active} change={switchTab} prefix="agreements" compact={!showTools}/>
  return <>
    {showTools && <View style={s.tools} testID="agreements-tools">
      <View style={s.fill}>
        <SearchBar text={text} change={update ? next=>update({role,state,dates,text:next}) : change} onFocusChange={focus}
          testID={taskId?'task-agreements-search':'agreements-search'}
          hint={short?t('Traži'):hint} accessibilityLabel={hint}/>
      </View>
      {update && <AgreementFilters key={String(active)} active={active} value={{role,state,dates}}
        apply={filters=>update({...filters,text})}/>}
      {calendar}
    </View>}
    {tabs && (showTools ? <View style={s.tabs}>{tabs}</View> :
      <View style={s.tools} testID="section-header">
        <View style={s.fill}>{tabs}</View>{calendar}
      </View>)}
    {list.loading ? <ListLoading/> : list.failed ? <Retry reload={list.reload} error={result.error} /> :
      <Reveal style={s.fill}>
        <FlatList testID="agreements-list" keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag"
          key={filterKey} viewabilityConfig={visibleCard} onViewableItemsChanged={taskId?undefined:track}
          extraData={visible}
          data={rows} keyExtractor={row => row.item.id} contentContainerStyle={[s.list,width<360&&s.narrow]}
          onRefresh={list.refresh} refreshing={list.refreshing}
          onEndReached={list.more} onEndReachedThreshold={.4}
          ListFooterComponent={result.isFetchingNextPage ? <Loading /> : result.isFetchNextPageError ?
            <Retry error={result.error} reload={list.next} /> : undefined}
          ListEmptyComponent={<Empty art={filtered ? undefined : 'agreements'}
            title={query || state || dates ? t('Nema dogovora za ovu pretragu.') : role ? t('Nema dogovora u ovoj ulozi.') :
              taskId ? t('Još nema dogovora za ovaj zadatak.') :
              active ? t('Nemate aktivnih dogovora.') : t('Još nema prethodnih dogovora')}
            action={filtered ? t('Obrišite izbor') : undefined}
            onPress={filtered ? ()=>{ Keyboard.dismiss(); update ? update({}) : change('') } : undefined} />}
          renderItem={({item:{item,part},index}) => <View style={index>0 && (!part || part==='first') && {marginTop:width<360?10:12}}>
            {'ownerSummary' in item ? <TaskAgreementsCard item={item} active={active} period={dates}
              photos={visible?.key===filterKey && visible.ids.has(item.id)}/> :
              <AgreementCard item={item} sameJob={!!taskId} part={part} showDate={!!dates}/>}
          </View>}/>
      </Reveal>}
  </>
}

export function Agreements() {
  const {view}=useLocalSearchParams<{view?:string}>()
  const [active,choose]=useState(view!=='previous')
  const [selection,update]=useState<Selection>({})
  const switchTab=(next:boolean)=>{
    if (next===active) return
    choose(next)
    // Each tab has its own states and uses a different date. Keep only the role and text.
    update(({text,role})=>({text,role}))
  }
  useEffect(()=>{switchTab(view!=='previous')},[view])
  return <Screen tab testID="agreements" scroll={false}>
    <AgreementList active={active} selection={selection} update={update} switchTab={switchTab}/>
  </Screen>
}
const s = StyleSheet.create({
  fill:{flex:1},
  tools:{paddingHorizontal:14,paddingTop:10,paddingBottom:3,flexDirection:'row',alignItems:'center',
    gap:8,maxWidth:760,alignSelf:'center',width:'100%'},
  action:{width:48,height:48,borderRadius:24,borderWidth:1,borderColor:color.line,backgroundColor:color.paper},
  applied:{width:48,height:48,borderRadius:24,borderWidth:1,borderColor:color.green,backgroundColor:color.tint},
  dateRow:{flexDirection:'row',alignItems:'center',minHeight:48,gap:10},
  options:{flexDirection:'row',flexWrap:'wrap',gap:8},
  tabs:{paddingHorizontal:12,paddingBottom:1,alignSelf:'center',width:'100%',maxWidth:760},
  list:{ flexGrow:1,paddingHorizontal:16,paddingTop:13,paddingBottom:18,maxWidth:760,width:'100%',alignSelf:'center' },
  narrow:{paddingHorizontal:12,paddingTop:10},
})
