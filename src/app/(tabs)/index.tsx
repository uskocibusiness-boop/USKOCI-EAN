import { type ReactNode,useState } from 'react'
import { RefreshControl, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { ArrowRightIcon } from '@/ui/icons'
import { Screen } from '@/ui/page'
import { MainHeader } from '@/ui/main-header'
import { PlayNotice } from '@/updates/play-notice'
import { GuideInvitation } from '@/entry/guide'
import { T, Touch } from '@/ui/controls'
import { lift, color } from '@/ui/theme'
import { homeLayout } from '@/ui/home-layout'
import { useRead } from '@/data/requests'
import { Retry } from '@/account/shared'
import { accountId } from '@/account/logic'
import { ListLoading, Reveal } from '@/ui/loading'
import type { Agreement } from '@/agreements/models'
import { AgreementCard } from '@/agreements/card'
import { JobCard } from '@/jobs/card'
import { useOpenSuggestions } from '@/jobs/use-deadline'
import { ApplicationCard } from '@/jobs/application-card'
import type { JobCardData, Application } from '@/jobs/models'

type Resume={id:string;role:'NEED'|'WORKER';stage:'ASK'|'READY'}
type Feed={ agreements:Agreement[]; suggestions:JobCardData[]; tasks:JobCardData[]; applications:Application[]; resume?:Resume }

function ResumeLine({draft,margin}:{draft:Resume;margin:number}) {
  const t=useT()
  const { width,fontScale }=useWindowDimensions()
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

function Rail<T extends {id:string}>({ heading,link,to,items,render,previews }: {
  heading:string; link:string; to:string; items:T[]; previews?:boolean
  render:(item:T,align:boolean,visible:boolean)=>ReactNode
}) {
  const { width,fontScale }=useWindowDimensions()
  const [position,setPosition]=useState(0)
  if (!items.length) return null
  const {size,gap,margin,interval}=homeLayout(width,fontScale,items.length)
  const shown=width>=660 && fontScale<=1.25 ? 2 : 1
  const first=Math.max(0,Math.min(position,items.length-shown))
  return <View>
    <View style={[s.line,{paddingHorizontal:margin}]}>
      <T tone="section" style={{flexShrink:1}} accessibilityRole="header">{heading}</T>
      <Touch quiet style={s.link} accessibilityLabel={link} onPress={() => router.push(to)}>
        <T tone="action" ink={color.green} style={{fontSize:fontScale>1.2?14:15}}>{link}</T>
      </Touch>
    </View>
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={[s.rail,{paddingHorizontal:margin,gap}]} scrollEnabled={items.length>1}
      onScroll={previews && items.length>shown ? e=>setPosition(Math.round(e.nativeEvent.contentOffset.x/interval)) : undefined}
      scrollEventThrottle={100} snapToInterval={interval} decelerationRate="fast" disableIntervalMomentum directionalLockEnabled>
      {items.map((item,i) => <View key={item.id} style={{width:size}}>
        {render(item,items.length>1,i>=first && i<first+shown)}
      </View>)}
    </ScrollView>
  </View>
}

export default function Home() {
  const t = useT()
  const { width, fontScale } = useWindowDimensions()
  const focused=useIsFocused()
  const [manual,refresh] = useState(false)
  const result = useRead<Feed>('home.feed',{},focused,45_000)
  const feed=result.data
  const suggestions=useOpenSuggestions(feed?.suggestions,focused)
  const narrow = width < 355
  const stack = fontScale > 1.4 || (width < 360 && fontScale > 1.15)
  const { margin,gap } = homeLayout(width,fontScale,2)
  return <Screen tab scroll={false} header={<MainHeader />}>
    <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={s.content}
      refreshControl={<RefreshControl refreshing={manual} colors={[color.green]} onRefresh={() => {
        refresh(true)
        void result.refetch().finally(() => refresh(false))
      }}/>}>
      <View style={[s.launch, {paddingHorizontal:margin,gap}, stack && { flexDirection: 'column' }]}>
        {(['publish', 'money'] as const).map(name => {
          const post = name === 'publish'
          const label = post ? t('Objavi zadatak') : t('Uskoči i zaradi')
          return <Touch key={name} accessibilityLabel={label} testID={post ? 'home-post' : 'home-earn'}
            style={[s.door, stack ? { flexDirection: 'row' } : { flex: 1, paddingVertical: 9, minHeight: narrow ? 132 : 148 }]}
            onPress={() => router.push(post ? '/nova' : '/zadaci')}>
            <Art name={name} size={narrow || stack ? 48 : 55} />
            <T tone="section" style={[{ textAlign: 'center', flexShrink: 1 }, narrow && { fontSize: 18, lineHeight: 28 }]}>
              {stack ? label : label.replace(' ', '\n')}
            </T>
          </Touch>
        })}
      </View>
      {feed?.resume && !result.isError && (!result.isRefetching || manual) &&
        <ResumeLine draft={feed.resume} margin={margin} />}
      <PlayNotice margin={margin} />
      <GuideInvitation margin={margin} />
      {result.isPending ? <View style={{paddingHorizontal:18}}><ListLoading count={1}/></View> :
        !feed || result.isError ? <Retry error={result.error} reload={() => void result.refetch()}/> :
        <Reveal style={{gap:16}}>
          <Rail heading={t('Dogovoreno')} link={t('Svi dogovori')} to="/dogovori" items={feed.agreements}
            render={(item,align) => <AgreementCard item={item} compact align={align}/>}/>
          <Rail heading={t('Za mene')} link={t('Sve preporuke')} to="/zadaci?forMe=1" items={suggestions}
            render={(job,align) => <JobCard job={job} compact align={align}/>}/>
          <Rail heading={t('Moji zadaci')} link={t('Svi moji zadaci')} to="/moji-zadaci" items={feed.tasks} previews
            render={(job,align,visible) => <JobCard job={job} own compact align={align} showApplicantPhotos={visible}/>}/>
          <Rail heading={t('Moje prijave')} link={t('Sve prijave')} to="/moje-prijave" items={feed.applications}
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
