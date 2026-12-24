import { useCallback, useState } from 'react'
import { FlatList, StyleSheet, type FlatListProps } from 'react-native'
import { router } from 'expo-router'
import { PlusIcon } from '@/ui/icons'
import { back, Retry } from '@/account/shared'
import { usePages } from '@/data/pages'
import { useLocale } from '@/i18n'
import { IconButton } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Empty, Loading, Screen } from '@/ui/page'
import { SwitchTabs } from '@/ui/switch-tabs'
import { ApplicationCard } from './application-card'
import { JobCard } from './card'
import type { Application, JobCardData } from './models'

const visibleCard = {itemVisiblePercentThreshold: 12, minimumViewTime: 120}

export function Archive({mine}: {mine:boolean}) {
  const {t,language}=useLocale()
  const [active,select]=useState(true)
  // A virtualized list can have many more mounted than visible cards.
  const [visible,setVisible]=useState<Set<string>>(()=>new Set())
  const trackCards=useCallback<NonNullable<FlatListProps<JobCardData|Application>['onViewableItemsChanged']>>(({viewableItems})=>{
    setVisible(new Set(viewableItems.map(row=>row.key)))
  },[])
  const result=usePages<JobCardData|Application>(mine?'tasks.mine':'applications.mine',{active},last=>({
    before:'appliedAt' in last?last.updatedAt:last.publishedAt,beforeId:last.id,
  }))
  const title=mine?t('Moji zadaci'):t('Moje prijave')
  // Slovenian “naloge” and “prijave” both take the feminine plural.
  const feminine=!mine || language==='sl'
  const empty=mine?(active?t('Nemate aktivnih zadataka.'):t('Nema prethodnih zadataka.')):
    (active?t('Nemate aktivnih prijava.'):t('Nema prethodnih prijava.'))
  const create=()=>router.push('/nova')
  return <Screen title={title} onBack={back} scroll={false} end={mine?
    <IconButton plain icon={PlusIcon} label={t('Objavi zadatak')} testID="archive-post" onPress={create}/>:undefined}>
    <SwitchTabs prefix={mine?'mine':'applications'} active={active} change={select}
      first={feminine?t('Aktivne'):t('Aktivni')} second={!mine?t('Istorija'):feminine?t('Prethodne'):t('Prethodni')}/>
    {result.isPending?<ListLoading/>:result.isError&&!result.isFetchNextPageError?
      <Retry error={result.error} reload={()=>void result.refetch()}/>:<Reveal key={String(active)} style={{flex:1}}>
        <FlatList data={result.items} testID="archive" keyExtractor={item=>item.id} contentContainerStyle={s.list}
          onRefresh={()=>void result.refetch()} refreshing={result.isRefetching} onEndReached={result.more}
          onEndReachedThreshold={.45} initialNumToRender={6} windowSize={7}
          ListEmptyComponent={<Empty title={empty} art={mine?'tasks':'applications'}
            action={active?(mine?t('Objavi zadatak'):t('Pronađite zadatak')):undefined}
            onPress={mine?create:()=>router.push('/zadaci')}/>}
          ListFooterComponent={result.isFetchingNextPage?<Loading/>:result.isFetchNextPageError?
            <Retry error={result.error} reload={()=>void result.fetchNextPage()}/>:undefined}
          viewabilityConfig={visibleCard} onViewableItemsChanged={mine?trackCards:undefined}
          extraData={visible}
          renderItem={({item})=>'appliedAt' in item?<ApplicationCard item={item}/>:<JobCard job={item} own showApplicantPhotos={visible.has(item.id)}/>}/>
      </Reveal>}
  </Screen>
}
const s=StyleSheet.create({
  list:{paddingHorizontal:19,paddingVertical:18,gap:14,maxWidth:760,width:'100%',alignSelf:'center',flexGrow:1},
})
