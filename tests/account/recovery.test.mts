import test from 'node:test'
import assert from 'node:assert/strict'
import { createClient } from '@supabase/supabase-js'
import { createRecovery } from '../../src/auth/recovery.ts'

const email='owner@example.invalid'
const password='synthetic input'
const code='0'.repeat(6)
type Mode='offline'|'expired'|'same'
function fixture(options:{recover?:Mode;update?:Mode;logout?:Mode;mismatch?:boolean;delay?:Promise<void>}={}) {
  const calls:string[]=[]
  const storage=new Map<string,string>()
  const user={id:'synthetic',email:options.mismatch?'other@example.invalid':email}
  const response=(mode?:Mode,data:unknown={})=>mode==='offline' ? new Response(null,{status:503}) :
    mode==='same' ? Response.json({error_code:'same_password'},{status:422}) :
    mode==='expired' ? Response.json({error_code:'session_not_found'},{status:401}) : Response.json(data)
  // The SDK receives an in-memory transport without a network fallback.
  const mock:typeof fetch=async(input,init)=>{
    const url=new URL(String(input))
    const path=url.pathname.split('/').at(-1)
    calls.push(path==='logout' ? 'logout:'+url.searchParams.get('scope') : path ?? '')
    switch(path) {
      case 'signup': return Response.json({})
      case 'recover': return response(options.recover)
      case 'verify':
        await options.delay
        return Response.json({access_token:'test-only',token_type:'bearer',refresh_token:'synthetic',expires_in:7200,user})
      case 'user':
        assert.equal(init?.method,'PUT')
        return response(options.update,user)
      case 'logout': return response(options.logout)
      default: throw Error('Unexpected request')
    }
  }
  const client=(temporary:boolean)=>createClient('https://auth.invalid','synthetic',{
    auth:{storageKey:temporary?'test.reset':'test.login',flowType:'pkce',detectSessionInUrl:false,
      autoRefreshToken:false,persistSession:!temporary,storage:temporary?undefined:{
        getItem:key=>storage.get(key)??null,setItem:(key,value)=>{storage.set(key,value)},
        removeItem:key=>{storage.delete(key)},
      }},
    global:{fetch:mock},
  }).auth
  return {calls,storage,regular:client(false),start:()=>createRecovery(()=>client(true))}
}

test('recovery from the first request preserves the pending signup verifier and never signs the app in',async()=>{
  const app=fixture()
  await app.regular.signUp({email:'first@example.invalid',password})
  const saved=app.storage.get('test.login-code-verifier')
  assert.ok(saved)
  const recovery=app.start()
  assert.equal(await recovery.request(email),true)
  assert.ok(saved===app.storage.get('test.login-code-verifier'))
  assert.equal(await recovery.verify(email,code),true)
  assert.equal((await app.regular.getSession()).data.session,null)
  assert.equal(await recovery.save(password),'SAVED')
  assert.ok(saved===app.storage.get('test.login-code-verifier'))
  assert.equal(await recovery.save(password),'RESTART')
  assert.deepEqual(app.calls,['signup','recover','verify','user','logout:global'])
})

test('after a restart a previously received code can be used without sending another email',async()=>{
  const app=fixture({recover:'offline'})
  const first=app.start()
  assert.equal(await first.request(email),false)
  first.cancel()
  const resumed=app.start()
  assert.equal(await resumed.save(password),'RESTART')
  assert.equal(await resumed.verify(email,code),true)
  assert.equal(await resumed.save(password),'SAVED')
  assert.deepEqual(app.calls,['recover','verify','user','logout:global'])
  assert.equal(app.storage.size,0)
})

test('an unknown password outcome or expired session cannot repeat a write',async()=>{
  for(const update of ['offline','expired'] as const) {
    const app=fixture({update})
    const recovery=app.start()
    assert.equal(await recovery.verify(email,code),true)
    const attempt=recovery.save(password)
    assert.equal(await recovery.save(password),'RESTART')
    assert.equal(await attempt,update==='offline'?'UNKNOWN':'RESTART')
    assert.equal(await recovery.save(password),'RESTART')
    assert.equal(app.calls.filter(call=>call==='user').length,1)
    assert.equal((await app.regular.getSession()).data.session,null)
  }
})

test('a rejected password can be changed, later sign-out failure cannot undo confirmed success',async()=>{
  const options:{update?:Mode;logout?:Mode}={update:'same',logout:'offline'}
  const app=fixture(options)
  const recovery=app.start()
  await recovery.verify(email,code)
  await assert.rejects(recovery.save(password),{code:'same_password'})
  options.update=undefined
  assert.equal(await recovery.save('a different input'),'CHECK_SESSIONS')
  assert.equal(await recovery.save(password),'RESTART')
  assert.deepEqual(app.calls,['verify','user','user','logout:global'])
})

test('a response after leaving recovery or for another address cannot authorize an update',async()=>{
  for (const mismatch of [true,false]) {
    let release!:()=>void
    const app=fixture({mismatch,delay:new Promise<void>(resolve=>{release=resolve})})
    const recovery=app.start()
    const result=recovery.verify(email,code)
    if (!mismatch) recovery.cancel()
    release()
    assert.equal(await result,false)
    assert.equal(await recovery.save(password),'RESTART')
    assert.ok(!app.calls.includes('user'))
  }
})

test('local and global SDK sign-out do not have the same effect on offline device storage',async()=>{
  for (const scope of ['global','local'] as const) {
    const app=fixture({logout:'offline'})
    await app.regular.verifyOtp({email,token:code,type:'signup'})
    assert.ok((await app.regular.getSession()).data.session)
    const result=await app.regular.signOut({scope})
    assert.ok(result.error)
    assert.equal(!!(await app.regular.getSession()).data.session,scope==='global')
  }
})
