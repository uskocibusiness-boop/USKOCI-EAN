import assert from 'node:assert/strict'
import { test, type TestContext } from 'node:test'
import { setImmediate as settled } from 'node:timers/promises'
import { InfiniteQueryObserver, QueryClient } from '@tanstack/react-query'
import { Revisions } from '../../src/auth/revisions.ts'
import { watchRevisions } from '../../src/auth/revision-refresh.ts'
import { failedRead, releaseHistory, reuseFetch } from '../../src/messages/refresh.ts'

const id='synthetic'
const key=['messages.thread',{id}]

async function room(t:TestContext) {
  t.mock.timers.enable({apis:['setTimeout']})
  const cache=new QueryClient()
  const stream=watchRevisions(cache,new Revisions('reader',0))
  const state={head:240,deny:'',wait:undefined as Promise<void>|undefined,hidden:new Set<number>()}
  const calls:number[]=[]
  const observer=new InfiniteQueryObserver(cache,{
    queryKey:key,initialPageParam:0,retry:false,staleTime:0,gcTime:Infinity,
    queryFn:async({pageParam})=>{
      calls.push(pageParam)
      if (state.deny) throw Object.assign(Error(),{code:state.deny})
      const posts:number[]=[]
      for (let n=pageParam ? pageParam-1 : state.head;n>0 && posts.length<40;n--)
        if (!state.hidden.has(n)) posts.push(n)
      if (state.wait) await state.wait
      return {id,posts}
    },
    getNextPageParam:last=>last.posts.length===40 ? last.posts.at(-1) : undefined,
  })
  const stop=observer.subscribe(()=>{})
  t.after(()=>{stop();stream.close();cache.clear()})
  await observer.refetch(reuseFetch)
  for (let page=1;page<5;page++) await observer.fetchNextPage(reuseFetch)
  const snapshot=()=>observer.getCurrentResult().data!
  const visible=()=>failedRead(observer.getCurrentResult())?[]:snapshot().pages.flatMap(page=>page.posts)
  assert.equal(visible().length,200)
  calls.length=0
  const signal=(revision:number)=>{
    stream.accept({user_id:'reader',revision,topic:'messages',ref:id})
    t.mock.timers.tick(120)
  }
  return {cache,observer,stop,state,calls,snapshot,visible,signal}
}

test('a send at the newest page reads one page instead of five and restores older rows using fresh cursors',async t=>{
  for (const compact of [false,true]) await t.test(String(compact),async u=>{
    const {cache,observer,state,calls,snapshot,visible,signal}=await room(u)
    if (compact) assert.equal(releaseHistory(cache,id,snapshot()),true)
    state.head++
    state.hidden.add(237)
    state.hidden.add(162)
    signal(1)
    await settled()
    assert.equal(calls.length,compact?1:5)
    assert.equal(visible()[0],241)
    assert.ok(!visible().includes(237))
    if (compact) for(let i=0;i<4;i++) await observer.fetchNextPage(reuseFetch)
    assert.equal(visible().length,200)
    assert.deepEqual(visible(),Array.from({length:202},(_,i)=>241-i).filter(n=>!state.hidden.has(n)))
  })
})

test('a stale timer cannot restore a rejected page, change its error or initiate another request',async t=>{
  const {cache,observer,state,calls,snapshot,visible}=await room(t)
  const old=snapshot()
  for(const code of ['NETWORK','UNAVAILABLE','SESSION_EXPIRED']) {
    state.deny=code
    await observer.refetch(reuseFetch)
    assert.equal(releaseHistory(cache,id,old),false)
    assert.equal(observer.getCurrentResult().isError,true)
    assert.deepEqual(visible(),[])
  }
  assert.equal(calls.length,3)
})

test('stale cleanup leaves active refreshes, invalidated snapshots and hidden rooms untouched',async t=>{
  const {cache,observer,state,snapshot,stop}=await room(t)
  const old=snapshot()
  state.head++
  const refresh=observer.refetch(reuseFetch)
  assert.equal(releaseHistory(cache,id,old),false)
  await refresh
  assert.equal(releaseHistory(cache,id,old),false)
  await cache.invalidateQueries({queryKey:key,refetchType:'none'})
  assert.equal(releaseHistory(cache,id,snapshot()),false)
  assert.equal(cache.getQueryState(key)?.isInvalidated,true)
  await observer.refetch(reuseFetch)
  const latest=snapshot()
  stop()
  assert.equal(releaseHistory(cache,id,latest),false)
  assert.equal(latest.pages.length,5)
})

test('a late message or withdrawal during a read still gets one follow-up and discarded pages cannot return',async t=>{
  const {cache,state,calls,snapshot,visible,signal,stop}=await room(t)
  const old=snapshot()
  assert.equal(releaseHistory(cache,'other',old),false)
  assert.equal(releaseHistory(cache,id,old),true)
  const current=snapshot()
  let finish!:()=>void
  state.wait=new Promise(r=>{finish=r})
  state.head=241
  signal(1)
  assert.equal(releaseHistory(cache,id,old),false)
  state.head=243
  state.hidden.add(240)
  signal(2)
  signal(3)
  finish()
  await settled()
  assert.deepEqual(calls,[0,0])
  assert.deepEqual(visible().slice(0,5),[243,242,241,239,238])
  assert.equal(releaseHistory(cache,id,current),false)
  stop()
  assert.equal(releaseHistory(cache,id,snapshot()),false)
})
