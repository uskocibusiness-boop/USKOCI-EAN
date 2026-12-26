import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { setImmediate } from 'node:timers/promises'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import { createClient } from '@supabase/supabase-js'
import { QueryClient, QueryObserver } from '@tanstack/react-query'
import ts from 'typescript'
import { deviceSignOut } from '../../src/data/device-signout.ts'
import * as identity from '../../src/data/session-identity.ts'
import * as routes from '../../src/alerts/routes.ts'
import { ForegroundAlerts } from '../../src/alerts/presence.ts'
import { Revisions } from '../../src/auth/revisions.ts'

// Real client modules and installed SDK, isolated transports and OS surfaces.
function compile(name:string) {
  const source=readFileSync(new URL('../../src/alerts/'+name+'.ts',import.meta.url),'utf8')
  const code=ts.transpileModule(source,{
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
  }).outputText
  return function load<T>(modules:Record<string,unknown>) {
    const out={} as T
    runInNewContext(code,{exports:out,require(name:string){
      assert.ok(Object.hasOwn(modules,name))
      return modules[name]
    }},{timeout:2000})
    return out
  }
}
const nativeModule=compile('native'),runtimeModule=compile('runtime')
const owner='12121212-1212-4212-8212-121212121212'
type Options={ physical?:boolean; stored?:string|null; choice?:string; enabled?:boolean; offline?:boolean; switched?:boolean
  unavailable?:boolean; stalled?:boolean; logoutError?:boolean; closing?:boolean }

async function phone(options:Options={}, cache?: QueryClient) {
  const seen:string[]=[]
  let login=0,enabled=options.enabled??true
  const secret=options.stored===undefined ? 'e'.repeat(64) : options.stored
  const mock:typeof fetch=async(input,init)=>{
    const url=new URL(String(input))
    const endpoint=url.pathname.split('/').at(-1)
    if (endpoint==='verify') {
      login++
      return Response.json({access_token:'synthetic-'+login,token_type:'bearer',refresh_token:'synthetic',expires_in:7200,
        user:{id:options.switched && login>1?'next-owner':owner,email:'device@example.invalid'}})
    }
    if (endpoint==='logout') {
      seen.push('logout:'+url.searchParams.get('scope'))
      return options.logoutError ? new Response(null,{status:503}) : Response.json({})
    }
    const {op,body,request_id}=JSON.parse(String(init?.body))
    if (new Headers(init?.headers).get('authorization')!=='Bearer synthetic-1' ||
      Object.keys(body).join()!=='installationKey' || body.installationKey!==secret) seen.push('unexpected identity or input')
    seen.push(op)
    if (endpoint==='uskoci_read' && op==='alerts.device') return Response.json({enabled,preview:'SUMMARY'})
    if (endpoint!=='uskoci_commit' || op!=='alerts.unregister' || !request_id) seen.push('unexpected write')
    if (options.stalled) {
      init?.signal?.addEventListener('abort',()=>seen.push('abort'),{once:true})
      return await new Promise<Response>(()=>{}) // even a transport ignoring abort cannot block sign-out
    }
    if (options.unavailable) return new Response(null,{status:503})
    enabled=false
    return Response.json({id:owner,enabled:false})
  }
  const client=createClient('https://alerts.invalid','synthetic',{
    auth:{autoRefreshToken:false,persistSession:false,detectSessionInUrl:false},global:{fetch:mock},
  })
  const enter=async()=>{
    const {data,error}=await client.auth.verifyOtp({email:'device@example.invalid',token:'0'.repeat(6),type:'signup'})
    assert.ifError(error)
    assert.ok(data.session)
    return data.session
  }
  const session=await enter()
  const {bind,signOut}=deviceSignOut(async(scope)=>{
    const {error}=await client.auth.signOut({scope})
    if (error) throw error
  })
  const event=()=>({remove(){}})
  let receive=()=>{}, dropped=()=>{}
  const notifications={
    addNotificationReceivedListener:(fn:()=>void)=>{receive=fn;return event()},
    addNotificationsDroppedListener:(fn:()=>void)=>{dropped=fn;return event()},
    addNotificationResponseReceivedListener:event,
    setNotificationHandler(){},getLastNotificationResponse(){return null},
    clearLastNotificationResponse(){seen.push('clear')},
    dismissAllNotificationsAsync(){seen.push('dismiss');return Promise.resolve()},
    setAutoServerRegistrationEnabledAsync(allow:boolean){seen.push(allow?'start':'stop');return Promise.resolve()},
  }
  const modules={
    'react-native':{Platform:{OS:'ios'},AppState:{currentState:'active',addEventListener:event}},
    'expo': { requireOptionalNativeModule:()=>assert.fail('iOS never loads the Android capability module') },
    'expo-device':{isDevice:options.physical!==false},'expo-crypto':{randomUUID:()=>owner},
    'expo-notifications':notifications,'@/data/rpc':{Failure:Error},'./routes':routes,
    '@/data/client':{backend:()=>client,bindPushSignOut:bind,build:{target:'appstore',eas:{projectId:owner}},
      vault:{getItem:(key:string)=>Promise.resolve(key.includes('.choice.')?(options.choice??'auto'):secret),
        setItem(){seen.push('changed preference')}}},
  }
  const native=nativeModule<typeof import('../../src/alerts/native.ts')>(modules)
  let unmount=()=>{}
  const runtime=runtimeModule<typeof import('../../src/alerts/runtime.ts')>({...modules,
    '@/ui/arrival':{watchArrivalWindow:()=>()=>{}},'./native':native,'./presence':{ForegroundAlerts},'expo-router':{},'@/data/session-identity':identity,
    react:{useRef:(current:boolean)=>({current}),useEffect:(run:()=>()=>void)=>{unmount=run()}},
    '@/auth/account':{useAccount:()=>({account:{userId:owner},session})},
    '@tanstack/react-query':{onlineManager:{isOnline:()=>!options.offline},useQueryClient:()=>cache??({
      getQueryData:()=>({profile:{id:owner,status:options.closing?'CLOSING':'ACTIVE'}}),
    })},
  })
  runtime.useAlertRuntime(false)
  await setImmediate()
  return {seen,signOut,session:async()=>(await client.auth.getSession()).data.session,enter,unmount,
    check:()=>native.readDevice(owner),receive,dropped,afterRead:()=>runtime.refreshInbox(cache!,owner)}
}

test('inbox arrivals and reads spare the device, while gaps and account changes still recheck it',async()=>{
  const cache=new QueryClient({defaultOptions:{queries:{gcTime:Infinity,retry:false}}})
  const app=await phone({},cache)
  const key=['alerts.device',owner]
  const current=['alerts.list',owner], other=['alerts.list','other'], count=['alerts.unread',{}]
  const stop=new QueryObserver(cache,{queryKey:key,queryFn:app.check}).subscribe(()=>{})
  try {
    await setImmediate()
    assert.deepEqual(app.seen,['alerts.device'])
    for (const refresh of [app.receive,app.afterRead]) {
      for (const k of [current,other,count]) cache.setQueryData(k,{})
      refresh()
      await setImmediate()
      assert.equal(cache.getQueryState(current)?.isInvalidated,true)
      assert.equal(cache.getQueryState(count)?.isInvalidated,true)
      assert.equal(cache.getQueryState(other)?.isInvalidated,false)
      assert.deepEqual(app.seen,['alerts.device'])
    }
    app.dropped()
    await setImmediate()
    assert.deepEqual(app.seen,['alerts.device','alerts.device'])
    const revisions=new Revisions(owner,0)
    revisions.accept({user_id:owner,revision:1,topic:'account',ref:null})
    const match=revisions.drain()!
    await cache.invalidateQueries({predicate:q=>match(q.queryKey)})
    assert.deepEqual(app.seen,['alerts.device','alerts.device','alerts.device'])
    await app.signOut()
    cache.setQueryData(current,{})
    app.receive()
    app.dropped()
    await setImmediate()
    assert.equal(cache.getQueryState(current)?.isInvalidated,false)
    assert.equal(app.seen.filter(e=>e==='alerts.device').length,3)
  } finally {stop();app.unmount();cache.clear()}
})

test('active local and global exits detach exactly once, then clear native notifications',async()=>{
  for (const scope of ['local','global'] as const) {
    const app=await phone()
    assert.equal((await app.check()).enabled,true)
    app.seen.length=0
    await Promise.all([app.signOut(scope),app.signOut(scope)])
    await setImmediate()
    assert.deepEqual(app.seen.filter(e=>e.startsWith('alerts.')),['alerts.unregister'])
    assert.deepEqual(app.seen.filter(e=>e.startsWith('logout:')),['logout:'+scope])
    assert.equal(app.seen[0],'alerts.unregister')
    assert.deepEqual(app.seen.filter(e=>!e.includes(':')).sort(),['alerts.unregister','clear','dismiss','stop'])
    assert.equal(await app.session(),null)
    app.unmount()
  }
})

test('early exit checks only an existing installation, others and offline exits do not touch the device RPC',async()=>{
  for (const [options,expected] of [
    [{},['alerts.device','alerts.unregister']], [{enabled:false},['alerts.device']],
    [{stored:null},[]], [{stored:'bad'},[]], [{choice:'off'},[]], [{offline:true},[]], [{physical:false},[]],
  ] as const) {
    const app=await phone(options)
    await app.signOut('others')
    assert.deepEqual(app.seen,['logout:others'])
    assert.ok(await app.session())
    await app.signOut()
    assert.deepEqual(app.seen.filter(e=>!['clear','dismiss','stop'].includes(e)),['logout:others',...expected,'logout:local'])
    assert.equal(await app.session(),null)
  }
})

test('unavailable or hung unregister cannot block local exit, including a failed remote logout',async()=>{
  for (const stalled of [false,true]) {
    const app=await phone({unavailable:true,stalled,logoutError:true})
    await assert.rejects(app.signOut())
    assert.equal(await app.session(),null)
    assert.deepEqual(app.seen.filter(e=>!['clear','dismiss','stop'].includes(e)),
      ['alerts.device','alerts.unregister',...(stalled?['abort']:[]),'logout:local'])
  }
})

test('a fresh sign-in, even of the same person, cancels the old exit before it can revoke the new session',async()=>{
  for (const switched of [true,false]) {
    const app=await phone({stalled:true,switched})
    const logout=app.signOut()
    for (let i=0;i<30 && !app.seen.includes('alerts.unregister');i++) await setImmediate()
    assert.ok(app.seen.includes('alerts.unregister'))
    const fresh=await app.enter()
    await logout
    assert.deepEqual(app.seen.filter(e=>!['clear','dismiss','stop'].includes(e)),['alerts.device','alerts.unregister','abort'])
    assert.equal((await app.session())?.access_token,fresh.access_token)
  }
})

test('confirmed closure clears local notifications on unmount with no extra registration change',async()=>{
  const app=await phone({closing:true})
  app.unmount()
  await setImmediate()
  assert.deepEqual(app.seen.sort(),['clear','dismiss','stop'])
})

test('a second session for the same account rechecks the device; rotating only the access token does not',async()=>{
  let calls=0, first=true, saved:unknown[]|undefined, stop:(()=>void)|undefined
  const session={user:{id:owner},access_token:''}
  const cache={}
  const signedOut={current:false}
  // Drive just the effect that binds a device, keeping the mounted owner and cache.
  const runtime=runtimeModule<typeof import('../../src/alerts/runtime.ts')>({
    react:{useRef:()=>signedOut,useEffect(run:()=>()=>void,deps:unknown[]){
      if(!first)return
      first=false
      if(saved && deps.length===saved.length && deps.every((d,i)=>Object.is(d,saved![i])))return
      stop?.();saved=deps;stop=run()
    }},
    'react-native':{AppState:{currentState:'active',addEventListener:()=>({remove(){}})}},
    'expo-router':{},'expo-notifications':{addPushTokenListener:()=>({remove(){}})},
    '@tanstack/react-query':{onlineManager:{isOnline:()=>true,subscribe:()=>()=>{}},useQueryClient:()=>cache},
    '@/auth/account':{useAccount:()=>({session,account:{userId:owner}})},
    '@/data/client':{},'@/data/rpc':{},'@/data/session-identity':identity,
    '@/ui/arrival':{watchArrivalWindow:()=>()=>{}},'./routes':routes,'./presence':{ForegroundAlerts},
    './native':{supportsPush:true,async syncDevice(){calls++;return {allowed:true,changed:false}}},
  })
  function render(id:string,n:number){
    const payload={sub:owner,session_id:id,exp:Math.floor(Date.now()/1000)+300,jti:n}
    session.access_token='fixture.'+Buffer.from(JSON.stringify(payload)).toString('base64url')+'.fixture'
    first=true;runtime.useAlertRuntime(true)
  }
  try{
    render('11111111-1111-4111-8111-111111111111',1)
    render('11111111-1111-4111-8111-111111111111',2)
    assert.equal(calls,1)
    render('22222222-2222-4222-8222-222222222222',3)
    assert.equal(calls,2)
  } finally {stop?.()}
})
