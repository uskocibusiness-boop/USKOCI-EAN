import test from 'node:test'
import assert from 'node:assert/strict'
import portal from '../../web/rights/worker.mjs'
import { labels,languages } from '../../web/rights/labels.mjs'

const publicOrigin = 'http://127.0.0.1:58231'
const address = 'example@uskoci.test'
const allowed = {limit:()=>({success:true})}
const env = {
  MODE:'local',PORTAL_ORIGIN:publicOrigin,SUPABASE_ORIGIN:'http://127.0.0.1:57521',
  PUBLISHABLE_KEY:'sb_publishable_'+'x'.repeat(32),CONTACT:'support@uskoci.test',
  NOTICES:{ en:{version:'local.1',summary:'Local trial only',path:'/legal/test'} },
  AUTH_LIMIT:allowed,CODE_LIMIT:allowed,
}
const issue = {email:address,language:'en',version:'local.1'}
const bearer = 'Bearer '+['a','b','c'].map(c=>c.repeat(20)).join('.')
const post = (path:string,body:unknown,headers:Record<string,string>={},config:object=env) =>
  portal.fetch(new Request(publicOrigin+'/prava/'+path,{
    method:'POST',headers:{'Content-Type':'application/json',Origin:publicOrigin,...headers},
    body:JSON.stringify(body),
  }),config)
const reply = (status:number,content:unknown) => new Response(JSON.stringify(content),{status})

test('each interface has all labels and its own information language',()=>{
  const all = labels('sr-Latn')
  assert.equal(Object.keys(languages).length,8)
  for(const lang of Object.keys(languages)) {
    const set = labels(lang)
    assert.deepEqual(Object.keys(set),Object.keys(all))
    for(const value of Object.values(set)) assert.ok(typeof value==='string' && value.trim().length)
  }
})

test('origin, limits and notice version must be valid before any email is attempted',async t=>{
  const remote = t.mock.method(globalThis,'fetch',async()=>reply(500,{}))
  assert.equal((await post('code',issue,{Origin:'https://wrong.invalid'})).status,403)
  assert.equal((await post('code',issue,{'Sec-Fetch-Site':'cross-site'})).status,403)
  assert.equal((await post('code',issue,{'Content-Type':'text/plain'})).status,403)
  assert.equal((await post('code',{...issue,version:'stale'})).status,409)
  assert.equal((await post('code',issue,{},{...env,NOTICES:{en:{summary:'Missing review',path:'/legal/test'}}})).status,409)
  assert.equal((await post('code',{...issue,language:'sl'})).status,409)
  assert.equal((await post('code',{...issue,create_user:true})).status,400)
  assert.equal((await post('code',{...issue,email:'x'.repeat(17000)})).status,400)
  assert.equal((await post('code',issue,{},{...env,SUPABASE_ORIGIN:'https://example.invalid'})).status,503)
  assert.equal((await post('code',issue,{},{...env,AUTH_LIMIT:undefined})).status,503)
  assert.equal((await post('code',issue,{},{...env,PUBLISHABLE_KEY:'not-a-public-key'})).status,503)
  assert.equal((await post('rpc',{op:'close'})).status,401)
  assert.equal(remote.mock.callCount(),0)
})

test('mail requests cannot create an account or expose membership, mail errors or throttling',async t=>{
  let attempts = 0
  const remote = t.mock.method(globalThis,'fetch',async ()=>{
    attempts++
    return reply(attempts===1?200:422,{detail:'upstream data'})
  })
  const limited = {limit:()=>({success:false})}
  const results = await Promise.all([post('code',issue),post('code',issue),
    post('code',issue,{},{...env,CODE_LIMIT:limited})])
  for (const result of results) {
    assert.equal(result.status,202)
    assert.deepEqual(await result.json(),{status:'CHECK_EMAIL'})
    assert.ok(result.headers.get('Cache-Control')?.includes('no-store'))
  }
  assert.equal(remote.mock.callCount(),2)
  for(const {arguments:args} of remote.mock.calls) {
    assert.equal(args[0],env.SUPABASE_ORIGIN+'/auth/v1/otp')
    const body = args[1]?.body
    assert.ok(typeof body === 'string')
    assert.deepEqual(JSON.parse(body),{email:address,create_user:false})
  }
})

test('confirmation checks the current session and keeps refresh credentials out of the page',async t=>{
  const remote = t.mock.method(globalThis,'fetch',async (url:string)=>{
    if(url.endsWith('/verify')) return reply(200,{
      user:{email:address},access_token:bearer.slice(7),refresh_token:'must-not-return',extra:'staff',
    })
    return reply(200,{status:'AVAILABLE'})
  })
  const result = await post('verify',{email:address,token:'000000'})
  assert.deepEqual(await result.json(),{token:bearer.slice(7)})
  assert.equal(remote.mock.callCount(),2)
  assert.equal(remote.mock.calls[1].arguments[0],env.SUPABASE_ORIGIN+'/rest/v1/rpc/uskoci_rights')
})

test('portal never forwards other actions or retries a possibly committed closure',async t=>{
  const remote = t.mock.method(globalThis,'fetch',async()=>reply(504,{detail:'internal'}))
  const auth = {Authorization:bearer}
  const payload = {op:'close',body:{confirm:true},request_id:crypto.randomUUID()}
  assert.equal((await post('rpc',{...payload,op:'account.close'},auth)).status,400)
  assert.equal((await post('rpc',{...payload,op:'support.decide'},auth)).status,400)
  const result = await post('rpc',payload,auth)
  assert.equal(result.status,503)
  assert.deepEqual(await result.json(),{code:'UNAVAILABLE'})
  assert.equal(remote.mock.callCount(),1)
})
