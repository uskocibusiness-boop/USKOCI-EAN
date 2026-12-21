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

/** Dropping old pages must not turn a failed, revoked or invalidated read
 * back into a successful one. Check the live query again at timer delivery. */
export function releaseHistory(cache:QueryClient,id:string,snapshot:InfiniteData<{id:string}>) {
  if (snapshot.pages.length<2 || snapshot.pages[0]?.id!==id) return false
  const key=['messages.thread',{id}]
  const entry=cache.getQueryCache().find({queryKey:key,exact:true})
  if (!entry?.isActive()) return false
  const state=entry.state
  if (state.status!=='success' || state.fetchStatus!=='idle' || state.isInvalidated || state.data!==snapshot) return false
  cache.setQueryData(key,{pages:snapshot.pages.slice(0,1),pageParams:snapshot.pageParams.slice(0,1)},
    {updatedAt:state.dataUpdatedAt})
  return true
}
