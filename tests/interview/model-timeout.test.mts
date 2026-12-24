import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {runInNewContext} from 'node:vm'
import ts from 'typescript'
import * as interview from '../../supabase/functions/_shared/interview/index.ts'
import * as services from '../../supabase/functions/_shared/interview/services.ts'
import * as response from '../../supabase/functions/_shared/interview/response.ts'
import * as transport from '../../supabase/functions/_shared/interview/transport.ts'
import * as media from '../../supabase/functions/_shared/media/private-jpeg.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,envelope,task,usage} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

// Exercise the actual handler and model pipeline without a Deno server, database or network.
const source=ts.transpileModule(readFileSync(new URL('../../supabase/functions/interview/index.ts',import.meta.url),'utf8'),{
  compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
}).outputText
class Fault extends Error {}

function proposal(init:RequestInit|undefined,fields:object,cost=usage) {
  const schema=JSON.parse(String(init?.body)).generationConfig.responseJsonSchema
  return Response.json(envelope(checkedDecision(schema,fields),'STOP',cost))
}

async function execute(send:typeof fetch,lostReceipt=false,options:{
  correct?:'allow'|'decline'|'lost'
  finish?:boolean
  elapsed?:number
  lookup?:boolean
  failedPhoto?:{mediaId:string;bytes:number;sha256:string}
  mismatch?:boolean
}={}) {
  const steps:string[]=[],logs:unknown[]=[]
  const text=options.lookup?'Treba mi krečenje u Novom Sadu, kod Plavog parka.':base.text
  const mapSteps:{step:string;args:Record<string,unknown>}[]=[]
  let failArgs:Record<string,unknown>|undefined
  let handle!:(request:Request)=>Promise<unknown>
  let corrected:Record<string,unknown>|undefined,finished:Record<string,unknown>|undefined
  let now=0
  const modules:Record<string,unknown>={
    '../_shared/edge.ts':{
      inputObject:async()=>({role:'NEED',version:0,text,requestId:'request',draftId:'draft',
        ...(options.failedPhoto && {chatMediaIds:[options.failedPhoto.mediaId]}),
        ...(options.lookup && {locationAllowed:true,inlineLookup:true})}),
      uuidPattern:/^(request|draft)$/,verifiedSession:async()=>({}),
      json:(value:unknown)=>value,PublicFault:Fault,failure:(error:Fault)=>({error:error.message}),
      privilegedRpc:async (name:string,{step,args}:{step:string;args:Record<string,unknown>})=>{
        if(name==='uskoci_map_answer') {
          mapSteps.push({step,args})
          if(step==='reserve') return {state:'RESERVED',claim:'answer'}
          if(step==='fail') return {state:'FAILED'}
          throw Error('unexpected map operation')
        }
        steps.push(step)
        if (step==='begin') return {...base,state:'ACQUIRED',history:[],text,
          ...(options.failedPhoto && !options.mismatch && {chatFiles:[options.failedPhoto]})}
        if (step==='reserve') {assert.ok(Number(args.reserve)>0);return {allowed:true}}
        if (step==='correct') {
          corrected=args
          if (options.correct==='lost') throw Error('disconnected')
          return {allowed:options.correct==='allow'}
        }
        if (step==='finish') {finished=args;return {id:'draft',state:'DONE'}}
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
    '../_shared/places/geo.ts':{processGeo:async()=>{
      steps.push('search')
      return {candidates:[]}
    }},'../_shared/places/geo-provider.ts':{},
    '../_shared/media/private-jpeg.ts':media,
  }
  const config:Record<string,string>={SUPABASE_URL:'https://fixture.supabase.co',GEMINI_API_KEY:'fixture',
    SUPABASE_SERVICE_ROLE_KEY:'synthetic',USKOCI_INTERVIEW_MODEL:'gemini-fixture'}
  const invoke:typeof fetch=(url,init)=>{
    now=options.elapsed??0
    return send(url,init)
  }
  runInNewContext(source,{exports:{},require:(id:string)=>modules[id],Error,AbortSignal,fetch:invoke,performance:{now:()=>now},
    console:{info:(line:string)=>logs.push(JSON.parse(line)),warn:(value:string)=>logs.push(JSON.parse(value))},
    Deno:{env:{get:(key:string)=>config[key]},serve:(fn:typeof handle)=>{handle=fn}},
  })
  const result=await handle(new Request('https://fixture.invalid'))
  assert.deepEqual(steps,options.failedPhoto ? ['begin','fail'] : ['begin','reserve',...(options.correct?['correct']:[]),...(options.lookup?['search']:[]),
    options.finish?'finish':'fail'])
  const copy=(arg:unknown)=>arg&&JSON.parse(JSON.stringify(arg))
  return {result:copy(result),logs,failArgs:copy(failArgs),corrected:copy(corrected),finished:copy(finished),mapSteps:copy(mapSteps)}
}

test('a private photo read failure reports a safe receipt before any model reservation',async()=>{
  const failedPhoto={mediaId:crypto.randomUUID(),bytes:100,sha256:'0'.repeat(64)}
  for(const mode of ['missing','bucket','unavailable','network','mismatch']) {
    let calls=0
    const {result,logs,failArgs}=await execute(async()=>{
      calls++
      if(mode==='network') throw Error('INVALID_MEDIA')
      if(mode==='unavailable') return new Response(null,{status:503})
      return Response.json({code:mode==='missing'?'NoSuchKey':'NoSuchBucket',detail:'sensitive'},{status:404})
    },false,{failedPhoto,mismatch:mode==='mismatch'})
    const code=mode==='missing'?'INVALID_MEDIA':'INTERRUPTED'
    assert.equal(calls,mode==='mismatch'?0:1)
    assert.deepEqual(result,{id:'draft',state:'FAILED',code})
    assert.deepEqual(logs,[{event:'interview_failed',code,metered:false}])
    assert.deepEqual(failArgs,{requestId:'request',draftId:'draft',includeDraft:true})
  }
})

for (const phase of ['headers','body'] as const) {
  test('only the generation deadline while waiting for '+phase+' reports MODEL_TIMEOUT',async t=>{
    const deadline=new AbortController()
    t.mock.method(AbortSignal,'timeout',(ms:number)=>{assert.equal(ms,34_000);return deadline.signal})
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

for(const phase of ['headers','body'] as const) {
  test('a timeout during map answer '+phase+' never reruns the proposal or reassigns its usage',async t=>{
    const deadlines:number[]=[]
    const brief=new AbortController()
    t.mock.method(AbortSignal,'timeout',(ms:number)=>{
      deadlines.push(ms)
      return ms===12_000?brief.signal:new AbortController().signal
    })
    let calls=0
    const out=await execute(async (_url,init)=>{
      const request=JSON.parse(String(init?.body))
      if (++calls===1) return proposal(init,{
        intent:'REQUEST',status:'ASK',services:task.services.map(s=>({...s,newLevels:[]})),
        reply:{action:'SEARCH',next:'payment',stops:[{city:'Novi Sad',lookup:{phrase:'Plavog parka'}}]},
      })
      assert.deepEqual(JSON.parse(request.contents[0].parts[0].text),{
        language:'sr-Latn',result:'missing',townKnown:true,count:1,stop:1,
      })
      assert.equal(init?.signal,brief.signal)
      const stall=()=>{brief.abort();return new Promise<never>(()=>{})}
      if (phase==='headers') return stall()
      return Object.assign(new Response(),{json:stall})
    },false,{lookup:true})
    assert.deepEqual(deadlines,[34_000,4_000,12_000])
    assert.equal(calls,2)
    assert.equal(out.finished,undefined)
    assert.deepEqual(out.mapSteps.map((s:{step:string})=>s.step),['reserve','fail'])
    assert.deepEqual(out.mapSteps[1].args,{requestId:'request',draftId:'draft',claim:'answer'})
    assert.deepEqual(out.failArgs,{requestId:'request',draftId:'draft',includeDraft:true,usage})
    assert.deepEqual(out.result,{id:'draft',state:'FAILED',code:'MODEL_TIMEOUT',section:phase})
    assert.deepEqual(out.logs,[{event:'interview_failed',code:'MODEL_TIMEOUT',section:phase,metered:true,searched:true}])
  })
}

test('only a confirmed failure extends the compatible SKIP receipt on the wire',async()=>{
  for(const state of ['FAILED','PENDING','SKIP','DONE']) {
    let handle!:(request:Request)=>Promise<unknown>
    const phases:string[]=[]
    const modules:Record<string,unknown>={
      '../_shared/interview/index.ts':interview,
      '../_shared/edge.ts':{
        inputObject:async()=>({operation:'confirmedMap',version:2,requestId:'request',draftId:'draft'}),
        uuidPattern:/^(request|draft)$/,verifiedSession:async()=>({}),json:(value:unknown)=>value,
        privilegedRpc:async(_:string,{step}:{step:string})=>{phases.push(step);return {state}},
      },
    }
    runInNewContext(source,{exports:{},require:(id:string)=>modules[id],performance:{now:()=>0},
      fetch:()=>{throw Error('an existing receipt must never generate a reply')},
      Deno:{serve:(fn:typeof handle)=>{handle=fn}}})
    const value=await handle(new Request('https://fixture.invalid'))
    assert.deepEqual(JSON.parse(JSON.stringify(value)),state==='FAILED'?{state:'SKIP',reason:'FAILED'}:
      {state:state==='DONE'?'CURRENT':'SKIP'})
    assert.deepEqual(phases,['map.begin'])
  }
})

test('after a saved pin a model deadline skips only the follow-up and does not spend a second grant',async t=>{
  const deadline=new AbortController(),logs:string[]=[],requests:string[]=[]
  const operations:{phase:string;args:Record<string,unknown>}[]=[]
  t.mock.method(AbortSignal,'timeout',()=>deadline.signal)
  t.mock.method(console,'warn',(value:string)=>logs.push(value))
  const state=await interview.confirmedMap(async (phase,args)=>{
    operations.push({phase,args})
    if(phase==='map.begin') return {...base,state:'ACQUIRED',turnId:'origin',language:'sr-Latn',
      topic:'time',currency:'RSD',facts:{title:'Krečenje zidova',services:[],locations:['Kikinda']},
      confirmedPlaces:1,confirmedLocalities:['Kikinda'],history:[]}
    if(phase==='map.reserve') return {state:'RESERVED',claim:'grant'}
    if(phase==='map.fail') return {state:'FAILED'}
    throw Error('unexpected operation')
  },reserve=>transport.modelTransport('fixture','gemini-fixture',reserve,async (_url,init)=>{
    requests.push(String(init?.body))
    deadline.abort()
    return new Promise<never>(()=>{})
  }),new interview.InterviewCatalog())
  assert.equal(state,'FAILED')
  assert.deepEqual(operations.map(s=>s.phase),['map.begin','map.reserve','map.fail'])
  assert.deepEqual(operations[2]!.args,{turnId:'origin',claim:'grant'})
  assert.deepEqual(logs,[JSON.stringify({event:'map_followup_failed'})])
  assert.equal(requests.length,1)
  const event=JSON.parse(JSON.parse(requests[0]!).contents.at(-1).parts[0].text)
  assert.equal(event.event,'POINTS_CONFIRMED')
  assert.equal(event.topic,'time')
  assert.equal(event.known.title,'Krečenje zidova')
  assert.equal(event.known.address,'CONFIRMED_PRIVATE')
  assert.equal(event.text,undefined)
  assert.equal(operations[0]!.args.catalogVersion,null)
})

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

test('a provider HTTP 504 is not the local deadline and never logs its body',async t=>{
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

test('diagnosing a truncated output retains only lengths and excludes hidden parts',()=>{
  const text='{"reply":"Nepotpuna poruka'
  const response={candidates:[{finishReason:'MAX_TOKENS',content:{parts:[
    {thought:true,text:'hidden'},{text:text.slice(0,4)},{text:text.slice(4)},
  ]}}]}
  assert.deepEqual(interview.truncationStats(response),{units:text.length,whitespace:1,longest:text.length-1,reply:text.length-1,field:'reply'})
  assert.equal(interview.truncationStats(envelope({reply:'Tekst'})),undefined)
  const broken={candidates:[{finishReason:'MAX_TOKENS',content:{parts:[{text:'{"foo":"'+(' '.repeat(1500))}]}}]}
  assert.deepEqual(interview.truncationStats(broken),{units:1508,whitespace:1500,longest:1501,reply:0,field:'other'})
  const content={parts:[{text:'{"title":"a","description":"kratak tekst bez završetka'}]}
  assert.equal(interview.truncationStats({candidates:[{finishReason:'MAX_TOKENS',content}]})?.field,'description')
})

test('a failed retry reports both failure stages without logging the input or either response',async()=>{
  let calls=0
  const r=await execute(async(_url,init)=>{
    if (++calls===1) return proposal(init,{
      status:'ASK',intent:'REQUEST',reply:'Ne beleži ovo pitanje.',duration:{minutes:2_147_483_648},description:'kontakt@example.org',
    })
    return Response.json(envelope({},'MAX_TOKENS'))
  },false,{correct:'allow'})
  assert.equal(calls,2)
  assert.deepEqual(r.logs,[{event:'interview_failed',code:'INCOMPLETE_RESPONSE',metered:true,
    corrected:true,firstIssue:'INVALID_MODEL_RESPONSE',firstSection:'duration'}])
})

test('wording in a private draft cannot retrigger generation or appear in error logs',async()=>{
  for(const description of ['Javite se na IG probni_nalog','Instagram: demo_ime7','Za Instagram, posetite @probni_nalog.',
    'Bulevar Izmišljeni 71','Matični broj','Usluga traje 15 minuta kod ulaza u salu.']){
    let count=0
    const result=await execute(async(_url,init)=>{
      count++
      return proposal(init,{status:'ASK',intent:'REQUEST',reply:'Koliko ljudi treba?',description})
    },false,{finish:true})
    assert.equal(count,1)
    assert.equal(result.finished.result.facts.description,description)
    assert.equal(JSON.stringify(result.logs).includes(description),false)
  }
})

const rejected={status:'ASK',intent:'REQUEST',title:'stari naslov',reply:'Odbačeni odgovor',description:'Ulica Izmišljena 71',duration:{minutes:2_147_483_648}}
const correctedUsage={...usage,candidatesTokenCount:132,totalTokenCount:7646}
const revised={status:'ASK',intent:'REQUEST',description:'Obrada snimka.',missing:['details'],
  reply:'Koliko ukupno traje snimak?'}

test('an explicit 503 retries the same model input once with one reservation and one saved reply',async t=>{
  const events:unknown[]=[]
  t.mock.method(console,'info',(line:string)=>events.push(JSON.parse(line)))
  const sent:string[]=[]
  const out=await execute(async (_url,init)=>{
    sent.push(String(init?.body))
    return sent.length===1 ? new Response('not logged',{status:503,headers:{'retry-after':'0'}})
      : proposal(init,revised)
  },false,{finish:true})
  assert.equal(sent.length,2)
  assert.equal(sent[0],sent[1])
  assert.equal(out.result.state,'DONE')
  assert.equal(out.finished.result.reply,revised.reply)
  assert.equal(out.corrected,undefined)
  assert.deepEqual(events,[{event:'model_http_retry',status:503,wait:0}])
})

test('a refusal never replays another call in the turn or outlives the shared deadline',async t=>{
  t.mock.method(console,'info',()=>{})
  const request={method:'POST',body:'fixture'}
  for(const [status,after,left,expected] of [
    [503,'0',8000,2],[503,'0',250,1],[503,'30',8000,1],[503,'bad',8000,1],
    [400,'0',8000,1],[403,'0',8000,1],[429,'0',8000,1],[504,'0',8000,1],
  ] as const) {
    let calls=0
    const send=interview.interviewFetch(async()=>{
      calls++
      return new Response(null,{status,headers:{'retry-after':after}})
    },new AbortController().signal,()=>left)
    await send('https://fixture.invalid',request)
    assert.equal(calls,expected)
    await send('https://fixture.invalid',request)
    assert.equal(calls,expected+1)
  }
  let attempts=0
  const caller=new AbortController()
  const send=interview.interviewFetch(async()=>{
    attempts++
    caller.abort()
    return new Response(null,{status:503,headers:{'retry-after':'0'}})
  },caller.signal,()=>8000)
  await send('https://fixture.invalid',request)
  assert.equal(attempts,1)
})

test('only Gemini may revise a rejected decision, against the original state and a distinct grant',async()=>{
  const sent:string[]=[]
  const received=await execute(async (_url,init)=>{
    sent.push(String(init?.body))
    return sent.length===1?proposal(init,rejected):proposal(init,revised,correctedUsage)
  },false,{correct:'allow',finish:true})
  assert.equal(sent.length,2)
  assert.ok(!sent[0]!.includes('INVALID_MODEL_RESPONSE'))
  assert.doesNotMatch(sent[1]!,/Odbačeni odgovor|Izmišljena|stari naslov/)
  const current=(s:string)=>JSON.parse(JSON.parse(s).contents.at(-1).parts.at(-1).text)
  const {correction,...rest}=current(sent[1]!)
  assert.deepEqual(correction,{issue:'INVALID_MODEL_RESPONSE',section:'duration'})
  assert.deepEqual(rest,current(sent[0]!))
  assert.deepEqual(received.corrected.usage,usage)
  assert.ok(received.corrected.reserve>0)
  assert.deepEqual(received.finished.result.usage,correctedUsage)
  assert.equal(received.finished.result.reply,revised.reply)
  assert.equal(received.finished.result.facts.title,undefined)
  assert.doesNotMatch(JSON.stringify(received),/Odbačeni odgovor|Izmišljena|stari naslov/)
})

test('a second unusable answer is final and settles only its own counters',async()=>{
  let calls=0
  const out=await execute(async(_url,init)=>proposal(init,rejected,++calls===1?usage:correctedUsage),
    false,{correct:'allow'})
  assert.equal(calls,2)
  assert.deepEqual(out.corrected.usage,usage)
  assert.deepEqual(out.failArgs.usage,correctedUsage)
  assert.equal(out.result.code,'INVALID_MODEL_RESPONSE')
  assert.doesNotMatch(JSON.stringify(out),/Izmišljena|Odbačeni/)
})

test('reservation refusal or uncertain grant never causes another provider call',async()=>{
  for (const correct of ['decline','lost'] as const) {
    let calls=0
    const out=await execute(async(_url,init)=>{calls++;return proposal(init,rejected)},false,{correct})
    assert.equal(calls,1)
    assert.deepEqual(out.corrected.usage,usage)
    assert.deepEqual(out.failArgs.usage,correct==='decline'?usage:undefined)
  }
})

test('a content stop never triggers a correction, nor does a successful normal turn',async()=>{
  for (const reason of ['SAFETY','BLOCKLIST','SPII','PROHIBITED_CONTENT']) {
    const stopped=await execute(async()=>Response.json(envelope({},reason)))
    assert.equal(stopped.result.code,'CONTENT_REVIEW')
  }
  for (const status of ['BLOCK','REVIEW','ASK']) {
    const out=await execute(async(_url,init)=>proposal(init,{...revised,status}),false,{finish:true})
    assert.equal(out.finished.result.status,status)
    assert.equal(out.finished.result.reply,revised.reply)
  }
})

test('only a slow interview can use spare time before the client request expires',()=>{
  assert.equal(transport.generationWindow(0,true),34_000)
  assert.equal(transport.generationWindow(7500,false),32_000)
  assert.equal(transport.generationWindow(7500,true),28_000)
  assert.equal(transport.generationWindow(50_000,true),0)
})

test('only a metered provider output limit may use the second grant, never the truncated answer',async()=>{
  const exhausted={promptTokenCount:7500,candidatesTokenCount:2289,thoughtsTokenCount:0,totalTokenCount:9789}
  const requests:string[]=[]
  const ok=await execute(async(_url,init)=>{
    requests.push(String(init?.body))
    return requests.length===1?Response.json(envelope(rejected,'MAX_TOKENS',exhausted)):proposal(init,revised,correctedUsage)
  },false,{correct:'allow',finish:true})
  assert.equal(requests.length,2)
  assert.match(requests[1]!,/outputLimit/)
  assert.doesNotMatch(requests[1]!,/Odbačeni odgovor|Izmišljena|stari naslov/)
  assert.deepEqual(ok.corrected.usage,exhausted)
  assert.deepEqual(ok.finished.result.usage,correctedUsage)
  assert.equal(ok.finished.result.reply,revised.reply)
  let calls=0
  const fail=await execute(async()=>{calls++;return Response.json(envelope({},'MAX_TOKENS',exhausted))},
    false,{correct:'allow'})
  assert.equal(calls,2)
  assert.equal(fail.result.code,'INCOMPLETE_RESPONSE')
  assert.deepEqual(fail.failArgs.usage,exhausted)
})
