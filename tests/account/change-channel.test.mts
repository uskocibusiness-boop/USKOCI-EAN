import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test, type TestContext } from 'node:test'
import { setImmediate as settle } from 'node:timers/promises'
import { runInNewContext } from 'node:vm'
import { QueryClient, QueryObserver } from '@tanstack/react-query'
import ts from 'typescript'
import { watchRevisions } from '../../src/auth/revision-refresh.ts'
import { Revisions } from '../../src/auth/revisions.ts'

const code = ts.transpileModule(readFileSync(new URL('../../src/auth/changes.tsx',import.meta.url),'utf8'),{
  compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
}).outputText

// The app and the real query cache run on a controlled clock. The provider
// reports its socket lifecycle, including a delayed clean close on Android.
function foreground(t:TestContext, closing=false, failures:number[]=[]) {
  t.mock.timers.enable({apis:['setTimeout']})
  const cache = new QueryClient({defaultOptions:{queries:{gcTime:Infinity,retry:false}}})
  const hooks:(()=>void)[]=[]
  const subscribers:((status:string)=>void)[]=[]
  const pending:AbortSignal[]=[]
  let reads=0,joins=0,removed=0
  const observer=new QueryObserver(cache,{queryKey:['messages.thread',{id:'chat'}],
    initialData:6,staleTime:Infinity,queryFn:async()=>{reads++;return 7}})
  const detach=observer.subscribe(()=>{})
  const api={
    realtime:{isDisconnecting:()=>closing,isConnecting:()=>false},
    channel(name:string,options:{config:{postgres_changes_options:{wait:boolean}}}) {
      assert.equal(name,'changes-me')
      assert.equal(options.config.postgres_changes_options.wait,true)
      assert.equal(closing,false)
      joins++
      return {
        on(event:string,filter:{filter:string;table:string}){
          assert.equal(event,'postgres_changes')
          assert.equal(filter.table,'changes')
          assert.equal(filter.filter,'user_id=eq.me')
          return this
        },
        subscribe(listener:(status:string)=>void){subscribers.push(listener)},
      }
    },
    async removeChannel(){removed++},
    from(table:string) {
      assert.equal(table,'changes')
      return {
        select(){return this},
        eq(field:string,owner:string){assert.equal(field,'user_id');assert.equal(owner,'me');return this},
        abortSignal(signal:AbortSignal){pending.push(signal);return this},
        async maybeSingle(){
          const status=failures.shift()
          return status ? {error:true,status} : {data:{user_id:'me',revision:7,topic:'messages',ref:'chat'}}
        },
      }
    },
  }
  const mods: Record<string,unknown> = {
    react:{useState:(value:unknown)=>[typeof value==='function'?value():value,()=>{}],
      useEffect:(setup:()=>()=>void)=>hooks.push(setup())},
    'react-native':{AppState:{currentState:'active',addEventListener:()=>({remove(){}})}},
    '@tanstack/react-query':{useQueryClient:()=>cache},
    '@/data/client':{backend:()=>api},'./revisions':{Revisions},'./revision-refresh':{watchRevisions},
  }
  const out={} as typeof import('../../src/auth/changes')
  runInNewContext(code,{exports:out,setTimeout,clearTimeout,AbortController,require:(key:string)=>mods[key]})
  out.Changes({userId:'me',initialRevision:6})
  const close=()=>{for(const hook of hooks.splice(0))hook()}
  t.after(()=>{close();detach();cache.clear()})
  return {close,open:()=>{closing=false},emit:(n:number,state:string)=>subscribers[n](state),
    tick:async (ms:number)=>{await settle();t.mock.timers.tick(ms);await settle()},
    counts:()=>({joins,removed,probes:pending.length,reads})}
}

test('resume waits for an unfinished socket close, catches up, and rejoins only a closed channel',async t=>{
  const app=foreground(t,true)
  await app.tick(10)
  assert.equal(app.counts().joins,0)
  app.open()
  await app.tick(500)
  app.emit(0,'SUBSCRIBED')
  await app.tick(200)
  assert.deepEqual(app.counts(),{joins:1,removed:0,probes:1,reads:1})
  app.emit(0,'CHANNEL_ERROR')
  await app.tick(1000)
  assert.equal(app.counts().joins,1)
  app.emit(0,'CLOSED')
  await app.tick(500)
  app.emit(0,'SUBSCRIBED')
  app.emit(1,'SUBSCRIBED')
  await app.tick(200)
  assert.deepEqual(app.counts(),{joins:2,removed:0,probes:2,reads:1})
  app.close()
  app.emit(1,'CLOSED')
  await app.tick(60_000)
  assert.deepEqual(app.counts(),{joins:2,removed:1,probes:2,reads:1})
})

test('backgrounding during delayed reconnect leaves no channel or read',async t=>{
  const app=foreground(t,true)
  app.close()
  app.open()
  await app.tick(60_000)
  assert.deepEqual(app.counts(),{joins:0,removed:0,probes:0,reads:0})
})

test('the catch-up read recovers once from a gateway timeout and never retries denied access',async t=>{
  const app=foreground(t,false,[504,403])
  app.emit(0,'SUBSCRIBED')
  await app.tick(1500)
  await app.tick(60_000)
  assert.deepEqual(app.counts(),{joins:1,removed:0,probes:2,reads:0})
  app.emit(0,'SUBSCRIBED')
  await app.tick(200)
  assert.equal(app.counts().reads,1)
})
