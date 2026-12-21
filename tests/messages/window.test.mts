import assert from 'node:assert/strict'
import { test, type TestContext } from 'node:test'
import { setImmediate as settled } from 'node:timers/promises'
import { InfiniteQueryObserver, QueryClient } from '@tanstack/react-query'
import { canMarkRead } from '../../src/alerts/presence.ts'
import { watchRevisions } from '../../src/auth/revision-refresh.ts'
import { Revisions } from '../../src/auth/revisions.ts'
import { failedRead, followLatest, readHistoryPage, reuseFetch } from '../../src/messages/refresh.ts'

const id='synthetic'
const key=['messages.thread',{id}]
const post=(position:number)=>({position,id:String(position)})

async function setup(t:TestContext) {
  t.mock.timers.enable({apis:['setTimeout']})
  const cache=new QueryClient()
  const stream=watchRevisions(cache,new Revisions('reader',0))
  const state={max:100,latest:true,denied:false,offline:false,hidden:new Set<number>()}
  const calls:(number|undefined)[]=[]
  const read=async(before?:number)=>{
    calls.push(before)
    if (state.offline) throw Object.assign(Error(),{code:'NETWORK'})
    if (state.denied) throw Object.assign(Error(),{code:'UNAVAILABLE'})
    const posts=[]
    for (let n=Math.min((before??Infinity)-1,state.max);n>0 && posts.length<40;n--)
      if (!state.hidden.has(n)) posts.push(post(n))
    return {id,posts,last:post(state.max),unread:state.max-100}
  }
  const options={
    queryKey:key,initialPageParam:undefined as number|undefined,retry:false,gcTime:Infinity,staleTime:0,
    queryFn:({pageParam}:{pageParam?:number})=>readHistoryPage(cache,id,pageParam,state.latest,read),
    getNextPageParam:(page:Awaited<ReturnType<typeof read>>)=>page.posts.length===40?page.posts.at(-1)?.position:undefined,
  }
  const observer=new InfiniteQueryObserver(cache,options)
  const stop=observer.subscribe(()=>{})
  t.after(()=>{stop();stream.close();cache.clear()})
  await observer.refetch(reuseFetch)
  const snapshot=()=>observer.getCurrentResult().data!
  const visible=()=>failedRead(observer.getCurrentResult())?[]:snapshot().pages.flatMap(p=>p.posts.map(x=>x.position))
  const signal=(n:number)=>stream.accept({user_id:'reader',revision:n,topic:'messages',ref:id})
  const flush=async()=>{t.mock.timers.tick(120);await settled()}
  const focus=(enabled:boolean)=>observer.setOptions({...options,enabled})
  calls.length=0
  return {cache,observer,state,calls,snapshot,visible,signal,flush,focus}
}

test('five signals keep the loaded end, refresh unread and never certify an invisible newest post',async t=>{
  const {cache,observer,state,calls,snapshot,visible,signal,flush}=await setup(t)
  state.latest=false
  await observer.fetchNextPage(reuseFetch)
  const initial=visible()
  assert.equal(initial.at(-1),21)
  calls.length=0
  for (let i=1;i<=5;i++) { state.max++;signal(i) }
  await flush()
  assert.deepEqual(calls,[101,61])
  assert.deepEqual(visible(),initial)
  const {last,unread,posts}=snapshot().pages[0]
  assert.equal(last.position,105)
  assert.equal(unread,5)
  assert.equal(canMarkRead({active:true,focused:true,covered:false,near:true,visibleId:posts[0].id,
    firstId:posts[0].id,lastId:last.id,position:last.position,unread,confirmed:100}),false)
  state.latest=true
  const old=snapshot()
  assert.equal(followLatest(cache,id,old),true)
  assert.equal(followLatest(cache,id,old),false)
  await settled()
  assert.deepEqual(calls,[101,61,undefined])
  assert.equal(visible()[0],105)
  assert.equal(followLatest(cache,id,snapshot()),false)
  await observer.fetchNextPage(reuseFetch)
  assert.equal(calls.at(-1),66)
  assert.equal(new Set(visible()).size,80)
})

test('after a background gap preserve the current window and load only the head on return to latest',async t=>{
  const {cache,state,calls,snapshot,visible,signal,flush,focus}=await setup(t)
  state.latest=false
  focus(false)
  state.max+=207
  signal(207)
  await flush()
  assert.deepEqual(calls,[])
  focus(true)
  await settled()
  assert.deepEqual(calls,[101])
  assert.equal(visible().at(-1),61)
  assert.equal(snapshot().pages[0].last.position,307)
  state.latest=true
  assert.equal(followLatest(cache,id,snapshot()),true)
  await settled()
  assert.deepEqual(calls,[101,undefined])
  assert.equal(visible()[0],307)
  state.max++
  signal(208)
  await flush()
  assert.equal(visible()[0],308)
  assert.equal(followLatest(cache,id,snapshot()),false)
  assert.deepEqual(calls,[101,undefined,undefined])
})

test('no new post adds no catch-up, removed rows disappear and an old window cannot undo loss of access',async t=>{
  const {cache,observer,state,calls,snapshot,visible,signal,flush}=await setup(t)
  state.latest=false
  state.hidden.add(74)
  await observer.refetch(reuseFetch)
  assert.equal(visible().includes(74),false)
  assert.equal(followLatest(cache,id,snapshot()),false)
  state.max++
  signal(1)
  await flush()
  const old=snapshot()
  state.denied=true
  signal(3)
  await flush()
  assert.deepEqual(visible(),[])
  assert.equal(followLatest(cache,id,old),false)
  assert.deepEqual(calls,[101,101,101])
})

test('an interrupted older page does not strand deferred arrivals after scrolling back',async t=>{
  const {cache,state,calls,observer,snapshot,visible,signal,flush}=await setup(t)
  state.latest=false
  state.max++
  signal(1)
  await flush()
  state.offline=true
  await observer.fetchNextPage(reuseFetch)
  assert.equal(observer.getCurrentResult().isFetchNextPageError,true)
  assert.equal(visible()[0],100)
  state.offline=false
  state.latest=true
  assert.equal(followLatest(cache,id,snapshot()),true)
  await settled()
  assert.deepEqual(calls,[101,61,undefined])
  assert.equal(visible()[0],101)
})
