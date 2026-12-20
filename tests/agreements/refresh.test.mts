import assert from 'node:assert/strict'
import test from 'node:test'
import { QueryClient, QueryObserver } from '@tanstack/react-query'
import { applied, needsAgreementRead, refreshAgreement, type AgreementReceipt } from '../../src/agreements/refresh.ts'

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
