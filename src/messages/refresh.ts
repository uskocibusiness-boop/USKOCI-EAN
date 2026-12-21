import type { InfiniteData, QueryClient } from '@tanstack/react-query'

// The Android notification shade obscures the room but doesn't stop its
// subscription. Keep the query attached. Presence and receipts must stop.
export function roomActivity(id:string,focused:boolean,foreground:boolean,windowFocused:boolean) {
  const enabled=!!id && focused && foreground
  return {enabled,active:enabled && windowFocused}
}

// One journal per mounted account and thread. A refetch may restart the
// visibility effect while a write is still in flight. Reuse that write and
// advance only after the server has acknowledged the exact position.
export class ReadReceipts {
  confirmed=0
  private pending?:{position:number;result:Promise<boolean>}

  async write(position:number,send:()=>Promise<boolean>):Promise<boolean> {
    if (position<=this.confirmed) return true
    const active=this.pending
    if (active) {
      if (active.position>=position) return active.result
      await active.result
      return this.write(position,send)
    }
    const result=send().then(saved=>{
      if (saved) this.confirmed=Math.max(position,this.confirmed)
      return saved
    },()=>false)
    this.pending={position,result}
    try { return await result } finally { this.pending=undefined }
  }
}

type ReadState={isError:boolean;isFetchNextPageError:boolean;error:unknown}
function networkFailure(error:unknown) {
  return !!error && typeof error==='object' && 'code' in error && error.code==='NETWORK'
}

// Only connectivity failures on an older page can leave the current
// records visible. A revoked grant invalidates the whole presentation.
export function failedRead(query:ReadState) {
  return query.isError && !(query.isFetchNextPageError && networkFailure(query.error))
}

// A failed refresh may preserve an existing private draft, never permission
// to display it. The room itself is keyed by the active account and thread.
export function pauseComposer(id:string,query:ReadState,previous?:{
  id:string;kind:string;writable:boolean
}) {
  return query.isError && !query.isFetchNextPageError && networkFailure(query.error)
    && previous?.id===id && previous.writable
    && (previous.kind==='APPLICATION' || previous.kind==='AGREEMENT')
}

export type PageState={
  isError:boolean; isFetchNextPageError:boolean; error:unknown
  isPending:boolean; isFetching:boolean; hasNextPage:boolean
}

// Keep a populated list mounted while its search term settles. Never show
// an empty-state instruction before the first up-to-date response.
export function pageState(query:PageState,count:number,settling:boolean) {
  const failed=failedRead(query)
  const loading=query.isPending || ((!count || failed) && (settling || query.isFetching))
  return {
    loading,
    failed,
    mayLoad:!settling && !query.isPending && !query.isFetching,
  }
}

export const reuseFetch={cancelRefetch:false} as const

type WindowPage={
  id:string; posts:{position:number}[]; last:{position:number}|null; deferredLatest?:boolean
}

// A normal refetch starts at the newest post, displacing rows at the far
// end of the list. While reading history keep its upper bound.
// Every row is still authorized afresh. The server's last/unread fields are
// independent of "before", even after a long pause or a change in access.
export async function readHistoryPage<T extends WindowPage>(
  cache:QueryClient,id:string,page:number|undefined,latest:boolean,load:(before?:number)=>Promise<T>,
):Promise<T & {deferredLatest?:boolean}> {
  if (latest || page!==undefined) return load(page)
  const first=cache.getQueryData<InfiniteData<T>>(['messages.thread',{id}])?.pages[0]
  const head=first?.id===id && first.posts[0]?.position
  if (!head || head>=2_147_483_647) return load()
  const fresh=await load(head+1)
  return fresh.last && fresh.last.position>head ? {...fresh,deferredLatest:true} : fresh
}

/** A failed, revoked or invalidated read must not become a successful one
 * through a delayed cleanup or scroll event. Check the live query again. */
function currentHistory(cache:QueryClient,id:string,snapshot:InfiniteData<{id:string}>,recoverOlder=false) {
  if (snapshot.pages[0]?.id!==id) return
  const key=['messages.thread',{id}]
  const entry=cache.getQueryCache().find({queryKey:key,exact:true})
  if (!entry?.isActive()) return
  const state=entry.state
  if (state.fetchStatus!=='idle' || state.data!==snapshot) return
  const retry=recoverOlder && state.status==='error' && state.fetchMeta?.fetchMore?.direction==='forward'
    && networkFailure(state.error)
  if (!retry && (state.status!=='success' || state.isInvalidated)) return
  return {key,updatedAt:state.dataUpdatedAt}
}

export function releaseHistory(cache:QueryClient,id:string,snapshot:InfiniteData<{id:string}>) {
  if (snapshot.pages.length<2) return false
  const live=currentHistory(cache,id,snapshot)
  if (!live) return false
  cache.setQueryData(live.key,{pages:snapshot.pages.slice(0,1),pageParams:snapshot.pageParams.slice(0,1)},
    {updatedAt:live.updatedAt})
  return true
}

// At the newest edge only fetch the missing head. An interrupted attempt
// to load older rows can also retry, without promoting a failed snapshot.
export function followLatest(cache:QueryClient,id:string,snapshot:InfiniteData<WindowPage>) {
  if (!snapshot.pages[0]?.deferredLatest) return false
  const live=currentHistory(cache,id,snapshot,true)
  if (!live) return false
  if (snapshot.pages.length>1) releaseHistory(cache,id,snapshot)
  void cache.invalidateQueries({queryKey:live.key,exact:true},reuseFetch)
  return true
}
