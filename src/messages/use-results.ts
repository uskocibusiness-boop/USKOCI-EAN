import { useState } from 'react'
import { useIsFocused } from 'expo-router'
import { pageState, reuseFetch, type PageState } from './refresh'

type Query = PageState & {
  refetch:(options:typeof reuseFetch)=>Promise<unknown>
  fetchNextPage:(options:typeof reuseFetch)=>Promise<unknown>
}

// The inbox, agreement lists and reviews can all receive revisions while
// being read. Pull-to-refresh is a gesture, not every background refetch.
export function useResults(query:Query,key:string,count:number,settling=false) {
  const visible=useIsFocused()
  const [gesture,setGesture]=useState<{key:string}>()
  const {loading,failed,mayLoad}=pageState(query,count,settling)
  const next=()=>{
    if (visible && mayLoad && query.hasNextPage) void query.fetchNextPage(reuseFetch)
  }
  const reload=()=>{
    if (visible && mayLoad) void query.refetch(reuseFetch)
  }
  const refresh=async()=>{
    if (!visible || !mayLoad || gesture?.key===key) return
    const current={key}
    setGesture(current)
    try { await query.refetch(reuseFetch) }
    finally { setGesture(active=>active===current?undefined:active) }
  }
  return {loading,failed,next,reload,refresh,refreshing:gesture?.key===key,more:query.isError?undefined:next}
}
