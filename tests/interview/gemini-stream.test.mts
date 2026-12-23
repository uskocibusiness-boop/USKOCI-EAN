import assert from 'node:assert/strict'
import test from 'node:test'
import { metering, runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { modelTransport, ModelTimeout, sendToModel } from '../../supabase/functions/_shared/interview/transport.ts'
import { responsePayload } from '../../supabase/functions/_shared/moderation/provider.ts'
import { base, envelope, usage } from './dialogue.mts'

const headers={'Content-Type':'text/event-stream; charset=utf-8'}
const encode=(s:string)=>new TextEncoder().encode(s)
const event=(v:unknown)=>'data: '+JSON.stringify(v)+'\n\n'
const frame=(text:string,finishReason?:string)=>({
  candidates:[{index:0,content:{role:'model',parts:[{text}]},finishReason}],
})
const finalUsage={...usage,cachedContentTokenCount:4096}
const final={...frame('','STOP'),usageMetadata:finalUsage}
const wire=(body:string)=>new Response(body,{headers})
const run=(response:Response,onText:(text:string)=>void=()=>{},signal?:AbortSignal)=>
  sendToModel('fixture','gemini-fixture','{}',async()=>response,signal,23_000,onText)
const answer={intent:'TALK',reply:'Zdravo, možete li da opišete šta Vam treba?',status:'ASK'}

test('only an explicit listener selects SSE, with the original request and a single reservation',async()=>{
  const plain=envelope(answer)
  const regular=await sendToModel('fixture','gemini-fixture','{}',async(url,init)=>{
    assert.ok(String(url).endsWith(':generateContent'))
    assert.equal(new Headers(init?.headers).has('Accept'),false)
    return Response.json(plain)
  })
  assert.deepEqual(regular,plain)
  let charges=0,posts=0
  const pieces:string[]=[]
  const request=modelRequest(base).request
  const generate=modelTransport('fixture','gemini-fixture',async()=>{charges++;return true},async(url,init)=>{
    posts++
    assert.ok(String(url).endsWith(':streamGenerateContent?alt=sse'))
    assert.equal(new Headers(init?.headers).get('Accept'),'text/event-stream')
    assert.equal(init?.body,JSON.stringify(request))
    assert.equal(init?.redirect,'error')
    return wire(event(frame('{"intent":'))+event({...frame(JSON.stringify(answer).slice(10),'STOP'),usageMetadata:finalUsage}))
  },[],()=>20_000,s=>pieces.push(s))!
  const result=await runInterview(base,generate)
  assert.equal(result.reply,answer.reply)
  assert.deepEqual(result.usage,finalUsage)
  assert.deepEqual(pieces,['{"intent":',JSON.stringify(answer)])
  await assert.rejects(generate(request),/ALREADY_SENT/)
  assert.deepEqual([charges,posts],[1,1])
})

test('arbitrary byte splits, CRLF, comments, multiline data, thoughts and Unicode yield only accumulated text',async()=>{
  const prefix='{"reply":"Љиљана 👋 '
  const body='\uFEFF: hello\r\nevent: message\r\ndata: {"modelVersion":"gemini-fixture",\r\n'+
    'data:"candidates":[{"index":0,"content":{"parts":[{"thought":true,"text":"omitted"}]}}]}\r\n\r\n'+
    event(frame(prefix)).replaceAll('\n','\r')+
    event(frame('\ud83d'))+
    event({candidates:[{content:{parts:[{text:'\udc4b'},{thought:true,text:'omitted'},{text:' čaša'}]}}]})+
    event(frame('"}'))+
    event({candidates:[{finishReason:'STOP',content:{role:'model'}}]})+
    event({usageMetadata:finalUsage}).trimEnd()
  const bytes=encode(body)
  let position=0
  const stream=new ReadableStream<Uint8Array>({pull(c){
    if (position===bytes.length) return c.close()
    c.enqueue(bytes.subarray(position,++position))
  }})
  const seen:string[]=[]
  const raw=await run(new Response(stream,{headers}),s=>seen.push(s))
  const wanted=prefix+'👋 čaša'
  assert.deepEqual(seen,[prefix,wanted,wanted+'"}'])
  assert.deepEqual(raw,{modelVersion:'gemini-fixture',usageMetadata:finalUsage,candidates:[
    {finishReason:'STOP',content:{role:'model',parts:[{text:wanted+'"}'}]}},
  ]})
  assert.deepEqual(responsePayload(raw),{reply:'Љиљана 👋 👋 čaša'})
  assert.deepEqual(metering(raw),finalUsage)
  assert.equal(stream.locked,false)
})

test('the callback sees a completed event before the next read and cannot lose the final charge by throwing',async()=>{
  let finish!:()=>void
  const seen:string[]=[]
  const stream=new ReadableStream<Uint8Array>({start(c){
    c.enqueue(encode(event(frame('{"a":'))))
    finish=()=>{c.enqueue(encode(event(frame('1}'))+event(final)));c.close()}
  }})
  function consume(text:string){
    seen.push(text)
    finish()
    throw Error('synthetic preview failure')
  }
  const raw=await run(new Response(stream,{headers}),consume)
  assert.deepEqual(seen,['{"a":'])
  assert.deepEqual(responsePayload(raw),{a:1})
  assert.deepEqual(metering(raw),finalUsage)
})

test('a prompt block, safety rating or provider stop is never previewed or cleared by later metadata',async()=>{
  const blocked={candidates:[{content:{parts:[{text:'hidden'}]},safetyRatings:[{blocked:true}]}]}
  for(const data of [
    event({promptFeedback:{blockReason:'SAFETY'},usageMetadata:usage}),
    event(blocked)+event(final),
    event(frame(JSON.stringify({intent:'TALK',status:'ASK',reply:'hidden'})))+
      event({...frame('','SAFETY'),usageMetadata:usage}),
    ...['SAFETY','BLOCKLIST','PROHIBITED_CONTENT','SPII'].map(reason=>event({...frame('hidden',reason),usageMetadata:usage})),
  ]){
    const seen:string[]=[]
    const raw=await run(wire(data),s=>seen.push(s))
    assert.deepEqual(seen,[])
    assert.deepEqual(responsePayload(raw),{decision:'REVIEW'})
    assert.equal(metering(raw).totalTokenCount,usage.totalTokenCount)
    assert.ok(!JSON.stringify(raw).includes('hidden'))
  }
})

test('a late safety stop cannot finish a draft or trigger another generation even after partial text',async()=>{
  const seen:string[]=[]
  let sends=0, corrections=0, metered=0
  const generate=modelTransport('fixture','gemini-fixture',async()=>true,async()=>{
    sends++
    return wire(event(frame('{"intent":'))+event({...frame('hidden','SAFETY'),usageMetadata:finalUsage}))
  },[],undefined,s=>seen.push(s))!
  await assert.rejects(runInterview(base,generate,u=>{metered=u.totalTokenCount},undefined,
    ()=>{corrections++;return generate}),/CONTENT_REVIEW/)
  assert.deepEqual({seen,sends,corrections,metered},{seen:['{"intent":'],sends:1,corrections:0,metered:usage.totalTokenCount})
})

test('only terminal counters or a subsequent trailer are authoritative, including a metered limit',async()=>{
  const partial={...frame('{"a":'),usageMetadata:usage}
  const noCount=await run(wire(event(partial)+event(frame('2}','STOP'))))
  assert.throws(()=>metering(noCount),/MISSING_USAGE/)
  const replaced=await run(wire(event(partial)+event(final)+event({candidates:[],usageMetadata:null})))
  assert.throws(()=>metering(replaced),/MISSING_USAGE/)
  const limit=await run(wire(event(partial)+event({...frame('2','MAX_TOKENS'),usageMetadata:finalUsage})))
  assert.deepEqual(metering(limit),finalUsage)
  assert.equal((limit as {candidates:{finishReason:string}[]}).candidates[0]?.finishReason,'MAX_TOKENS')
  assert.throws(()=>responsePayload(limit),/INCOMPLETE_RESPONSE/)
})

test('interrupted or ambiguous responses, malformed encodings and excessive bodies fail closed',async()=>{
  for(const input of [
    '',event(frame('{}')),event({error:{message:'hidden'}}),'data: {"hidden"\n\n',
    event({candidates:[{},{}]}),event({candidates:[{index:1}]}),event({unknown:true})+event(final),
    event({candidates:[{content:{parts:[{functionCall:{}}]}}]}),
    event({candidates:[{content:{parts:[{text:'hidden',thought:'true'}]}}]}),
    event(final)+event(frame('extra')),event(final)+event(final),
    event(frame('\ud83d','STOP')),event(frame('x'.repeat(16_384),'STOP')),
    event({padding:'x'.repeat(131_072)}),':'.padEnd(1024,'x').concat('\n').repeat(513),
  ])await assert.rejects(run(wire(input)),{message:'INCOMPLETE_RESPONSE'})
  await assert.rejects(run(new Response(Uint8Array.of(0xc3,0x28),{headers})),{message:'INCOMPLETE_RESPONSE'})
  const broken=new ReadableStream<Uint8Array>({pull(c){c.error(Error('hidden'))}})
  await assert.rejects(run(new Response(broken,{headers})),{message:'INCOMPLETE_RESPONSE'})
})

test('HTTP and MIME errors never retry and never log provider text',async t=>{
  const logs:string[]=[]
  t.mock.method(console,'warn',(s:string)=>logs.push(s))
  let sends=0
  for(const response of [new Response('hidden',{status:504}),Response.json({error:'hidden'}),new Response('hidden',{headers,status:206})]){
    await assert.rejects(sendToModel('fixture','gemini-fixture','{}',async()=>{
      sends++;return response
    },undefined,23_000,()=>{}),/MODEL_UNAVAILABLE/)
  }
  assert.equal(sends,3)
  assert.deepEqual(logs,[JSON.stringify({event:'model_http',status:504})])
})

test('abort on a partial event releases a stalled reader and separates deadline from an external stop',async t=>{
  let deadline=new AbortController()
  t.mock.method(AbortSignal,'timeout',(ms:number)=>{assert.equal(ms,23_000);return deadline.signal})
  for(const external of [true,false]){
    deadline=new AbortController()
    const controller=new AbortController()
    const reason=Error('stopped')
    let cancelled=0
    const stream=new ReadableStream<Uint8Array>({
      start(c){c.enqueue(encode(event(frame('{"a":'))+event(final)))},
      cancel(){cancelled++},
    })
    const seen:string[]=[]
    await assert.rejects(run(new Response(stream,{headers}),s=>{
      seen.push(s)
      if(external)controller.abort(reason)
      else deadline.abort()
    },controller.signal),err=>external?err===reason:err instanceof ModelTimeout && err.section==='body')
    assert.deepEqual(seen,['{"a":'])
    assert.equal(cancelled,1)
  }
})

test('one deadline spans headers and a reader stalled before its first event, without waiting for cleanup',async t=>{
  const clock=new AbortController()
  t.mock.method(AbortSignal,'timeout',()=>clock.signal)
  let cancelled=false
  const stream=new ReadableStream<Uint8Array>({
    pull(){clock.abort();return new Promise<void>(()=>{})},
    cancel(){cancelled=true;return new Promise<void>(()=>{})},
  },{highWaterMark:0})
  await assert.rejects(run(new Response(stream,{headers})),err=>err instanceof ModelTimeout && err.section==='body')
  assert.equal(cancelled,true)
})
