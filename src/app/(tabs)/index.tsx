import { type ReactNode,useState } from 'react'
import { RefreshControl, ScrollView, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useT } from '@/i18n'
import { Art } from '@/ui/art'
import { Screen } from '@/ui/page'
import { MainHeader } from '@/ui/main-header'
import { T, Touch } from '@/ui/controls'
import { lift, color } from '@/ui/theme'
import { useRead } from '@/data/requests'
import { Retry } from '@/account/shared'
import { ListLoading, Reveal } from '@/ui/loading'
import type { Agreement } from '@/agreements/models'
import { AgreementCard } from '@/agreements/card'
import { JobCard } from '@/jobs/card'
import { ApplicationCard } from '@/jobs/application-card'
import type { JobCardData, Application } from '@/jobs/models'

type Feed={ agreements:Agreement[]; suggestions:JobCardData[]; tasks:JobCardData[]; applications:Application[] }

function Rail<T extends {id:string}>({ heading,link,to,items,render }: {
  heading:string; link:string; to:string; items:T[]; render:(item:T,align:boolean)=>ReactNode
}) {
  const { width,fontScale }=useWindowDimensions()
  if (!items.length) return null
  const size = items.length===1 ? Math.min(520,width-38) : Math.min(348,width-(width<360?54:72))
  return <View>
    <View style={s.line}>
      <T tone="section" style={{flexShrink:1}} accessibilityRole="header">{heading}</T>
      <Touch quiet style={s.link} onPress={() => router.push(to)}>
        <T tone="action" ink={color.green} style={{fontSize:fontScale>1.2?14:15}}>{link}</T>
      </Touch>
    </View>
    <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={s.rail}
      snapToInterval={size+12} decelerationRate="fast" disableIntervalMomentum directionalLockEnabled>
      {items.map(item => <View key={item.id} style={{width:size}}>{render(item,items.length>1)}</View>)}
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
  const narrow = width < 355
  const stack = fontScale > 1.45
  return <Screen tab wash scroll={false} header={<MainHeader />}>
    <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{paddingBottom:22,gap:17}}
      refreshControl={<RefreshControl refreshing={manual} colors={[color.green]} onRefresh={() => {
        refresh(true)
        void result.refetch().finally(() => refresh(false))
      }}/>}>
      <View style={[s.launch, stack && { flexDirection: 'column' }]}>
        {(['publish', 'money'] as const).map(name => {
          const post = name === 'publish'
          const label = post ? t('Objavi zadatak') : t('Uskoči i zaradi')
          return <Touch key={name} accessibilityLabel={label} testID={post ? 'home-post' : 'home-earn'}
            style={[s.door, stack ? { flexDirection: 'row' } : { flex: 1, minHeight: narrow ? 137 : 154 }]}
            onPress={() => router.push(post ? '/nova' : '/zadaci')}>
            <Art name={name} size={narrow ? 47 : 53} />
            <T tone="section" style={{ textAlign: 'center', fontSize: narrow ? 18 : 21, lineHeight: narrow ? 23 : 27,
              flexShrink: 1 }}>{stack ? label : label.replace(' ', '\n')}</T>
          </Touch>
        })}
      </View>
      {result.isPending ? <View style={{paddingHorizontal:18}}><ListLoading count={1}/></View> :
        !feed || result.isError ? <Retry error={result.error} reload={() => void result.refetch()}/> :
        <Reveal style={{gap:12}}>
          <Rail heading={t('Dogovoreno')} link={t('Svi dogovori')} to="/dogovori" items={feed.agreements}
            render={(item,align) => <AgreementCard item={item} compact align={align}/>}/>
          <Rail heading={t('Za mene')} link={t('Svi zadaci')} to="/zadaci?forMe=1" items={feed.suggestions}
            render={(job,align) => <JobCard job={job} compact align={align}/>}/>
          <Rail heading={t('Moji zadaci')} link={t('Svi zadaci')} to="/moji-zadaci" items={feed.tasks}
            render={(job,align) => <JobCard job={job} own compact align={align}/>}/>
          <Rail heading={t('Moje prijave')} link={t('Sve prijave')} to="/moje-prijave" items={feed.applications}
            render={(item,align) => <ApplicationCard item={item} compact align={align}/>}/>
        </Reveal>}
    </ScrollView>
  </Screen>
}
const s = StyleSheet.create({
  line:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',paddingHorizontal:20,gap:9,flexWrap:'wrap'},
  link:{minHeight:46,justifyContent:'center',alignItems:'flex-start',flexShrink:1},
  rail:{paddingTop:6,paddingBottom:9,paddingHorizontal:19,gap:12},
  launch: { flexDirection: 'row', gap: 13, paddingHorizontal: 19, paddingTop: 11, maxWidth: 700, alignSelf: 'center', width: '100%' },
  door: { ...lift, paddingVertical: 15, paddingHorizontal: 9, borderColor: '#E1E6E3', gap: 8, alignItems: 'center', justifyContent: 'center' },
})
