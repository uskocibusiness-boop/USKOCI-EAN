import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {runInNewContext} from 'node:vm'
import ts from 'typescript'
import * as interview from '../../supabase/functions/_shared/interview/index.ts'
import * as services from '../../supabase/functions/_shared/interview/services.ts'
import * as response from '../../supabase/functions/_shared/interview/response.ts'
import * as transport from '../../supabase/functions/_shared/interview/transport.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope,usage} from './dialogue.mts'

// Exercise the actual handler and model pipeline without a Deno server, database or network.
const source=ts.transpileModule(readFileSync(new URL('../../supabase/functions/interview/index.ts',import.meta.url),'utf8'),{
  compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
}).outputText
class Fault extends Error {}

async function execute(send:typeof fetch,lostReceipt=false) {
  const steps:string[]=[],logs:unknown[]=[]
  let failArgs:Record<string,unknown>|undefined
  let handle!:()=>Promise<unknown>
  const modules:Record<string,unknown>={
    '../_shared/edge.ts':{
      inputObject:async()=>({role:'NEED',version:0,text:'synthetic input',requestId:'request',draftId:'draft'}),
      uuidPattern:/^(request|draft)$/,verifiedSession:async()=>({}),
      json:(value:unknown)=>value,PublicFault:Fault,failure:(error:Fault)=>({error:error.message}),
      privilegedRpc:async (_name:string,{step,args}:{step:string;args:Record<string,unknown>})=>{
        steps.push(step)
        if (step==='begin') return {...base,state:'ACQUIRED',history:[]}
        if (step==='reserve') {assert.ok(Number(args.reserve)>0);return {allowed:true}}
        if (step==='fail') {
          failArgs=args
          if (lostReceipt) throw Error('offline')
          return {state:'FAILED'}
        }
        throw Error('unexpected operation')
      },
    },
    '../_shared/interview/index.ts':interview,'../_shared/interview/services.ts':services,
    '../_shared/interview/response.ts':response,'../_shared/interview/transport.ts':transport,
    '../_shared/places/geo.ts':{},'../_shared/places/geo-provider.ts':{},
    '../_shared/media/private-jpeg.ts':{photoId:()=>false},
  }
  const config:Record<string,string>={SUPABASE_URL:'https://fixture.supabase.co',GEMINI_API_KEY:'fixture',
    USKOCI_INTERVIEW_MODEL:'gemini-fixture'}
  runInNewContext(source,{exports:{},require:(id:string)=>modules[id],Error,fetch:send,performance,
    console:{warn:(value:string)=>logs.push(JSON.parse(value))},
    Deno:{env:{get:(key:string)=>config[key]},serve:(fn:typeof handle)=>{handle=fn}},
  })
  const result=await handle()
  assert.deepEqual(steps,['begin','reserve','fail'])
  return {result:JSON.parse(JSON.stringify(result)),logs,failArgs:JSON.parse(JSON.stringify(failArgs))}
}

for (const phase of ['headers','body'] as const) {
  test('only the generation deadline while waiting for '+phase+' reports MODEL_TIMEOUT',async t=>{
    const deadline=new AbortController()
    t.mock.method(AbortSignal,'timeout',(ms:number)=>{assert.equal(ms,23_000);return deadline.signal})
    let calls=0
    const {result,logs,failArgs}=await execute(async (_url,init)=>{
      calls++
      assert.equal(init?.signal,deadline.signal)
      const stall=()=>{deadline.abort();return new Promise<never>(()=>{})}
      if (phase==='headers') return stall()
      return Object.assign(new Response(),{json:stall})
    })
    assert.equal(calls,1)
    assert.deepEqual(result,{id:'draft',state:'FAILED',code:'MODEL_TIMEOUT',section:phase})
    assert.deepEqual(logs,[{event:'interview_failed',code:'MODEL_TIMEOUT',section:phase,metered:false}])
    assert.deepEqual(failArgs,{requestId:'request',draftId:'draft',includeDraft:true})
  })
}

test('a late response is released and a timeout cannot spend the reservation twice',async t=>{
  const deadline=new AbortController()
  t.mock.method(AbortSignal,'timeout',()=>deadline.signal)
  let paid=0,requests=0,cancelled=false
  const send=transport.modelTransport('fixture','gemini-fixture',async()=>{paid++;return true},async()=>{
    requests++
    deadline.abort()
    return new Response(new ReadableStream({cancel(){cancelled=true}}))
  })!
  const request=modelRequest(base).request
  await assert.rejects(send(request),transport.ModelTimeout)
  await assert.rejects(send(request),/ALREADY_SENT/)
  assert.deepEqual({paid,requests,cancelled},{paid:1,requests:1,cancelled:true})
})

test('no final timeout receipt is issued if fail could not be confirmed',async t=>{
  const deadline=new AbortController()
  t.mock.method(AbortSignal,'timeout',()=>deadline.signal)
  const {result}=await execute(async()=>{deadline.abort(); throw Error('untrusted')},true)
  assert.deepEqual(result,{error:'INTERVIEW_INTERRUPTED'})
})

test('a provider HTTP 504 is not the local 23 second deadline and never logs its body',async t=>{
  const logs:string[]=[]
  t.mock.method(console,'warn',(value:string)=>logs.push(value))
  const failure=await execute(async()=>new Response('synthetic details',{status:504}))
  assert.deepEqual(failure.result,{id:'draft',state:'FAILED',code:'MODEL_UNAVAILABLE'})
  assert.deepEqual(logs,[JSON.stringify({event:'model_http',status:504})])
})

test('external cancellation, provider exceptions and metered invalid content are not model deadlines',async()=>{
  const external=new AbortController()
  const cancel=new DOMException('cancel','TimeoutError')
  await assert.rejects(transport.sendToModel('fixture','gemini-fixture','{}',async()=>{
    external.abort(cancel)
    throw Error('untrusted')
  },external.signal),error=>error===cancel)
  const other=await execute(async()=>{throw new DOMException('MODEL_TIMEOUT','TimeoutError')})
  assert.deepEqual(other.result,{id:'draft',state:'FAILED',code:'INTERRUPTED'})
  const invalid=await execute(async()=>Response.json(envelope({},'MAX_TOKENS')))
  assert.equal(invalid.result.code,'INCOMPLETE_RESPONSE')
  assert.deepEqual(invalid.failArgs.usage,usage)
  assert.deepEqual(invalid.logs,[{event:'interview_failed',code:'INCOMPLETE_RESPONSE',metered:true}])
})

test('a refused public field counts the rule without exposing model text in logs or receipts',async()=>{
  for (const [reason,description,contact] of [
    ['CONTACT','Javite se na IG probni_nalog','REQUEST'],
    ['CONTACT','Instagram: demo_ime7','ALIAS'],
    ['CONTACT','Za Instagram, posetite @probni_nalog.','LINK'],
    ['PRIVATE_ADDRESS','Bulevar Izmišljeni 71'],
    ['PRIVATE_DATA','Matični broj'],
  ]) {
    const result=await execute(async()=>Response.json(envelope({
      status:'ASK',intent:'REQUEST',reply:'Pitanje za razgovor.',description,
    })))
    assert.deepEqual(result.logs,[{
      event:'interview_failed',code:'INVALID_MODEL_RESPONSE',section:'privateDescription',reason,...(contact && {contact}),metered:true,
    }])
    assert.deepEqual(result.result,{id:'draft',state:'FAILED',code:'INVALID_MODEL_RESPONSE',section:'privateDescription'})
    assert.deepEqual(result.failArgs.usage,usage)
    assert.equal(JSON.stringify(result.failArgs).includes(description),false)
  }
})
