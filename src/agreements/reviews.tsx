import { useMemo, useState } from 'react'
import { FlatList, StyleSheet, View, useWindowDimensions } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useInfiniteQuery } from '@tanstack/react-query'
import { FlagIcon, StarIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { back, Portrait, Retry } from '@/account/shared'
import type { Person } from '@/account/models'
import { Failure, read, type Params } from '@/data/rpc'
import { useLocale } from '@/i18n'
import { countText } from '@/i18n/quantities'
import { formatDate, localeTags, markets } from '@/region'
import { PersonName } from '@/jobs/card'
import { IconButton, T, Touch } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { SwitchTabs } from '@/ui/switch-tabs'
import { color } from '@/ui/theme'

type Rating = {agreementId:string;at:string;score:number;comment:string|null} & (
  {author:Person} | {recipient:Pick<Person,'id'|'name'|'avatarId'>;published:boolean}
)
type Page = {person?:Person;direction?:'GIVEN';items:Rating[]}

function ReviewLine({item}:{item:Rating}) {
  const {account}=useAccount()
  const {t,language}=useLocale()
  const {width,fontScale}=useWindowDimensions()
  const peer='recipient' in item?item.recipient:item.author
  const name=peer.name || t('Bivši korisnik')
  const canReport='author' in item && !!peer.id && peer.id!==account.userId
  const narrow=width/fontScale<340
  const date=formatDate(item.at,markets[account.profile.market].timeZone,language)
  const identity=<>
    <Portrait flat name={name} avatarId={peer.avatarId} size={narrow?40:46}/>
    <View style={s.identity}>
      <T tone="action">{name}</T>
      <T muted tone="small">{date}</T>
    </View>
  </>
  return <View style={s.row} testID={'review-'+item.agreementId}>
    <View style={s.line}>
      {peer.name && peer.id ? <Touch quiet style={s.person} accessibilityRole="link"
        accessibilityLabel={name+', '+date} onPress={()=>router.push(peer.id===account.userId?'/profil':'/osoba/'+peer.id)}>
        {identity}
      </Touch>:<View style={s.person}>{identity}</View>}
      {canReport && <IconButton plain label={t('Prijavite ocenu')} icon={FlagIcon} size={20}
        onPress={()=>router.push('/podrska?reviewId='+item.agreementId+'&authorId='+peer.id)}/>}
    </View>
    <View style={s.meta}>
      <View accessible accessibilityLabel={item.score+' / 5'} style={s.stars}>
        {[1,2,3,4,5].map(n=><StarIcon key={n} size={18} weight={item.score>=n?'fill':'regular'}
          color={item.score>=n?color.orange:color.strongLine}/>)}
        <T tone="label" style={s.score}>{item.score} / 5</T>
      </View>
      {'published' in item && !item.published && <T muted tone="small">{t('Ocena još nije javna.')}</T>}
    </View>
    {!!item.comment && <T selectable>{item.comment}</T>}
  </View>
}

export function Reviews({id}:{id:string}) {
  const focused=useIsFocused()
  const {account}=useAccount()
  const {t,language}=useLocale()
  const own=id===account.userId
  const [received,select]=useState(true)
  const given=own && !received
  const direction=given?'GIVEN':'RECEIVED'
  const result=useInfiniteQuery({
    queryKey:['agreements.reviews',{id,direction},account.userId],
    enabled:focused,
    initialPageParam:{} as Params,
    queryFn:async({pageParam,signal})=>{
      const page=await read<Page>('agreements.reviews',{id,direction,...pageParam},signal)
      // A server that only understands the original received list cannot
      // identify a recipient. Never relabel an author as the recipient.
      if (given!==(page.direction==='GIVEN') || page.items.some(row=>given!==('recipient' in row))) {
        throw new Failure('UNAVAILABLE')
      }
      return page
    },
    getNextPageParam:last=>{
      const row=last.items.at(-1)
      if (row && last.items.length===25) return {before:row.at,beforeId:row.agreementId}
    },
  })
  const person=result.data?.pages[0]?.person
  const items=useMemo(()=>{
    const found=new Set<string>()
    return result.data?.pages.flatMap(page=>page.items.filter(row=>{
      if (found.has(row.agreementId)) return false
      found.add(row.agreementId)
      return true
    }))??[]
  },[result.data])
  const retry=()=>void result.refetch()
  const summary=!given && person && (!own ? <View style={s.summary}><PersonName person={person}/><Rule/></View> :
    person.rating!=null && items.length>0 ? <View style={s.summary}>
      <View style={s.meta}>
        <View style={s.line}>
          <StarIcon color={color.orange} weight="fill" size={23}/>
          <T tone="section">{person.rating.toLocaleString(localeTags[language],{maximumFractionDigits:2})}</T>
        </View>
        <T tone="detail" muted>{countText('review',person.reviews,language)}</T>
      </View><Rule/>
    </View>:null)
  return <Screen title={t('Ocene')} onBack={back} scroll={false}>
    {own && <View style={s.tabs}><SwitchTabs first={t('Primljene')} second={t('Date')} active={received}
      change={select} prefix="reviews"/></View>}
    {result.isPending ? <ListLoading count={4} variant="messages"/>:
      (!given && !person || result.isError && !result.isFetchNextPageError) ? <Retry error={result.error} reload={retry}/>:
      <Reveal style={{flex:1}}>
        <FlatList key={direction} testID={given?'given-reviews':'received-reviews'}
          data={items} keyExtractor={x=>x.agreementId} contentContainerStyle={s.list}
          onRefresh={retry} refreshing={result.isRefetching} onEndReachedThreshold={.5}
          onEndReached={()=>{if (focused && result.hasNextPage && !result.isFetching && !result.isError) void result.fetchNextPage()}}
          ListHeaderComponent={summary || undefined}
          ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
            <Retry error={result.error} reload={()=>void result.fetchNextPage()}/>:undefined}
          ListEmptyComponent={<Empty title={given?t('Još niste ocenili saradnju.'):t('Još nema ocena')}/>}
          ItemSeparatorComponent={Rule} renderItem={({item})=><ReviewLine item={item}/>}/>
      </Reveal>}
  </Screen>
}
const s=StyleSheet.create({
  list:{flexGrow:1,paddingHorizontal:18,paddingBottom:22,maxWidth:740,alignSelf:'center',width:'100%'},
  tabs:{paddingHorizontal:16,maxWidth:740,alignSelf:'center',width:'100%'},
  summary:{gap:12,marginTop:14},
  row:{gap:9,paddingVertical:15},
  line:{flexDirection:'row',alignItems:'center',gap:7},
  person:{flex:1,flexDirection:'row',gap:11,alignItems:'center',minHeight:48},
  identity:{gap:2,flex:1},
  meta:{flexDirection:'row',alignItems:'center',columnGap:12,rowGap:4,flexWrap:'wrap'},
  stars:{flexDirection:'row',alignItems:'center',gap:2},
  score:{marginLeft:5},
})
