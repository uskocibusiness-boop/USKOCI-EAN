import { focusManager, onlineManager, type QueryClient } from '@tanstack/react-query'
import type { AgreementDetail } from './models.ts'

const detailKey=(id:string)=>['agreements.get',{id}] as const

// Share the listeners fed by the app lifecycle and NetInfo in _layout.
// Route focus alone remains true while the app is in the background.
export function observeAccess(change:()=>void) {
  const focus=focusManager.subscribe(change)
  const network=onlineManager.subscribe(change)
  return ()=>{focus();network()}
}

export function agreementAccess() {
  if (!focusManager.isFocused()) return 'hidden'
  return onlineManager.isOnline() ? 'active' : 'offline'
}

function sharedPin(row?:AgreementDetail) {
  return !!row?.exactPlaces?.length && row.owner!==true
}

// A route opened from the calendar may already have data in this cache.
// Only the other participant’s exact address needs a fresh grant per visit.
export function detailFreshness(cache:QueryClient,id:string) {
  return sharedPin(cache.getQueryData<AgreementDetail>(detailKey(id))) ? 0 : 15_000
}

function revokePins(cache:QueryClient,id:string,reason:'hidden'|'ended') {
  const query=cache.getQueryCache().find<AgreementDetail>({queryKey:detailKey(id),exact:true})
  if (!query || (reason==='hidden' && query.isActive())) return
  // A disabled observer can still finish an old request. Cancel it first
  // or its response could restore the pin and mark the cache fresh.
  if (query.state.fetchStatus!=='idle') void query.cancel({revert:true})
  const row=query.state.data
  if (row?.exactPlaces && (reason==='ended' || sharedPin(row))) {
    // Preserve the error status and original age of the rest of the detail.
    query.setState({data:{...row,exactPlaces:null},isInvalidated:true})
  }
}

export function hideAgreement(cache:QueryClient,id:string) {
  revokePins(cache,id,'hidden')
}

export type AgreementReceipt={id:string;version:number;reviewed?:boolean;state?:string}

export function applied(row:AgreementReceipt|undefined,receipt:AgreementReceipt) {
  // Submitting a review does not bump the agreement's version.
  return !!row && row.id===receipt.id && row.version>=receipt.version && (!receipt.reviewed || !!row.reviewed)
}

export function needsAgreementRead(error:unknown) {
  if (!error) return false
  if (typeof error!=='object' || !('code' in error)) return true
  const code=String(error.code)
  return !(code.startsWith('PUBLIC_') || ['DETAIL_REQUIRED','INVALID_DETAIL','INVALID_REVIEW','INVALID_INPUT'].includes(code))
}

// Realtime and the write receipt can arrive in either order. Dirty the
// dependent lists immediately, even if the caller has already left the room.
export async function refreshAgreement(cache:QueryClient,receipt:AgreementReceipt,reads:readonly string[],
  settle=()=>new Promise<void>(resolve=>setTimeout(resolve,240))) {
  const key=detailKey(receipt.id)
  const current={queryKey:key,exact:true}
  const caughtUp=()=>applied(cache.getQueryData<AgreementReceipt>(key),receipt)
  void cache.invalidateQueries({predicate:q=>reads.includes(String(q.queryKey[0])) &&
    !(q.queryKey[0]==='agreements.get' && (q.queryKey[1] as {id?:string})?.id===receipt.id)})
  if (caughtUp() || !cache.getQueryState(key)) return
  // Never defer a change that can revoke location or conversation access.
  if (receipt.state==='DONE' || receipt.state==='CANCELLED') {
    revokePins(cache,receipt.id,'ended')
    await cache.invalidateQueries(current)
    return
  }
  void cache.invalidateQueries({...current,refetchType:'none'})
  await settle()
  if (caughtUp()) return
  // Join a read already started by the subscription. If it started before
  // this write and returned an older version, one catch-up is still needed.
  if (cache.isFetching(current)) {
    await cache.refetchQueries({...current,type:'active'},{cancelRefetch:false})
  }
  const state=cache.getQueryState(key)
  if (state && state.status!=='error' && !caughtUp()) await cache.invalidateQueries(current)
}
