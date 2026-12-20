import type { QueryClient } from '@tanstack/react-query'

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
  const key=['agreements.get',{id:receipt.id}] as const
  const current={queryKey:key,exact:true}
  const caughtUp=()=>applied(cache.getQueryData<AgreementReceipt>(key),receipt)
  void cache.invalidateQueries({predicate:q=>reads.includes(String(q.queryKey[0])) &&
    !(q.queryKey[0]==='agreements.get' && (q.queryKey[1] as {id?:string})?.id===receipt.id)})
  if (caughtUp() || !cache.getQueryState(key)) return
  // Never defer a change that can revoke location or conversation access.
  if (receipt.state==='DONE' || receipt.state==='CANCELLED') {
    // Even a slow or failed recheck must not leave exact pins on screen.
    cache.setQueryData<AgreementReceipt & {exactPlaces?:unknown}>(key,
      row=>row?.exactPlaces ? {...row,exactPlaces:null}:undefined)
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
