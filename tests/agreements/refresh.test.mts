import assert from 'node:assert/strict'
import test from 'node:test'
import { setImmediate as settle } from 'node:timers/promises'
import { Revisions } from '../../src/auth/revisions.ts'
import { watchRevisions } from '../../src/auth/revision-refresh.ts'
import { focusManager, onlineManager, QueryClient, QueryObserver } from '@tanstack/react-query'
import {
  agreementAccess, applied, detailFreshness, hideAgreement, needsAgreementRead, observeAccess,
  refreshAgreement, type AgreementReceipt,
} from '../../src/agreements/refresh.ts'

const old={id:'agreement',version:3}
const changed={id:'agreement',version:4}
const key=['agreements.get',{id:old.id}]
const other=['agreements.list',{active:true},'pages']
const reads=['agreements.get','agreements.list']
const now=async()=>{}

function setup(read:()=>Promise<AgreementReceipt>,initial:AgreementReceipt=old) {
  const cache=new QueryClient()
  cache.setQueryData(key,initial)
  cache.setQueryData(other,[old])
  let calls=0
  const observer=new QueryObserver(cache,{queryKey:key,staleTime:Infinity,retry:false,
    queryFn:()=>{calls++;return read()}})
  const unsubscribe=observer.subscribe(()=>{})
  return {cache,calls:()=>calls,stop:()=>{unsubscribe();cache.clear()}}
}

test('version suffices for an ordinary change, a submitted review requires its own flag',()=>{
  assert.equal(applied(old,changed),false)
  assert.equal(applied({...changed,id:'other'},changed),false)
  assert.equal(applied(changed,old),true)
  assert.equal(applied(undefined,old),false)
  assert.equal(applied(old,{...old,reviewed:true}),false)
  assert.equal(applied({...old,reviewed:true},{...old,reviewed:true}),true)
})

test('validation and moderation refusals need no extra agreement call, outages and expired rights do',()=>{
  for (const code of ['DETAIL_REQUIRED','INVALID_DETAIL','INVALID_REVIEW','PUBLIC_CONTACT']) {
    assert.equal(needsAgreementRead({code}),false)
  }
  for (const code of ['STALE','UNAVAILABLE','ALREADY_REVIEWED','REVIEW_CLOSED','NETWORK','ACCOUNT_CHANGED']) {
    assert.equal(needsAgreementRead({code}),true)
  }
})

test('a realtime update already applied before the receipt needs zero additional detail reads',async()=>{
  const {cache,calls,stop}=setup(async()=>changed,changed)
  try {
    await refreshAgreement(cache,changed,reads,now)
    assert.equal(calls(),0)
    assert.equal(cache.getQueryState(other)?.isInvalidated,true)
    assert.equal(cache.getQueryState(key)?.isInvalidated,false)
  } finally {stop()}
})

test('a realtime signal during a review joins the same read instead of restarting it',async()=>{
  const reviewed={...old,reviewed:true}
  const {cache,calls,stop}=setup(async()=>reviewed)
  try {
    await refreshAgreement(cache,reviewed,reads,async()=>{
      void cache.invalidateQueries({queryKey:key})
    })
    assert.equal(calls(),1)
    assert.deepEqual(cache.getQueryData(key),reviewed)
  } finally {stop()}
})

test('when realtime is lost, refresh the visible agreement once and leave inactive lists stale',async()=>{
  const {cache,calls,stop}=setup(async()=>changed)
  try {
    await refreshAgreement(cache,changed,reads,now)
    assert.equal(calls(),1)
    assert.equal(cache.getQueryState(other)?.isInvalidated,true)
  } finally {stop()}
})

test('an older in-flight response cannot satisfy the receipt for a newer agreement version',async()=>{
  let previous=true
  const {cache,calls,stop}=setup(async()=>{
    if (previous) {previous=false;return old}
    return changed
  })
  try {
    await refreshAgreement(cache,changed,reads,async()=>{void cache.invalidateQueries({queryKey:key})})
    assert.equal(calls(),2)
    assert.deepEqual(cache.getQueryData(key),changed)
  } finally {stop()}
})

test('a detail screen left before its receipt returns will refresh on the next visit',async()=>{
  const cache=new QueryClient()
  cache.setQueryData(key,old)
  await refreshAgreement(cache,changed,reads,now)
  assert.equal(cache.getQueryState(key)?.isInvalidated,true)
  assert.equal(cache.getQueryState(key)?.fetchStatus,'idle')
  cache.clear()
})

test('the cached exact pins disappear immediately on a terminal receipt, even offscreen',async()=>{
  const cache=new QueryClient()
  cache.setQueryData(key,{...old,exactPlaces:[{note:'private'}]})
  await refreshAgreement(cache,{...changed,state:'CANCELLED'},reads,now)
  assert.deepEqual(cache.getQueryData(key),{...old,exactPlaces:null})
  assert.equal(cache.getQueryState(key)?.isInvalidated,true)
  cache.clear()
})

test('ending work can remove access immediately and never waits for the realtime window',async()=>{
  for (const state of ['DONE','CANCELLED']) {
    const {cache,calls,stop}=setup(async()=>({...changed,state}))
    try {
      await refreshAgreement(cache,{...changed,state},reads,async()=>assert.fail('permission changes cannot wait'))
      assert.equal(calls(),1)
    } finally {stop()}
  }
})

test('a closed account cache cannot be recreated by delayed receipt handling',async()=>{
  const {cache,calls,stop}=setup(async()=>changed)
  try {
    await refreshAgreement(cache,changed,reads,async()=>{cache.clear()})
    assert.equal(calls(),0)
    assert.equal(cache.getQueryState(key),undefined)
  } finally {stop()}
})

const privateView={...old,owner:false,state:'ACTIVE',
  exactPlaces:[{latitude:44,longitude:20,privateLabel:'Ogledna ulica 1',note:'Bočni ulaz'}]}
const revoked={...changed,owner:false,state:'CANCELLED',exactPlaces:null}
type View = typeof privateView | typeof revoked

function watchDetail(cache:QueryClient,enabled=true) {
  const requests:{ signal:AbortSignal; finish:(view:View)=>void; reject:(error:Error)=>void }[]=[]
  const options=(active:boolean)=>({
    queryKey:key,enabled:active,retry:false,staleTime:detailFreshness(cache,old.id),
    _optimisticResults:'optimistic' as const,
    queryFn:({signal}:{signal:AbortSignal})=>new Promise<View>((finish,reject)=>requests.push({signal,finish,reject})),
  })
  const observer=new QueryObserver(cache,options(enabled))
  const initial=observer.getOptimisticResult(cache.defaultQueryOptions(options(enabled)))
  const stop=observer.subscribe(()=>{})
  const visible=(active:boolean)=>{
    observer.setOptions(options(active))
    if (!active) hideAgreement(cache,old.id)
  }
  return {requests,initial,observer,visible,stop}
}

test('a cached shared pin from a calendar lookup must reauthorize before the first visible frame',async()=>{
  const cache=new QueryClient()
  cache.setQueryData(key,privateView)
  const {requests,initial,observer,stop}=watchDetail(cache)
  try {
    assert.equal(initial.fetchStatus,'fetching')
    assert.equal(requests.length,1)
    // Joining an existing refresh is enough when the server withdrew access.
    const result=observer.refetch({cancelRefetch:false})
    requests[0].finish(revoked)
    assert.equal((await result).data?.exactPlaces,null)
    assert.equal(requests.length,1)
  } finally {stop();cache.clear()}
})

test('blur drops a shared street, coordinates and note and cannot restore them with an older response',async()=>{
  const cache=new QueryClient()
  cache.setQueryData(key,privateView)
  const {requests,observer,visible,stop}=watchDetail(cache)
  try {
    hideAgreement(cache,old.id)
    assert.deepEqual(cache.getQueryData(key),privateView,'an active viewer still owns this observation')
    const first=observer.refetch({cancelRefetch:false})
    visible(false)
    assert.ok(requests[0].signal.aborted)
    requests[0].finish(privateView)
    await first
    assert.deepEqual(cache.getQueryData(key),{...privateView,exactPlaces:null})
    assert.ok(cache.getQueryState(key)?.isInvalidated)
    visible(true)
    const refreshed=observer.refetch({cancelRefetch:false})
    assert.equal(requests.length,2)
    assert.equal(observer.getCurrentResult().data?.exactPlaces,null)
    requests[1].finish(privateView)
    assert.deepEqual((await refreshed).data?.exactPlaces,privateView.exactPlaces)
    assert.equal(requests.length,2)
  } finally {stop();cache.clear()}
})

test('network loss and background suppress exact access until both return, without polling',async()=>{
  const wasFocused=focusManager.isFocused()
  const wasOnline=onlineManager.isOnline()
  focusManager.setFocused(true)
  onlineManager.setOnline(true)
  const cache=new QueryClient()
  cache.mount()
  const {requests,observer,visible,stop}=watchDetail(cache)
  const release=observeAccess(()=>visible(agreementAccess()==='active'))
  try {
    const first=observer.refetch({cancelRefetch:false})
    requests[0].finish(privateView)
    await first
    onlineManager.setOnline(false)
    assert.equal(agreementAccess(),'offline')
    assert.equal(cache.getQueryData<View>(key)?.exactPlaces,null)
    focusManager.setFocused(false)
    onlineManager.setOnline(true)
    assert.equal(agreementAccess(),'hidden')
    assert.equal(requests.length,1)
    focusManager.setFocused(true)
    assert.equal(agreementAccess(),'active')
    assert.equal(observer.getCurrentResult().fetchStatus,'fetching')
    await settle()
    const second=observer.refetch({cancelRefetch:false})
    requests[1].finish(revoked)
    await second
    assert.equal(cache.getQueryData<View>(key)?.exactPlaces,null)
    assert.equal(requests.length,2)
  } finally {
    release();stop();cache.unmount();cache.clear()
    focusManager.setFocused(wasFocused)
    onlineManager.setOnline(wasOnline)
  }
})

test('returning to a recent own task, remote agreement or closed item needs no extra detail request',()=>{
  for (const item of [{...privateView,owner:true},{...privateView,exactPlaces:null},revoked]) {
    const cache=new QueryClient()
    cache.setQueryData(key,item)
    const {requests,visible,stop}=watchDetail(cache)
    try {
      visible(false)
      visible(true)
      assert.equal(detailFreshness(cache,old.id),15_000)
      assert.equal(requests.length,0)
    } finally {stop();cache.clear()}
  }
})

test('a terminal receipt cancels a hidden pre-transition read before it can repopulate exact places',async()=>{
  for (const state of ['DONE','CANCELLED']) {
    const cache=new QueryClient()
    cache.setQueryData(key,privateView)
    const {requests,observer,stop}=watchDetail(cache,false)
    try {
      const previous=observer.refetch({cancelRefetch:false})
      await refreshAgreement(cache,{...changed,state},reads,now)
      assert.ok(requests[0].signal.aborted)
      requests[0].finish(privateView)
      await previous
      assert.equal(cache.getQueryData<View>(key)?.exactPlaces,null)
      assert.equal(cache.getQueryState(key)?.isInvalidated,true)
      assert.equal(requests.length,1)
    } finally {stop();cache.clear()}
  }
})

test('redacting a failed detail does not turn denied access back into a successful read',async()=>{
  const cache=new QueryClient()
  cache.setQueryData(key,privateView)
  const {requests,observer,visible,stop}=watchDetail(cache)
  try {
    const denied=observer.refetch({cancelRefetch:false})
    requests[0].reject(new Error('UNAVAILABLE'))
    await denied
    visible(false)
    assert.equal(cache.getQueryState(key)?.status,'error')
    assert.equal(cache.getQueryData<View>(key)?.exactPlaces,null)
    assert.equal(requests.length,1)
  } finally {stop();cache.clear()}
})

test('an agreement revision replaces an older read, while another account or a replay cannot trigger it',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const cache=new QueryClient()
  cache.setQueryData(key,privateView)
  const {requests,observer,stop}=watchDetail(cache)
  const stream=watchRevisions(cache,new Revisions('reader',3))
  const signal={user_id:'reader',revision:4,topic:'agreements',ref:old.id}
  try {
    stream.accept({...signal,user_id:'other'})
    stream.accept({...signal,revision:3})
    t.mock.timers.tick(120)
    assert.equal(requests.length,1)
    stream.accept(signal)
    t.mock.timers.tick(120)
    assert.equal(observer.getCurrentResult().fetchStatus,'fetching')
    assert.ok(requests[0].signal.aborted)
    assert.equal(requests.length,2)
    requests[1].finish(revoked)
    requests[0].finish(privateView)
    await settle()
    assert.deepEqual(cache.getQueryData(key),revoked)
    assert.equal(requests.length,2)
  } finally {stream.close();stop();cache.clear()}
})
