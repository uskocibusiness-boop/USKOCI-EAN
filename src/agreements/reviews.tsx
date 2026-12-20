import { useMemo } from 'react'
import { FlatList, StyleSheet, View } from 'react-native'
import { router, useIsFocused } from 'expo-router'
import { useInfiniteQuery } from '@tanstack/react-query'
import { FlagIcon, StarIcon } from 'phosphor-react-native'
import { useAccount } from '@/auth/account'
import { back, Retry } from '@/account/shared'
import type { Person } from '@/account/models'
import { read, type Params } from '@/data/rpc'
import { useLocale } from '@/i18n'
import { formatDate, markets } from '@/region'
import { PersonName } from '@/jobs/card'
import { IconButton, T } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading, Rule, Screen } from '@/ui/page'
import { color } from '@/ui/theme'

type Rating={agreementId:string;author:Person;at:string;score:number;comment:string|null}
type Page={person:Person;items:Rating[]}

export function Reviews({id}:{id:string}) {
  const focused=useIsFocused()
  const {account}=useAccount()
  const {t,language}=useLocale()
  const result=useInfiniteQuery({
    queryKey:['agreements.reviews',{id}],
    enabled:focused,
    initialPageParam:{} as Params,
    queryFn:({pageParam,signal})=>read<Page>('agreements.reviews',{id,...pageParam},signal),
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
  return <Screen title={t('Ocene')} onBack={back} scroll={false}>
    {result.isPending ? <ListLoading count={4} variant="messages"/>:
      (!person || result.isError && !result.isFetchNextPageError) ? <Retry error={result.error} reload={retry}/>:
      <Reveal style={{flex:1}}>
        <FlatList data={items} keyExtractor={x=>x.agreementId} contentContainerStyle={s.list}
          onRefresh={retry} refreshing={result.isRefetching} onEndReachedThreshold={.5}
          onEndReached={()=>{if (focused && result.hasNextPage && !result.isFetching && !result.isError) void result.fetchNextPage()}}
          ListHeaderComponent={<View style={{gap:15,marginTop:8}}><PersonName person={person}/><Rule/></View>}
          ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
            <Retry error={result.error} reload={()=>void result.fetchNextPage()}/>:undefined}
          ListEmptyComponent={<Empty title={t('Još nema ocena')}/>} ItemSeparatorComponent={Rule}
          renderItem={({item})=><View style={{gap:10,paddingVertical:18}}>
            <View style={s.line}>
              <StarIcon color={color.orange} weight="fill" size={19}/>
              <T tone="action">{item.score} / 5</T>
              <T muted tone="small" style={{flex:1}}>{formatDate(item.at,markets[account.profile.market].timeZone,language)}</T>
              {!!item.author.id && item.author.id!==account.userId && <IconButton plain label={t('Prijavite ocenu')}
                icon={FlagIcon} size={19} onPress={()=>router.push('/podrska?reviewId='+item.agreementId+'&authorId='+item.author.id)}/>}
            </View>
            {!!item.comment && <T selectable>{item.comment}</T>}
            <PersonName person={item.author} link small/>
          </View>}/>
      </Reveal>}
  </Screen>
}
const s=StyleSheet.create({
  list:{paddingHorizontal:20,paddingBottom:22,maxWidth:740,alignSelf:'center',width:'100%'},
  line:{flexDirection:'row',alignItems:'center',gap:7,minHeight:33},
})
