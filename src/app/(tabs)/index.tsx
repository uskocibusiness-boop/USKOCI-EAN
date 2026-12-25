import { type ComponentRef,type ReactNode,useEffect,useLayoutEffect,useRef,useState } from 'react'
import { RefreshControl, ScrollView, StyleSheet, View, useWindowDimensions, type LayoutChangeEvent, type ScrollViewProps } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useQueryClient } from '@tanstack/react-query'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { ArrowRightIcon } from '@/ui/icons'
import { Screen } from '@/ui/page'
import { MainHeader } from '@/ui/main-header'
import { PlayNotice } from '@/updates/play-notice'
import { GuideInvitation } from '@/entry/guide'
import { T, Touch } from '@/ui/controls'
import { lift, color } from '@/ui/theme'
import { homeLayout, homePosition } from '@/ui/home-layout'
import { useRead } from '@/data/requests'
import { Retry } from '@/account/shared'
import { accountId } from '@/account/logic'
import { ListLoading, Reveal } from '@/ui/loading'
import type { AgreementListItem } from '@/agreements/groups'
import { AgreementCard, TaskAgreementsCard } from '@/agreements/card'
import { JobCard } from '@/jobs/card'
import { useOpenSuggestions } from '@/jobs/use-deadline'
import { ApplicationCard } from '@/jobs/application-card'
import type { JobCardData, Application } from '@/jobs/models'

type Resume={id:string;role:'NEED'|'WORKER';stage:'ASK'|'READY'}
type Feed={ agreements:AgreementListItem[]; suggestions:JobCardData[]; tasks:JobCardData[]; applications:Application[]; resume?:Resume }

function ResumeLine({draft,margin,width}:{draft:Resume;margin:number;width:number}) {
  const t=useT()
  const { fontScale }=useWindowDimensions()
  const id=accountId(draft.id)
  if (!id || (draft.role!=='NEED' && draft.role!=='WORKER') ||
      (draft.stage!=='ASK' && draft.stage!=='READY')) return null
  const work=draft.role==='WORKER'
  const kind=work?t('Radni profil'):t('Zadatak')
  const action=t('Nastavite razgovor')
  const large=fontScale>1.5 && width-2*margin-98 < 108*fontScale
  const label=<T tone="action" ink={color.green} style={{flexShrink:1}}>{action}</T>
  return <Touch quiet testID="home-resume" accessibilityLabel={kind+'. '+action}
    style={[s.resume,{marginHorizontal:margin},large && s.resumeWrap]}
    onPress={()=>router.push('/nova?role='+draft.role+'&draftId='+id)}>
    <Art name={work ? "workProfile" : "resume"} size={33} />
    <View style={s.resumeCopy}>
      <T tone="detail" style={{flexShrink:1}}>{kind}</T>
      {!large && label}
    </View>
    <ArrowRightIcon size={17} weight="bold" color={color.green} />
    {large && <View style={{width:'100%'}}>{label}</View>}
  </Touch>
}

// The scroll offset is in the feed's parent, while each rail is inside the feed.
// Only update React when this rail enters or leaves the viewport.
function useTaskViewport() {
  const bounds=useRef({scroll:0,height:0,feed:NaN,y:NaN,size:0,inside:false})
  const [visible,setVisible]=useState(false)
  function measure(change:Partial<typeof bounds.current>) {
    const b=Object.assign(bounds.current,change)
    const top=b.feed+b.y
    const next=b.height>0 && b.size>0 && top+b.size>b.scroll && top<b.scroll+b.height
    if (next!==b.inside) {
      b.inside=next
      setVisible(next)
    }
  }
  return {visible,measure}
}

function Rail<T extends {id:string}>({ heading,link,to,items,render,previews,onLayout,width }: {
  heading:string; link:string; to:string; items:T[]; previews?:boolean; width:number
  onLayout?:(event:LayoutChangeEvent)=>void
  render:(item:T,align:boolean,visible:boolean)=>ReactNode
}) {
  const { fontScale }=useWindowDimensions()
  const scroll=useRef<ComponentRef<typeof ScrollView>>(null)
  const layout=homeLayout(width,fontScale,items.length)
  const {size,gap,margin,interval,shown}=layout
  const [position,setPosition]=useState(()=>homePosition(items,layout,{index:0}))
  const {id,index,first,x}=homePosition(items,layout,position)
  // Compensate for reflow and list edits, never for a user's own swipe.
  useLayoutEffect(()=>{
    if (x!==position.x) scroll.current?.scrollTo({x,animated:false})
    if (position.id!==id || position.index!==index || position.x!==x || position.first!==first)
      setPosition({id,index,first,x})
  },[position,id,index,first,x])
  const [settled,allow]=useState<string[]>([])
  const left=previews ? items[first]?.id : undefined
  const right=previews && shown===2 ? items[first+1]?.id : undefined
  // Keep initials immediate. During a swipe retain only the still-visible
  // photos. Do not start new transfers for cards merely passing through.
  useEffect(()=>{
    allow(current=>current.every(id=>id===left || id===right) ? current :
      current.filter(id=>id===left || id===right))
    if (!left) return
    const timer=setTimeout(()=>allow(right ? [left,right] : [left]),150)
    return ()=>clearTimeout(timer)
  },[left,right])
  if (!items.length) return null
  const track:ScrollViewProps['onScroll']=items.length>shown ? ({nativeEvent:e})=>{
    // Ignore a delayed scroll event from the previous viewport or list.
    if (e.layoutMeasurement && Math.abs(e.layoutMeasurement.width-width)>1) return
    if (e.contentSize && Math.abs(e.contentSize.width-width-layout.maxOffset)>1) return
    const next=Math.max(0,Math.min(Math.round(e.contentOffset.x/interval),items.length-shown))
    if (next!==first) setPosition(homePosition(items,layout,{index:next}))
  } : undefined
  return <View onLayout={onLayout}>
    <View style={[s.line,{paddingHorizontal:margin}]}>
      <T tone="section" style={{flexShrink:1}} accessibilityRole="header">{heading}</T>
      <Touch quiet style={s.link} accessibilityLabel={link} onPress={() => router.push(to)}>
        <T tone="action" ink={color.green} style={{fontSize:fontScale>1.2?14:15}}>{link}</T>
      </Touch>
    </View>
    <ScrollView ref={scroll} horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={[s.rail,{paddingHorizontal:margin,gap}]} scrollEnabled={items.length>1}
      onScroll={track} onMomentumScrollEnd={track}
      scrollEventThrottle={100} snapToInterval={interval} decelerationRate="fast" disableIntervalMomentum directionalLockEnabled>
      {items.map(item => <View key={item.id} style={{width:size}}>
        {render(item,items.length>1,(item.id===left || item.id===right) && settled.includes(item.id))}
      </View>)}
    </ScrollView>
  </View>
}

function pairedLabel(label:string) {
  const words=label.split(' ')
  const cut=Math.floor(words.length/2)
  return cut ? words.slice(0,cut).join(' ')+'\n'+words.slice(cut).join(' ') : label
}

function LaunchActions({margin,gap,width}:{margin:number;gap:number;width:number}) {
  const t=useT()
  const {fontScale}=useWindowDimensions()
  const narrow = width < 355
  const stack = fontScale > 1.4 || (width < 360 && fontScale > 1.15)
  const tight = fontScale > 1.5 && width / fontScale < 175
  const [postHeight,measurePost]=useState(0)
  const [earnHeight,measureEarn]=useState(0)
  // Measure only the unconstrained text so the pair can shrink after a locale or size change.
  const minHeight=Math.max(postHeight,earnHeight)
  return <View style={[s.launch, {paddingHorizontal:margin,gap}, stack && { flexDirection: 'column' }]}>
    {(['publish', 'money'] as const).map(name => {
      const post = name === 'publish'
      const label = post ? t('Objavi zadatak') : t('Uskoči i zaradi')
      const text=<T tone="section"
        onLayout={stack ? e=>(post ? measurePost : measureEarn)(e.nativeEvent.layout.height) : undefined}
        style={[{ textAlign: 'center', flexShrink: 1 }, narrow && { fontSize: 18, lineHeight: 28 }]}>
        {tight ? pairedLabel(label) : stack ? label : label.replace(' ', '\n')}
      </T>
      return <Touch key={name} accessibilityLabel={label} testID={post ? 'home-post' : 'home-earn'}
        style={[s.door, stack ? { flexDirection: 'row' } : { flex: 1, paddingVertical: 9, minHeight: narrow ? 132 : 148 }]}
        onPress={() => router.push(post ? '/nova' : '/zadaci')}>
        <Art name={name} size={narrow || stack ? 48 : 55} />
        {stack ? <View style={{...(tight ? {minWidth:'50%',flexShrink:1} : {flex:1}),minHeight,justifyContent:'center'}}>{text}</View> : text}
      </Touch>
    })}
  </View>
}

export default function Home() {
  const t = useT()
  const { width:windowWidth, fontScale } = useWindowDimensions()
  const [measured,setMeasured]=useState<number>()
  const focused=useIsFocused()
  const cache = useQueryClient()
  const [manual,refresh] = useState(false)
  const result = useRead<Feed>('home.feed',{byTask:true},focused,45_000)
  function reload() {
    refresh(true)
    void Promise.allSettled([
      result.refetch(),
      cache.refetchQueries({queryKey:['alerts.unread',{navigation:true}],exact:true,type:'active'}, {cancelRefetch:false}),
    ]).finally(() => refresh(false))
  }
  const feed=result.data
  const tasks=useTaskViewport()
  const agreements=useTaskViewport()
  function measure(change:{height?:number;scroll?:number;feed?:number}) {
    tasks.measure(change)
    agreements.measure(change)
  }
  const suggestions=useOpenSuggestions(feed?.suggestions,focused)
  // Screen has already applied both side insets before this viewport.
  const { width,margin,gap } = homeLayout(measured ?? windowWidth,fontScale,2)
  return <Screen tab scroll={false} header={<MainHeader />}>
    <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={s.content}
      onLayout={({nativeEvent:{layout}})=>{
        if (layout.width>0) setMeasured(layout.width)
        measure({height:layout.height})
      }}
      onScroll={e=>measure({scroll:e.nativeEvent.contentOffset.y})} scrollEventThrottle={100}
      refreshControl={<RefreshControl refreshing={manual} colors={[color.green]} onRefresh={reload}/>}>
      <LaunchActions width={width} margin={margin} gap={gap} />
      {feed?.resume && !result.isError && (!result.isRefetching || manual) &&
        <ResumeLine width={width} draft={feed.resume} margin={margin} />}
      <PlayNotice margin={margin} quiet={!!feed && !manual && !result.isError && !result.isRefetching} />
      <GuideInvitation margin={margin} />
      {result.isPending ? <View style={{paddingHorizontal:18}}><ListLoading count={1}/></View> :
        !feed || result.isError ? <Retry error={result.error} reload={reload}/> :
        <Reveal style={{gap:16}} onLayout={e=>measure({feed:e.nativeEvent.layout.y})}>
          <Rail width={width} heading={t('Dogovoreno')} link={t('Svi dogovori')} to="/dogovori" items={feed.agreements}
            onLayout={({nativeEvent:{layout}})=>agreements.measure({y:layout.y,size:layout.height})}
            previews={focused && agreements.visible && feed.agreements.some(item=>'ownerSummary' in item)}
            render={(item,align,visible) => 'ownerSummary' in item ?
              <TaskAgreementsCard item={item} active compact align={align} photos={visible}/> :
              <AgreementCard item={item} compact align={align}/>}/>
          <Rail width={width} heading={t('Za mene')} link={t('Sve preporuke')} to="/zadaci?forMe=1" items={suggestions}
            render={(job,align) => <JobCard job={job} compact align={align}/>}/>
          <Rail width={width} heading={t('Moji zadaci')} link={t('Svi moji zadaci')} to="/moji-zadaci" items={feed.tasks}
            onLayout={({nativeEvent:{layout}})=>tasks.measure({y:layout.y,size:layout.height})} previews={focused && tasks.visible}
            render={(job,align,visible) => <JobCard job={job} own compact align={align} showApplicantPhotos={visible}/>}/>
          <Rail width={width} heading={t('Moje prijave')} link={t('Sve prijave')} to="/moje-prijave" items={feed.applications}
            render={(item,align) => <ApplicationCard item={item} compact align={align}/>}/>
        </Reveal>}
    </ScrollView>
  </Screen>
}
const s = StyleSheet.create({
  content:{paddingBottom:26,gap:18,alignSelf:'center',width:'100%',maxWidth:720},
  line:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:9,flexWrap:'wrap'},
  link:{minHeight:48,justifyContent:'center',alignItems:'flex-start',flexShrink:1},
  rail:{paddingTop:6,paddingBottom:8},
  launch: { flexDirection: 'row', paddingTop: 10, maxWidth: 720, alignSelf: 'center', width: '100%' },
  resume:{flexDirection:'row',alignItems:'center',gap:10,minHeight:50,borderRadius:17,
    backgroundColor:color.paper,borderWidth:1,borderColor:color.line,paddingHorizontal:13,paddingVertical:8},
  resumeWrap:{flexWrap:'wrap',rowGap:2},
  resumeCopy:{flex:1,flexDirection:'row',alignItems:'center',justifyContent:'space-between',flexWrap:'wrap',columnGap:10,rowGap:1},
  door: { ...lift, paddingVertical: 14, paddingHorizontal: 8, gap: 9, alignItems: 'center', justifyContent: 'center' },
})
