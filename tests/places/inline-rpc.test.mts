import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import * as deadline from '../../supabase/functions/_shared/deadline.ts'
import * as geo from '../../supabase/functions/_shared/places/geo.ts'
import {lookupResult,readHistory} from '../../supabase/functions/_shared/interview/index.ts'
import * as provider from '../../supabase/functions/_shared/places/geo-provider.ts'

function compile(path:string) {
  return ts.transpileModule(readFileSync(new URL('../../supabase/functions/'+path,import.meta.url),'utf8'),{
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
  }).outputText
}
const rpc=compile('_shared/edge.ts')
const handler=compile('interview/index.ts')
const hit={lat:45.26,lon:19.82,display_name:'Primer park, Novi Sad',
  address:{country_code:'rs',city:'Novi Sad',leisure:'Primer park'}}
const failure=(message:string,code='P0001')=>Response.json({code,message,hint:null,details:null},{status:400})

// Exercise the real RPC error decoder, geo processor and interview lookup.
// The synthetic turn asks for exactly one lookup. No external I/O.
async function lookup(resolve:Response,search=Response.json([hit]),begin?:Response) {
  const calls:string[]=[]
  let handle!:(req:{signal:AbortSignal})=>Promise<Response>
  const env:Record<string,string>={SUPABASE_URL:'https://fixture.invalid',SUPABASE_SERVICE_ROLE_KEY:'fixture',
    USKOCI_GEO:'enabled',LOCATIONIQ_ACCESS_TOKEN:'synthetic-provider'}
  const sandbox={
    Error,Response,AbortSignal,performance,
    Deno:{env:{get:(name:string)=>env[name]},serve:(fn:typeof handle)=>{handle=fn}},
    fetch:async (url:string|URL,init:RequestInit)=>{
      if (url instanceof URL) {calls.push('search');return search}
      const {step,args}=JSON.parse(String(init.body))
      calls.push(step)
      if (step==='begin') return Response.json({state:'ACQUIRED',history:[]})
      if (step==='BEGIN') return begin??Response.json({market:'RS',language:'sr-Latn'})
      if (step==='RESOLVE') return resolve
      if (step==='finish') return Response.json({state:'DONE',result:args.result})
      throw Error('Unexpected request')
    },
  }
  const edge={}
  runInNewContext(rpc,{...sandbox,exports:edge,require:(name:string)=>name==='./deadline.ts'?deadline:{}})
  const modules:Record<string,unknown>={
    '../_shared/edge.ts':{...edge,verifiedSession:async()=>({}),uuidPattern:/^(request|draft)$/,
      inputObject:async()=>({requestId:'request',draftId:'draft',role:'NEED',version:0,text:'Primer park',
        locationAllowed:true,inlineLookup:true})},
    '../_shared/interview/index.ts':{lookupResult,readHistory,interviewFetch:(send:typeof fetch)=>send,InterviewCatalog:class {bind(){return {}}},
      runInterview:(_input:unknown,_model:unknown,_usage:unknown,find:(query:string)=>Promise<unknown>)=>
        find('Primer park, Novi Sad')},
    '../_shared/interview/transport.ts':{hostedProject:()=>false},
    '../_shared/media/private-jpeg.ts':{photoId:()=>false},
    '../_shared/places/geo.ts':geo,'../_shared/places/geo-provider.ts':provider,
  }
  runInNewContext(handler,{...sandbox,exports:{},require:(name:string)=>modules[name]??{}})
  const answer=await (await handle({signal:new AbortController().signal})).json()
  assert.equal(answer.state,'DONE')
  return {calls,result:answer.result}
}

test('an unresolved point rejected by PostgreSQL is missing, not an outage',async()=>{
  assert.deepEqual(await lookup(failure('GEO_UNRESOLVED')),{
    calls:['begin','BEGIN','search','RESOLVE','finish'],result:'missing',
  })
})

test('the interview treats only validated absence as missing and never retries a refused lookup',async()=>{
  for (const refused of [failure('GEO_UNRESOLVED','PGRST003'),failure('SESSION_EXPIRED'),failure('GEO_UNRESOLVED extra')]) {
    assert.deepEqual(await lookup(refused),{
      calls:['begin','BEGIN','search','RESOLVE','finish'],result:'unavailable',
    })
  }
  for (const code of ['TOO_FAST','RATE_LIMITED']) {
    assert.deepEqual(await lookup(new Response(),new Response(),failure(code)),{
      calls:['begin','BEGIN','finish'],result:'unavailable',
    })
  }
  const calls=['begin','BEGIN','search','finish']
  const absent=Response.json({error:'Unable to geocode'},{status:404})
  assert.deepEqual(await lookup(new Response(),absent),{calls,result:'missing'})
  assert.deepEqual(await lookup(new Response(),new Response(null,{status:429})),{calls,result:'unavailable'})
  assert.deepEqual(await lookup(new Response(),Response.json([hit,{...hit,lon:19.85}])),{calls,result:'several'})
})
