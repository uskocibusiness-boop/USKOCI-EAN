import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { requestInterview } from '../../src/data/interview-stream.ts'
import { turnReceipt, type Transport } from '../../src/interview/submit.ts'
import type { Draft, Outcome, PendingTurn } from '../../src/interview/models.ts'
import { fixture as sessionFixture } from './session-fixture.mts'

// Load the real transport and Failure mapping, with no native client or network.
function compile(name:string) {
  return ts.transpileModule(readFileSync(new URL('../../src/data/'+name+'.ts',import.meta.url),'utf8'),{
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
  }).outputText
}
const rpc={} as typeof import('../../src/data/rpc')
runInNewContext(compile('rpc'),{exports:rpc,require:()=>({})})
const edge=compile('edge')
const packet:PendingTurn={draftId:'draft',requestId:'request',version:0,role:'NEED',text:'Proba'}
const draft:Draft={id:packet.draftId,role:packet.role,stage:'ASK',version:1,market:'RS',updatedAt:'',resultId:null,
  baseProfileVersion:null,points:[],pointHints:[],missing:[],mediaIds:[],facts:{services:[]},
  turns:[{requestId:packet.requestId,text:packet.text,state:'DONE',at:'',reply:'Proba',version:0}]}

function fixture(status:number,body?:object) {
  const calls:string[]=[]
  const functions={async invoke(route:string) {
    calls.push(route)
    if (status===200) return {data:body,error:null}
    const context=body ? Response.json(body,{status}) : new Response(null,{status})
    return {data:null,error:{context}}
  }}
  const api={} as typeof import('../../src/data/edge')
  runInNewContext(edge,{exports:api,require:(id:string)=>id==='./rpc'?rpc:{backend:()=>({functions})}})
  const io:Transport={
    failure:(code,uncertain)=>new rpc.Failure(code,uncertain),
    session:async()=>({user:{id:'owner'},access_token:'synthetic'}),
    send:(input,token)=>api.invoke<Outcome>('interview',input,token),
    status:async id=>{calls.push('status:'+id);return {state:'DONE',id:draft.id}},
    get:async id=>{calls.push('get:'+id);return draft},
  }
  return {api,io,calls,submit:()=>turnReceipt(io,'owner',packet,()=>true,'send')}
}

test('an interview gateway timeout or disconnect checks the original receipt without another generation',async()=>{
  for (const status of [408,499,504]) for (const body of [undefined,{error:'TIMEOUT'}]) {
    const {submit,calls}=fixture(status,body)
    assert.deepEqual(await submit(),{state:'DONE',draft})
    assert.deepEqual(calls,['interview','status:request','get:draft'])
  }
  const offline=fixture(408)
  offline.io.status=async id=>{offline.calls.push('status:'+id);throw new rpc.Failure('NETWORK',true)}
  await assert.rejects(offline.submit(),{code:'NETWORK',uncertain:true})
  assert.deepEqual(offline.calls,['interview','status:request'])
})

test('known interview rejections and final provider failures do not consult the status endpoint',async()=>{
  for (const [status,code] of [[400,'INVALID_INPUT'],[401,'SESSION_EXPIRED'],[409,'STALE'],[429,'TOO_FAST']] as const) {
    const {submit,calls}=fixture(status,{error:code})
    const result=await submit()
    assert.equal(result.state,'REJECTED')
    assert.equal(result.error.code,code)
    assert.equal(result.error.uncertain,false)
    assert.deepEqual(calls,['interview'])
  }
  for (const code of ['MODEL_TIMEOUT','INVALID_MODEL_RESPONSE']) {
    const failed:Draft={...draft,version:0,turns:[{...draft.turns[0],state:'FAILED',reply:null}]}
    const {submit,calls}=fixture(200,{id:draft.id,state:'FAILED',draft:failed,code})
    assert.deepEqual(await submit(),{state:'FAILED',draft:failed,code})
    assert.deepEqual(calls,['interview'])
  }
})

test('a gateway 429 without a usable code asks to wait, while explicit interview errors keep their meaning',async()=>{
  for (const body of [undefined,{}, {error:'proxy: too many requests'}]) {
    const {submit,calls}=fixture(429,body)
    const result=await submit()
    assert.equal(result.state,'REJECTED')
    assert.equal(result.error.code,'TOO_FAST')
    assert.equal(result.error.uncertain,false)
    assert.deepEqual(calls,['interview'])
  }
  const precise=await fixture(429,{error:'MODEL_BUDGET'}).submit()
  assert.equal(precise.state,'REJECTED')
  assert.equal(precise.error.code,'MODEL_BUDGET')
})

test('an empty 429 on the streaming replay keeps the first request until its receipt arrives',async()=>{
  const app=sessionFixture(),page=await app.open()
  const api={} as typeof import('../../src/data/edge')
  const imports:Record<string,unknown>={
    './rpc':rpc,'./client':{build:{url:'https://fixture.invalid',publishableKey:'fixture'}},
    './interview-stream.ts':{requestInterview},
    'expo/fetch':{async fetch(_url:string,init:{body:string}){
      app.sent.push(JSON.parse(init.body))
      return new Response(null,{status:app.sent.length===1?408:429})
    }},
  }
  runInNewContext(edge,{exports:api,require:(name:string)=>imports[name]})
  app.io.send=api.interview
  try {
    await page.send('Dopuna')
    assert.equal(page.snapshot().unreceived,true)
    await page.retry()
    const first=app.sent[0]!,pending=page.snapshot().pending
    assert.equal(pending?.kind,'interview')
    assert.equal(pending.packet.requestId,first.requestId)
    assert.equal((page.snapshot().issue as {code:string}).code,'TOO_FAST')
    assert.equal(page.snapshot().text,'')
    app.record(first)
    await page.checkAgain()
    assert.deepEqual(app.sent.map(p=>p.requestId),[first.requestId,first.requestId])
    assert.deepEqual(app.statuses,Array(3).fill(first.requestId))
    assert.equal(page.snapshot().draft?.turns.at(-1)?.requestId,first.requestId)
    assert.equal(page.snapshot().pending,undefined)
    assert.equal(await page.book.load(),undefined)
  } finally {page.close()}
})

test('other Edge routes retain their own handling of 408, 429, 499 and transient server responses',async()=>{
  for (const route of ['geo','questions','photo-review'] as const) {
    await assert.rejects(fixture(429).api.invoke(route,{}),{code:'UNAVAILABLE',uncertain:false})
    for (const status of [408,499]) {
      await assert.rejects(fixture(status).api.invoke(route,{}),{code:'UNAVAILABLE',uncertain:false})
      await assert.rejects(fixture(status,{error:'TIMEOUT'}).api.invoke(route,{}),{code:'TIMEOUT',uncertain:false})
    }
    await assert.rejects(fixture(503).api.invoke(route,{}),{code:route==='geo'?'GEO_RETRY':'NETWORK',uncertain:true})
  }
})
