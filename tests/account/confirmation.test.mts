import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import * as confirmation from '../../src/auth/confirmation.ts'

const code = 'x'.repeat(32)
const empty = { data: { session: null }, error: null }
const active = { data: { session: {} }, error: null }
const failed = { data: { session: null }, error: new Error('offline') }

test('a returned link needs a confirmed empty session before it may consume the code', async () => {
  const supplied = confirmation.confirmationCode('uskociapp://auth?code=' + code, 'play')
  assert.equal(supplied, code)
  const exchanged: string[] = []
  const exchangeCodeForSession = async (value: string) => { exchanged.push(value); return active }
  for (const getSession of [async () => failed, async () => { throw Error('read') }]) {
    assert.equal(await confirmation.exchangeConfirmation({getSession, exchangeCodeForSession}, supplied), 'FAILED')
  }
  const check = Promise.withResolvers<typeof active>()
  const pending = confirmation.exchangeConfirmation({getSession: () => check.promise, exchangeCodeForSession}, supplied)
  check.resolve(active)
  assert.equal(await pending, 'ACTIVE')
  assert.deepEqual(exchanged, [])
  assert.equal(await confirmation.exchangeConfirmation({getSession: async () => empty, exchangeCodeForSession}, supplied), 'SIGNED_IN')
  assert.deepEqual(exchanged, [code])
})

test('a rejected or empty exchange reports failure without retrying', async () => {
  for (const exchange of [async () => failed, async () => empty, async () => { throw Error('exchange') }]) {
    let count = 0
    const result = await confirmation.exchangeConfirmation({
      getSession: async () => empty,
      exchangeCodeForSession: () => { count++; return exchange() },
    }, code)
    assert.equal(result, 'FAILED')
    assert.equal(count, 1)
  }
})

const source = ts.transpileModule(readFileSync(new URL('../../src/auth/provider-login.ts', import.meta.url), 'utf8'), {
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
}).outputText

for (const provider of ['google', 'apple']) {
  test(provider + ' surfaces a failed session read, respects cancellation and never replaces another login', async () => {
    const origin = 'https://example.invalid'
    let outcome = 'read-error'
    let checks = 0, exchanges = 0
    const auth = {
      signInWithOAuth: async () => ({ data: { flowId:'a'.repeat(32),
        url: origin + '/auth/v1/authorize?code_challenge_method=s256&provider=' + provider } }),
      getSession: async () => { checks++; return outcome === 'read-error' ? failed : outcome === 'other' ? active : empty },
      exchangeCodeForSession: async (_code:string, flow:{flowId:string}) => {
        assert.equal(flow.flowId,'a'.repeat(32))
        exchanges++
        return active
      },
    }
    const mocks: Record<string, unknown> = {
      './confirmation': confirmation,
      'react-native':{Platform:{OS:'ios'}},
      '@/data/client': { authStorageKey:'test.auth', vault:{ setItem:async()=>{}, removeItem:async()=>{} },
        backend: () => ({auth}), build: { url: origin, target: 'play', signIn: {[provider]: true} } },
      'expo-web-browser': { openAuthSessionAsync: async () => ({
        type: outcome === 'cancel' ? 'cancel' : 'success',
        url: confirmation.confirmationTarget(outcome === 'wrong' ? 'staging' : 'play') + '?code=' + code,
      }) },
    }
    const mod = {} as {providerLogin(name: string): Promise<void>}
    runInNewContext(source, {exports: mod, require: (name: string) => mocks[name]})
    await assert.rejects(mod.providerLogin(provider), /PROVIDER_LOGIN/)
    outcome = 'cancel'
    await mod.providerLogin(provider)
    outcome = 'wrong'
    await assert.rejects(mod.providerLogin(provider), /INVALID_CALLBACK/)
    outcome = 'other'
    await mod.providerLogin(provider)
    assert.deepEqual([checks, exchanges], [2, 0])
    outcome = 'empty'
    await mod.providerLogin(provider)
    assert.deepEqual([checks, exchanges], [3, 1])
  })
}

// An interrupted process leaves only the scoped SDK verifier and a bounded
// intent in encrypted storage. Simulate process replacement with a fresh VM.
test('provider resumes one matching cold intent and cannot replay, downgrade or take over a session', async () => {
  const origin = 'https://example.invalid'
  const build = { url:origin, target:'play', signIn:{google:true} }
  const callback = confirmation.confirmationTarget('play')+'?code='+code
  const flowId = 'b'.repeat(32)
  const marker = 'test.auth.provider.play'
  const map = new Map<string,string>()
  let session = empty as typeof empty | typeof active | typeof failed
  let calls = 0
  const vault = {
    getItem:async (k:string) => map.get(k) ?? null,
    setItem:async (k:string,v:string) => { map.set(k,v) },
    removeItem:async (k:string) => { map.delete(k) },
  }
  const browser = Promise.withResolvers<never>()
  const opened = Promise.withResolvers<void>()
  const auth = {
    signInWithOAuth:async () => ({data:{flowId,url:origin+'/auth/v1/authorize?provider=google&code_challenge_method=s256'}}),
    getSession:async () => session,
    exchangeCodeForSession:async (value:string,flow:{flowId:string}) => {
      calls++
      assert.equal(value,code)
      assert.equal(flow.flowId,flowId)
      assert.equal(map.has(marker),false)
      return active
    },
  }
  function start() {
    const mocks:Record<string, unknown> = {
      './confirmation':confirmation,
      'react-native':{Platform:{OS:'ios'}},
      '@/data/client':{vault,authStorageKey:'test.auth',backend:()=>({auth}),build},
      'expo-web-browser':{openAuthSessionAsync:()=>{opened.resolve(); return browser.promise}},
    }
    const api = {} as typeof import('../../src/auth/provider-login.ts')
    runInNewContext(source, {exports:api, require:(name:string)=>mocks[name]})
    return api
  }
  const first = start()
  void first.providerLogin('google')
  await opened.promise
  assert.equal(await first.resumeProvider(callback),'BUSY')
  const stored = JSON.parse(map.get(marker)!)
  assert.deepEqual(stored,{flowId,provider:'google',at:stored.at})
  assert.ok(Number.isSafeInteger(stored.at))
  const denied=confirmation.confirmationTarget('play')+'?error=access_denied&error_description=ignored'
  const rejected=start()
  for(const unrelated of [denied.replace('uskociapp','uskoci-staging'),denied.replace('auth?','auth/other?'),
    denied.replace('error=access_denied','error='),denied+'#code='+code,denied+'&code='+code]) {
    assert.equal(await rejected.resumeProvider(unrelated),'NONE')
    assert.equal(map.has(marker),true)
  }
  for(const reply of [denied,denied.replace('?','#')]) {
    map.set(marker,JSON.stringify(stored))
    assert.equal(await rejected.resumeProvider(reply),'FAILED')
    assert.equal(map.has(marker),false)
    assert.equal(await rejected.resumeProvider(callback),'NONE')
    assert.equal(calls,0)
  }
  map.set(marker,JSON.stringify(stored))
  const next = start()
  for (const invalid of [callback+'#token=other',callback+'&code='+code,callback.replace('uskociapp','uskoci-staging')]) {
    assert.equal(await next.resumeProvider(invalid),'NONE')
  }
  assert.deepEqual(await Promise.all([next.resumeProvider(callback),next.resumeProvider(callback)]),['SIGNED_IN','BUSY'])
  assert.equal(await start().resumeProvider(callback),'NONE')
  for (const value of [{at:Date.now()-600_000},{at:Date.now()+60_000},{flowId:null},{provider:'apple'}]) {
    map.set(marker,JSON.stringify({...stored,...value}))
    assert.equal(await start().resumeProvider(callback),'FAILED')
    assert.equal(map.has(marker),false)
  }
  for (session of [failed,active]) {
    map.set(marker,JSON.stringify(stored))
    assert.equal(await start().resumeProvider(callback),session===failed?'FAILED':'ACTIVE')
    assert.equal(await start().resumeProvider(callback),'NONE')
  }
  assert.equal(calls,1)
})

test('an Android browser dismiss races a late URL only for this open flow',async()=>{
  const origin='https://fixture.invalid'
  const target=confirmation.confirmationTarget('play')
  const url=target+'?code='+code
  let exchanges=0,removed=0,login=false
  let release: ((value:{url:string})=>void)|undefined
  let elapsed: (()=>void)|undefined
  let result='dismiss'
  const vault={setItem:async()=>{},removeItem:async()=>{}}
  const auth={
    signInWithOAuth:async()=>({data:{
      flowId:'a'.repeat(32),url:origin+'/auth/v1/authorize?provider=google&code_challenge_method=s256'
    }}),
    getSession:async()=>login?active:empty,
    exchangeCodeForSession:async(received:string)=>{
      exchanges++
      assert.equal(received,code)
      return active
    }
  }
  const mocks:Record<string,unknown>={
    './confirmation':confirmation,
    '@/data/client':{authStorageKey:'test.auth',vault,backend:()=>({auth}),
      build:{target:'play',url:origin,signIn:{google:true}}},
    'react-native':{Platform:{OS:'android'},Linking:{
      addEventListener:(kind:string,handler:typeof release)=>{
        assert.equal(kind,'url')
        assert.equal(release,undefined)
        release=handler
        return {remove:()=>{removed++;release=undefined}}
      }
    }},
    'expo-web-browser':{openAuthSessionAsync:async()=>({type:result,url})},
  }
  const api={} as typeof import('../../src/auth/provider-login.ts')
  runInNewContext(source,{
    exports:api,require:(name:string)=>mocks[name],
    setTimeout:(fn:()=>void,ms:number)=>{
      assert.ok(ms>0&&ms<=500)
      elapsed=fn
      return 1
    },
    clearTimeout:()=>{elapsed=undefined}
  })
  async function pending(){
    const task=api.providerLogin('google')
    await new Promise(resolve=>setImmediate(resolve))
    if(!release||!elapsed)throw Error('Missing bounded Android callback listener')
    return {task,send:release,expire:elapsed}
  }
  const first=await pending()
  first.send({url:'uskociapp://other'})
  first.send({url:url+'#token'})
  first.send({url})
  first.send({url})
  await first.task
  assert.equal(exchanges,1)
  assert.equal(elapsed,undefined)
  assert.equal(release,undefined)
  const closed=await pending()
  closed.expire()
  await closed.task
  closed.send({url})
  assert.equal(exchanges,1)
  const other=await pending()
  login=true
  other.send({url})
  await other.task
  assert.equal(exchanges,1)
  login=false
  result='cancel'
  await api.providerLogin('google')
  assert.equal(exchanges,1)
  result='success'
  await api.providerLogin('google')
  assert.equal(exchanges,2)
  result='dismiss'
  const refused=await pending()
  refused.send({url:target+'?error=access_denied'})
  refused.expire()
  await assert.rejects(refused.task,/PROVIDER_LOGIN/)
  assert.equal(exchanges,2)
  assert.equal(removed,6)
  assert.equal(release,undefined)
  assert.equal(elapsed,undefined)
})
