import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test, type TestContext } from 'node:test'
import { setImmediate as settled } from 'node:timers/promises'
import { focusManager, InfiniteQueryObserver, onlineManager, QueryClient, QueryObserver } from '@tanstack/react-query'
import { PostgrestClient } from '@supabase/postgrest-js'
import ts from 'typescript'
import * as account from '../../src/data/account-action.ts'
import * as message from '../../src/data/message-send.ts'

const source=(path:string)=>readFileSync(new URL('../../src/'+path,import.meta.url),'utf8')
const normal={status:200,code:''}
const busy={status:504,code:'PGRST003'}
const wait=()=>{
  let resume!:()=>void
  const promise=new Promise<void>(resolve=>{resume=resolve})
  return {promise,resume}
}

// Use the installed PostgREST client and the app's actual Query options.
// The only HTTP adapter is a local function with synthetic responses.
function setup(t:TestContext,first=busy,second=normal,random=.5) {
  t.mock.timers.enable({apis:['setTimeout','Date'],now:100_000})
  const tick=async(ms:number)=>{t.mock.timers.tick(ms);await settled()}
  const calls:string[]=[]
  const gates=new Map<number,Promise<void>>()
  const db=new PostgrestClient('https://fixture.invalid',{fetch:async(_url,init)=>{
    assert.equal(init?.method,'POST')
    const {op,body}=JSON.parse(String(init.body))
    const index=calls.push(op+'-'+body.role)
    await gates.get(index)
    const result=index===1?first:index===2?second:normal
    return new Response(JSON.stringify(result.status===200?{value:index}:
      {code:result.code,message:'UNAVAILABLE'}),{status:result.status})
  }})
  function load(filename:string,imports:Record<string,unknown>) {
    const js=ts.transpileModule(source('data/'+filename),{fileName:filename,compilerOptions:{
      module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
    const api={}
    new Function('exports','require','Math','performance',js)(api,
      (name:string)=>{assert.ok(Object.hasOwn(imports,name));return imports[name]},
      Object.assign(Object.create(Math),{random:()=>random}),{now:()=>Date.now()})
    return api
  }
  const rpc=load('rpc.ts',{'expo-crypto':{randomUUID:()=>'test'},'./client':{backend:()=>db},
    './account-action.ts':account,'./message-send.ts':message}) as typeof import('../../src/data/rpc.ts')
  const {watchBusyReads}=load('read-retry.ts',{'./rpc':rpc}) as typeof import('../../src/data/read-retry.ts')
  const matched=source('app/_layout.tsx').match(/defaultOptions: (\{[\s\S]*?\}) \}\)\)/)
  assert.ok(matched)
  const defaults=new Function('onlineManager','Failure','return ('+matched[1]+')')(onlineManager,rpc.Failure)
  function session() {
    const cache=new QueryClient({defaultOptions:defaults})
    cache.mount()
    const stop=watchBusyReads(cache)
    t.after(()=>{stop();cache.unmount();cache.clear()})
    return cache
  }
  const cache=session()
  function screen(role='WORKER',owner=cache,automatic=true) {
    const key=['agreements.list',{role}]
    const options={queryKey:key,gcTime:Infinity,...(!automatic && {retry:false}),
      queryFn:({signal}:{signal:AbortSignal})=>rpc.read<{value:number}>('agreements.list',{role},signal)}
    const view=new QueryObserver(owner,options)
    const leave=view.subscribe(()=>{})
    t.after(leave)
    return {key,leave,state:()=>view.getCurrentResult(),
      visible:(enabled:boolean)=>view.setOptions({...options,enabled})}
  }
  return {rpc,screen,calls,gates,tick,cache,session}
}

for (const [fraction,delay] of [[0,250],[.5,1000],[.999999,1750]]) {
  test('an exact pool rejection shares one delayed read at '+delay+' ms and never adds a third',async t=>{
    const {screen,calls,tick}=setup(t,busy,busy,fraction)
    const first=screen()
    const same=screen()
    await settled()
    assert.equal(calls.length,1)
    first.visible(false)
    await tick(delay-1)
    assert.equal(calls.length,1)
    await tick(1)
    assert.equal(same.state().isError,true)
    assert.equal(same.state().error?.message,'NETWORK')
    await tick(5000)
    assert.equal(calls.length,2)
  })
}

test('an overlapping route and a same-tick focus transfer retain the original deadline',async t=>{
  const {screen,calls,tick}=setup(t)
  const view=screen()
  await settled()
  await tick(300)
  view.visible(false)
  const replacement=screen()
  await tick(699)
  assert.equal(calls.length,1)
  await tick(1)
  assert.equal(replacement.state().data?.value,2)
  assert.equal(calls.length,2)
})

test('a hidden last observer retires only its own queued retry and returns through a fresh read',async t=>{
  const {screen,calls,tick,cache,session}=setup(t)
  const a=screen()
  const shared=screen()
  await settled()
  a.visible(false)
  shared.leave()
  await settled()
  assert.equal(cache.getQueryState(a.key)?.fetchStatus,'idle')
  assert.equal(cache.getQueryState(a.key)?.isInvalidated,true)
  const otherRole=screen('OWNER')
  const otherSession=screen('WORKER',session())
  await tick(3000)
  assert.equal(otherRole.state().data?.value,2)
  assert.equal(otherSession.state().data?.value,3)
  assert.equal(a.state().data,undefined)
  a.visible(true)
  await settled()
  assert.equal(a.state().data?.value,4)
  assert.deepEqual(calls,['agreements.list-WORKER','agreements.list-OWNER',
    'agreements.list-WORKER','agreements.list-WORKER'])
})

test('leaving before the rejection prevents a retry without interrupting the original request',async t=>{
  const {screen,calls,tick,gates}=setup(t)
  const gate=wait()
  gates.set(1,gate.promise)
  const view=screen()
  view.visible(false)
  await settled()
  assert.equal(view.state().isFetching,true)
  gate.resume()
  await settled()
  await tick(2000)
  assert.equal(calls.length,1)
  assert.equal(view.state().isFetching,false)
})

test('a retry already sent is allowed to finish, including a refusal of access',async t=>{
  const {screen,calls,tick,gates}=setup(t,busy,{status:400,code:'P0001'})
  const gate=wait()
  gates.set(2,gate.promise)
  const view=screen()
  await settled()
  await tick(1000)
  assert.equal(calls.length,2)
  view.visible(false)
  await settled()
  assert.equal(view.state().isFetching,true)
  gate.resume()
  await settled()
  assert.equal(view.state().error?.message,'UNAVAILABLE')
})

test('a paused retry cannot resume an abandoned route on foreground',async t=>{
  const {screen,calls,tick}=setup(t)
  t.after(()=>focusManager.setFocused(undefined))
  const view=screen()
  await settled()
  focusManager.setFocused(false)
  await tick(2000)
  assert.equal(view.state().isPaused,true)
  view.visible(false)
  await settled()
  focusManager.setFocused(true)
  await settled()
  assert.equal(calls.length,1)
})

test('the active route resumes its paused read exactly once on foreground',async t=>{
  const {screen,calls,tick}=setup(t)
  t.after(()=>focusManager.setFocused(undefined))
  const view=screen()
  await settled()
  focusManager.setFocused(false)
  await tick(2000)
  assert.equal(view.state().isPaused,true)
  focusManager.setFocused(true)
  await settled()
  await tick(3000)
  assert.equal(view.state().data?.value,2)
  assert.equal(calls.length,2)
})

test('a hidden page retry keeps its old page and cursor until the visible refresh',async t=>{
  const {cache,tick,rpc}=setup(t,normal,busy)
  const pages:(number|undefined)[]=[]
  const options={
    queryKey:['tasks.search','discovery',{role:'WORKER'}],gcTime:Infinity,
    initialPageParam:undefined as number|undefined,
    queryFn:({signal,pageParam}:{signal:AbortSignal,pageParam?:number})=>{
      pages.push(pageParam)
      return rpc.read<{value:number}>('tasks.search',{role:'WORKER',before:pageParam},signal)
    },getNextPageParam:()=>40,
  }
  const view=new InfiniteQueryObserver(cache,options)
  t.after(view.subscribe(()=>{}))
  await settled()
  const pending=view.fetchNextPage({cancelRefetch:false})
  await settled()
  view.setOptions({...options,enabled:false})
  await settled()
  await tick(2000)
  await pending
  assert.deepEqual(pages,[undefined,40])
  assert.deepEqual(view.getCurrentResult().data?.pages,[{value:1}])
  assert.equal(cache.getQueryState(options.queryKey)?.isInvalidated,true)
  view.setOptions({...options,enabled:true})
  await settled()
  await view.fetchNextPage({cancelRefetch:false})
  assert.deepEqual(pages,[undefined,40,undefined,40])
  assert.deepEqual(view.getCurrentResult().data?.pages,[{value:3},{value:4}])
})

test('the pool response does not schedule offline retries',async t=>{
  const {screen,calls,tick}=setup(t)
  t.after(()=>onlineManager.setOnline(true))
  onlineManager.setOnline(false)
  const view=screen()
  await settled()
  await tick(3000)
  assert.equal(view.state().isError,true)
  assert.equal(calls.length,1)
})

test('a plain gateway timeout keeps the default one second retry',async t=>{
  const {screen,calls,tick}=setup(t,{status:504,code:'GATEWAY'},normal,0)
  screen()
  await settled()
  await tick(999)
  assert.equal(calls.length,1)
  await tick(1)
  assert.equal(calls.length,2)
})

test('explicit retry=false and imperative calls do not gain an automatic attempt',async t=>{
  const {screen,rpc,calls,tick}=setup(t,busy,busy,0)
  const view=screen('WORKER',undefined,false)
  await settled()
  assert.equal(view.state().isError,true)
  await assert.rejects(rpc.commit('applications.apply',{}),err=>
    err instanceof rpc.Failure && err.uncertain && err.poolRetry===undefined)
  await tick(5000)
  assert.equal(calls.length,2)
})
