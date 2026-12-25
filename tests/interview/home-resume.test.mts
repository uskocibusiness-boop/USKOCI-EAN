import assert from 'node:assert/strict'
import { test, type TestContext } from 'node:test'
import { setImmediate as settle } from 'node:timers/promises'
import { InfiniteQueryObserver, QueryClient, QueryObserver } from '@tanstack/react-query'
import { invalidateInterview } from '../../src/interview/home-resume.ts'

const home=['home.feed',{}]
function setup(t:TestContext) {
  const cache=new QueryClient({defaultOptions:{queries:{retry:false,staleTime:45_000,gcTime:Infinity}}})
  t.after(()=>cache.clear())
  function observe(queryKey:unknown[]) {
    const reads:{signal:AbortSignal; finish:(n:number)=>void; fail:(error:Error)=>void}[]=[]
    const options={queryKey,queryFn:({signal}:{signal:AbortSignal})=>new Promise<number>((finish,fail)=>{
      reads.push({signal,finish,fail})
    })}
    const observer=new QueryObserver(cache,options)
    const stop=observer.subscribe(()=>{})
    t.after(stop)
    return {reads,focus:(enabled:boolean)=>observer.setOptions({...options,enabled})}
  }
  return {cache,observe}
}

for (const returnEarly of [true,false]) {
  test('a hidden first home read cannot restore the previous draft, return '+(returnEarly?'before':'after')+' reply', async t=>{
    const {cache,observe}=setup(t)
    const feed=observe(home)
    const unrelated=observe(['messages.list',{},'pages'])
    feed.focus(false)
    unrelated.focus(false)
    for(let i=0;i<5;i++) invalidateInterview(cache,'NEED')
    assert.equal(feed.reads[0].signal.aborted,true)
    assert.equal(unrelated.reads[0].signal.aborted,false)
    assert.equal(feed.reads.length,1)
    if(returnEarly) feed.focus(true)
    feed.reads[0].finish(1)
    await settle()
    assert.equal(cache.getQueryData(home),undefined)
    if(!returnEarly) feed.focus(true)
    assert.equal(feed.reads.length,2)
    feed.reads[1].finish(2)
    await settle()
    assert.equal(cache.getQueryData(home),2)
    assert.equal(cache.getQueryState(home)?.isInvalidated,false)
    assert.equal(unrelated.reads.length,1)
  })
}

test('hidden refresh retains the previous cache, returns once after deletion or publication',async t=>{
  const {cache,observe}=setup(t)
  const feed=observe(home)
  feed.reads[0].finish(1)
  await settle()
  void cache.refetchQueries({queryKey:home})
  feed.focus(false)
  invalidateInterview(cache,'WORKER')
  invalidateInterview(cache,'WORKER',true)
  assert.equal(feed.reads[1].signal.aborted,true)
  feed.reads[1].finish(2)
  await settle()
  assert.equal(cache.getQueryData(home),1)
  assert.equal(cache.getQueryState(home)?.isInvalidated,true)
  assert.equal(feed.reads.length,2)
  feed.focus(true)
  feed.reads[2].finish(3)
  await settle()
  assert.equal(feed.reads.length,3)
  assert.equal(cache.getQueryData(home),3)
})

test('return before receipt keeps the visible first request and follows once for five changes',async t=>{
  const {cache,observe}=setup(t)
  const feed=observe(home)
  for(let i=0;i<5;i++) invalidateInterview(cache,'WORKER')
  assert.equal(feed.reads[0].signal.aborted,false)
  assert.equal(feed.reads.length,1)
  feed.reads[0].finish(1)
  await settle()
  assert.equal(feed.reads.length,2)
  feed.reads[1].finish(2)
  await settle()
  assert.equal(cache.getQueryData(home),2)
  assert.equal(cache.getQueryState(home)?.isInvalidated,false)
})

test('no follow-up after error or lost focus, no duplicate when the read is replaced',async t=>{
  const {cache,observe}=setup(t)
  const feed=observe(home)
  invalidateInterview(cache,'NEED')
  feed.reads[0].fail(new Error('offline'))
  await settle()
  assert.equal(feed.reads.length,1)
  feed.focus(false)
  feed.focus(true)
  invalidateInterview(cache,'NEED')
  feed.focus(false)
  feed.reads[1].finish(2)
  await settle()
  assert.equal(feed.reads.length,2)
  assert.equal(cache.getQueryState(home)?.isInvalidated,true)
  feed.focus(true)
  invalidateInterview(cache,'NEED')
  void cache.refetchQueries({queryKey:home})
  feed.reads[2].finish(3)
  feed.reads[3].finish(4)
  await settle()
  assert.equal(feed.reads.length,4)
  assert.equal(cache.getQueryData(home),4)
})

test('a turn leaves unrelated data alone, publication keeps the role-specific refresh set',()=>{
  for (const role of ['NEED','WORKER'] as const) {
    const cache=new QueryClient({defaultOptions:{queries:{gcTime:Infinity}}})
    const keys=['drafts.list','tasks.get','work.profile','applications.get','messages.list','account.self']
    for(const key of keys) cache.setQueryData([key,{}],1)
    const stale=()=>keys.filter(key=>cache.getQueryState([key,{}])?.isInvalidated)
    invalidateInterview(cache,role)
    assert.deepEqual(stale(),['drafts.list'])
    invalidateInterview(cache,role,true)
    assert.deepEqual(stale(),keys.slice(0,role==='WORKER'?4:3))
    assert.equal(cache.getQueryState(home),undefined)
    cache.clear()
  }
})

test('a hidden work read cannot restore a superseded profile and draft after their invalidation',async t=>{
  const {cache,observe}=setup(t)
  const keys=['work.profile','work.person','drafts.list','messages.list']
  const pages=keys.map(k=>observe([k,{}]))
  for (const page of pages) page.focus(false)
  invalidateInterview(cache,'WORKER',true)
  for (const [i,page] of pages.entries()) {
    assert.equal(page.reads[0].signal.aborted,i<3)
    page.reads[0].finish(1)
  }
  await settle()
  for (const [i,page] of pages.entries()) {
    page.focus(true)
    assert.equal(page.reads.length,i<3 ? 2 : 1)
    page.reads[1]?.finish(2)
  }
  await settle()
  assert.deepEqual(keys.map(k=>cache.getQueryData([k,{}])),[2,2,2,1])
})

for (const visible of [false,true]) {
  test('the first For me page from before profile confirmation cannot replace its new results, visible '+visible,async t=>{
    const {cache}=setup(t)
    const key=['tasks.search','discovery',{mode:'ALL',forMe:true,limit:20}]
    const reads:{signal:AbortSignal;finish:(n:number)=>void}[]=[]
    const options={queryKey:key,initialPageParam:null,getNextPageParam:()=>undefined,
      staleTime:20_000,queryFn:({signal}:{signal:AbortSignal})=>new Promise<number>(finish=>{
        reads.push({signal,finish})
      })}
    const observer=new InfiniteQueryObserver(cache,options)
    t.after(observer.subscribe(()=>{}))
    if (!visible) observer.setOptions({...options,enabled:false})
    invalidateInterview(cache,'WORKER')
    assert.equal(reads[0].signal.aborted,false)
    invalidateInterview(cache,'WORKER',true)
    reads[0].finish(0)
    await settle()
    if (!visible) {
      assert.equal(reads.length,1)
      observer.setOptions({...options,enabled:true})
    }
    assert.equal(reads.length,2)
    reads[1].finish(2)
    await settle()
    assert.deepEqual(observer.getCurrentResult().data?.pages,[2])
    assert.equal(cache.getQueryState(key)?.isInvalidated,false)
  })
}

for(const visibleGrouped of [true,false]) {
  test('changing a draft protects grouped and legacy home reads independently, grouped visible '+visibleGrouped,async t=>{
    const {cache,observe}=setup(t)
    const grouped=['home.feed',{byTask:true}]
    const [visibleKey,hiddenKey]=visibleGrouped ? [grouped,home] : [home,grouped]
    const hidden=observe(hiddenKey)
    const visible=observe(visibleKey)
    hidden.focus(false)
    for(let i=0;i<3;i++) invalidateInterview(cache,'NEED')
    assert.equal(hidden.reads[0].signal.aborted,true)
    assert.equal(visible.reads[0].signal.aborted,false)
    hidden.reads[0].finish(1)
    visible.reads[0].finish(1)
    await settle()
    assert.equal(cache.getQueryData(hiddenKey),undefined)
    assert.equal(visible.reads.length,2)
    visible.reads[1].finish(2)
    hidden.focus(true)
    assert.equal(hidden.reads.length,2)
    hidden.reads[1].finish(3)
    await settle()
    assert.equal(cache.getQueryData(visibleKey),2)
    assert.equal(cache.getQueryData(hiddenKey),3)
  })
}
