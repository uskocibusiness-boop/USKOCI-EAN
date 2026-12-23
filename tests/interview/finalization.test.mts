import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {runInNewContext} from 'node:vm'
import ts from 'typescript'
import * as deadline from '../../supabase/functions/_shared/deadline.ts'
import * as interview from '../../supabase/functions/_shared/interview/index.ts'
import * as services from '../../supabase/functions/_shared/interview/services.ts'
import * as response from '../../supabase/functions/_shared/interview/response.ts'
import * as stream from '../../supabase/functions/_shared/interview/reply-stream.ts'
import * as transport from '../../supabase/functions/_shared/interview/transport.ts'
import * as geo from '../../supabase/functions/_shared/places/geo.ts'
import * as provider from '../../supabase/functions/_shared/places/geo-provider.ts'
import {base,envelope,task} from './dialogue.mts'

// Execute the real RPC transport and Edge handler against a closed synthetic wire.
function compile(file:string) {
  return ts.transpileModule(readFileSync(new URL('../../supabase/functions/'+file,import.meta.url),'utf8'),{
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS},
  }).outputText
}
const edge=compile('_shared/edge.ts'), entry=compile('interview/index.ts')
const street='Ulica Izmišljena'
const decision={status:'ASK',reply:'Koliko zidova treba okrečiti?',services:task.services,places:['Novi Sad']}
const lookup={stop:1,phrase:street,ifSeveral:'U kom delu grada se radi?',ifOnMap:'Možete li da potvrdite tačno mesto na mapi?'}
const hit={lat:'45.26',lon:'19.82',display_name:'Ulica Izmišljena, Novi Sad',
  address:{country_code:'rs',city:'Novi Sad',road:street}}
const receipt={id:'draft',state:'DONE',draft:{id:'draft',version:1}}
type Fault = number|'disconnect'|'stale'|'timeout'|'stall'
type Scenario = {live?:boolean;supplement?:string;newTitle?:boolean;correct?:boolean|'mapQuestion';phases?:boolean;failures?:Fault[]; elapsed?:number; map?:'BEGIN'|'RESOLVE'|'ok'; fail?:boolean}

async function run({live=false,supplement,newTitle=false,correct=false,phases=false,failures=[],elapsed=0,map,fail=false}:Scenario={}) {
  const steps:string[]=[],timers:number[]=[],commits:string[]=[],logs:string[]=[]
  let now=0,stopped=false
  const clock=new AbortController(), retry=new AbortController()
  const config:Record<string,string>={SUPABASE_URL:'https://fixture.supabase.co',SUPABASE_SERVICE_ROLE_KEY:'fixture',
    GEMINI_API_KEY:'fixture',USKOCI_INTERVIEW_MODEL:'gemini-fixture',USKOCI_GEO:'enabled',LOCATIONIQ_ACCESS_TOKEN:'fixture'}
  const packet={streamReply:live,requestId:'request',draftId:'draft',text:street,role:'NEED',version:0,inlineLookup:!!map,locationAllowed:!!map}
  let handle!:(req:{signal:AbortSignal})=>Promise<Response>
  const stall=(controller:AbortController,init:RequestInit)=>{
    controller.abort()
    stopped=init.signal?.aborted===true
    return new Promise<never>(()=>{})
  }
  const fetch=async (url:URL|string,init:RequestInit)=>{
    if (String(url).endsWith(':streamGenerateContent?alt=sse')) {
      assert.ok(live)
      if(phases) now=1540
      const schema=JSON.parse(String(init.body)).generationConfig.responseJsonSchema
      const order=Object.keys(schema.properties)
      assert.deepEqual(order.slice(-2),['status','reply'])
      for(const field of ['intent','task','map']) assert.ok(order.includes(field))
      steps.push('model')
      const result=envelope({intent:'REQUEST',status:'ASK',map:null,reply:decision.reply,
        ...((correct || newTitle) && {title:':field_token'}),missing:['details']},fail?'SAFETY':'STOP')
      return new Response('data: '+JSON.stringify(result)+'\n\n',{headers:{'Content-Type':'text/event-stream'}})
    }
    if (String(url).endsWith(':generateContent')) {
      if(phases) now=correct===true && !steps.includes('model') ? 2050 : 4400
      steps.push('model')
      if (live && correct===true) {
        const wire=JSON.parse(String(init.body))
        assert.equal(JSON.parse(wire.contents.at(-1).parts[0].text).deliveredQuestion,decision.reply)
        assert.doesNotMatch(init.body as string,/:field_token/)
        assert.ok(!wire.generationConfig.responseJsonSchema.required.includes('reply'))
        return Response.json(envelope({intent:'REQUEST',status:'ASK',title:'Krečenje sobe',...(supplement && {reply:supplement}),missing:['details']}))
      }
      if(correct==='mapQuestion') {
        if(steps.includes('correct')) {
          if(phases) now=6500
          assert.doesNotMatch(String(init.body),/Izmišljena|Novi Sad|inlineData/)
          return Response.json(envelope({reply:lookup.ifOnMap},'STOP',
            {promptTokenCount:125,candidatesTokenCount:25,totalTokenCount:150}))
        }
        const sensitive='Je li to Ulica Izmišljena, stan 27?'
        return Response.json(envelope({...decision,reply:sensitive,lookup:[{...lookup,ifOnMap:sensitive}]}))
      }
      if(correct && !steps.includes('correct')) return Response.json(envelope({...decision,reply:''}))
      if (fail) return Response.json(envelope({},'MAX_TOKENS'))
      return Response.json(envelope({...decision,...(map && {lookup:[lookup]})}))
    }
    if (init.method==='GET') {
      if(phases) now=5200
      steps.push('location')
      return Response.json([hit])
    }
    const wire=String(init.body)
    const {step}=JSON.parse(wire)
    steps.push(step)
    switch (step) {
      case 'begin':return Response.json({...base,text:street,state:'ACQUIRED',history:[],
        ...(live && correct===true && {facts:{services:[],title:'Raniji naslov'}})})
      case 'reserve':if(phases) now=250;return Response.json({allowed:true})
      case 'correct':if(phases) now=correct==='mapQuestion'?5420:2280;return Response.json({allowed:true})
      case 'BEGIN':return map==='BEGIN'?stall(clock,init):Response.json({market:'RS',language:'sr-Latn'})
      case 'RESOLVE':return map==='RESOLVE'?Object.assign(new Response(),{json:()=>stall(clock,init)}):
        Response.json({resolutionId:'11111111-2222-4333-8444-555555555555',placeId:'gn:3194360'})
      case 'fail':return Response.json({state:'FAILED',draft:{id:'draft',version:0},extra:'hidden'})
      case 'finish':{
        const failure=failures[commits.length]
        commits.push(wire)
        now=elapsed
        if (failure==='disconnect') throw new TypeError('connection reset')
        if (failure==='timeout') throw new DOMException('timeout','TimeoutError')
        if (failure==='stall') return stall(retry,init)
        if (failure==='stale') return Response.json({code:'P0001',message:'STALE'},{status:409})
        if (failure) return Response.json({message:'hidden'},{status:failure})
        return Response.json(receipt)
      }
      default:throw Error('unexpected RPC')
    }
  }
  const shared:Record<string,unknown>={}
  const modules:Record<string,unknown>={
    './deadline.ts':deadline,'./body.ts':{},'../_shared/edge.ts':shared,
    '../_shared/interview/reply-stream.ts':stream,
    '../_shared/interview/index.ts':interview,'../_shared/interview/services.ts':services,
    '../_shared/interview/response.ts':response,'../_shared/interview/transport.ts':transport,
    '../_shared/places/geo.ts':geo,'../_shared/places/geo-provider.ts':provider,
    '../_shared/media/private-jpeg.ts':{photoId:()=>false},
  }
  const runtime={fetch,Response,Error,TypeError,require:(name:string)=>modules[name],
    AbortSignal:{any:(signals:AbortSignal[])=>AbortSignal.any(signals),timeout:(ms:number)=>{
      timers.push(ms)
      return ms===4000?clock.signal:retry.signal
    }},
    console:{info:(line:string)=>logs.push(line),warn:(line:string)=>logs.push(line)},performance:{now:()=>now},
    Deno:{env:{get:(key:string)=>config[key]},serve:(fn:typeof handle)=>{handle=fn}},
  }
  runInNewContext(edge,{...runtime,exports:shared})
  Object.assign(shared,{inputObject:async()=>packet,uuidPattern:/^(request|draft)$/,
    verifiedSession:async()=>({actor:'owner',session_key:'session'})})
  runInNewContext(entry,{...runtime,exports:{}})
  const result=await handle({signal:new AbortController().signal})
  const body=live ? (await result.text()).trim().split('\n').map(line=>JSON.parse(line)) : await result.json()
  assert.equal(steps.filter(s=>s==='model').length,correct?2:1)
  assert.equal(steps.filter(s=>s==='reserve').length,1)
  assert.doesNotMatch(JSON.stringify({body,logs}),/hidden|fixture|session|Izmišljena|connection reset/)
  return {body,status:result.status,steps,timers,commits,stopped,logs}
}

test('only a slow completed turn records phase durations without any data from the turn',async()=>{
  const slow=await run({elapsed:5410,map:'ok',phases:true})
  assert.deepEqual(slow.body,receipt)
  assert.deepEqual(slow.logs.map(row=>JSON.parse(row)),[
    {event:'interview_slow',setupMs:250,generateMs:4150,decodeMs:0,mapMs:800,writeMs:210},
  ])
  assert.deepEqual((await run({elapsed:4999})).logs,[])
  assert.deepEqual((await run({failures:[400],elapsed:6000})).logs,[])
})

test('only a transient final write retries once, byte-for-byte under the original identity',async()=>{
  for (const problem of ['disconnect','timeout',408,502,503,504] as const) {
    const out=await run({failures:[problem]})
    assert.deepEqual(out.steps,['begin','reserve','model','finish','finish'])
    assert.equal(out.commits[0],out.commits[1])
    assert.deepEqual(out.body,receipt)
    assert.deepEqual(out.timers,[2500])
  }
  for (const problem of ['stale',400,401,403,409,429,500] as const) {
    const out=await run({failures:[problem]})
    assert.deepEqual(out.steps,['begin','reserve','model','finish'])
    assert.equal(out.status,problem==='stale'?409:503)
  }
})

test('a second failure remains uncertain, spends only time left and never fails the paid turn',async()=>{
  for (const next of ['stale',503,'stall'] as const) {
    const out=await run({failures:[503,next],elapsed:47_300})
    assert.deepEqual(out.steps,['begin','reserve','model','finish','finish'])
    assert.deepEqual(out.timers,[700])
    assert.equal(out.stopped,next==='stall')
    assert.equal(out.status,503)
    assert.deepEqual(out.body,{error:'INTERVIEW_INTERRUPTED'})
  }
  const late=await run({failures:[503],elapsed:47_501})
  assert.deepEqual(late.steps,['begin','reserve','model','finish'])
  assert.deepEqual(late.timers,[])
  assert.equal(late.status,503)
})

test('the same 4 s map deadline covers RPC headers and bodies, without abandoning the paid turn',async()=>{
  for (const map of ['BEGIN','RESOLVE','ok'] as const) {
    const out=await run({map})
    assert.deepEqual(out.steps,['begin','reserve','model','BEGIN',...(map==='BEGIN'?[]:['location','RESOLVE']),'finish'])
    assert.deepEqual(out.timers,[4000])
    assert.equal(out.stopped,map!=='ok')
    assert.deepEqual(out.body,receipt)
    const {args}=JSON.parse(out.commits[0]!)
    const [suggestion]=args.result.facts.mapRequest.suggestions
    assert.equal(map==='ok'?suggestion.city:suggestion,map==='ok'?'Novi Sad':'unavailable')
    assert.equal(args.result.reply,map==='ok'?lookup.ifOnMap:decision.reply)
  }
})

test('the optional failure draft is forwarded with the safe reason, no extra SQL details',async()=>{
  const out=await run({fail:true})
  assert.deepEqual(out.steps,['begin','reserve','model','fail'])
  assert.deepEqual(out.body,{id:'draft',state:'FAILED',draft:{id:'draft',version:0},code:'INCOMPLETE_RESPONSE'})
})

test('a metered correction separates the initial generation, preparation and new generation from location and commit',async()=>{
  const out=await run({correct:true,phases:true,elapsed:5410,map:'ok'})
  assert.deepEqual(out.steps,['begin','reserve','model','correct','model','BEGIN','location','RESOLVE','finish'])
  assert.deepEqual(out.body,receipt)
  assert.deepEqual(out.logs.map(row=>JSON.parse(row)),[
    {event:'interview_corrected',issue:'INVALID_REPLY',initialMs:1800,prepareMs:230,correctionMs:2120},
    {event:'interview_slow',setupMs:250,generateMs:4150,decodeMs:0,mapMs:800,writeMs:210},
  ])
})

test('a map question corrected after a search counts the map once and keeps all phase durations nonnegative',async()=>{
  const out=await run({correct:'mapQuestion',phases:true,elapsed:6710,map:'ok'})
  assert.deepEqual(out.steps,['begin','reserve','model','BEGIN','location','RESOLVE','correct','model','finish'])
  assert.deepEqual(out.body,receipt)
  const {args}=JSON.parse(out.commits[0]!)
  assert.equal(args.result.reply,lookup.ifOnMap)
  assert.equal(args.result.usage.totalTokenCount,150)
  assert.equal(args.result.facts.mapRequest.suggestions[0].city,'Novi Sad')
  const logs=out.logs.map(row=>JSON.parse(row))
  assert.deepEqual(logs,[
    {event:'interview_corrected',issue:'PRIVATE_REPLY',section:'mapQuestion',initialMs:4150,prepareMs:220,correctionMs:1080},
    {event:'interview_slow',setupMs:250,generateMs:5450,decodeMs:0,mapMs:800,writeMs:210},
  ])
  const slow=logs[1]
  assert.ok(slow && slow.setupMs!==undefined && slow.generateMs!==undefined && slow.decodeMs!==undefined &&
    slow.mapMs!==undefined && slow.writeMs!==undefined)
  const {setupMs,generateMs,decodeMs,mapMs,writeMs}=slow
  assert.equal(setupMs+generateMs+decodeMs+mapMs+writeMs,6710)
})

test('streamed and classic callers use the same reservation, receipt and persistence retry',async()=>{
  const out=await run({live:true,failures:['disconnect']})
  assert.deepEqual(out.steps,['begin','reserve','model','finish','finish'])
  assert.equal(out.commits[0],out.commits[1])
  assert.deepEqual(out.body,[{type:'preview',text:decision.reply},{type:'result',value:receipt}])
  const uncertain=await run({live:true,failures:['disconnect','disconnect']})
  assert.deepEqual(uncertain.body.at(-1),{type:'error',status:503,value:{error:'INTERVIEW_INTERRUPTED'}})
})

test('an empty new public field waits for the next turn without a second generation',async()=>{
  const out=await run({live:true,newTitle:true})
  assert.deepEqual(out.steps,['begin','reserve','model','finish'])
  assert.equal(out.commits.length,1)
  const saved=JSON.parse(out.commits[0]!).args.result
  assert.equal(saved.facts.title,undefined)
  assert.equal(saved.reply,decision.reply)
  assert.deepEqual(out.body,[{type:'preview',text:saved.reply},{type:'result',value:receipt}])
  assert.doesNotMatch(out.commits[0]!,/:field_token/)
})

test('a revision of a saved field keeps the streamed question and commits the corrected data once',async()=>{
  const out=await run({live:true,correct:true})
  assert.deepEqual(out.steps,['begin','reserve','model','correct','model','finish'])
  assert.equal(out.commits.length,1)
  const saved=JSON.parse(out.commits[0]!).args.result
  assert.equal(saved.facts.title,'Krečenje sobe')
  assert.equal(saved.reply,decision.reply)
  assert.deepEqual(out.body,[{type:'preview',text:saved.reply},{type:'result',value:receipt}])
  assert.doesNotMatch(JSON.stringify(out.logs),/zidova|sobe|:field_token/)
})
test('a new Gemini sentence after a streamed question is a continuation with one receipt',async()=>{
  for (const supplement of ['I da li imate boju?',decision.reply,decision.reply+' Imate li boju?']) {
    const out=await run({live:true,correct:true,supplement,phases:true,elapsed:5410})
    assert.equal(out.commits.length,1)
    const saved=JSON.parse(out.commits[0]!).args.result
    assert.equal(saved.reply,supplement.startsWith(decision.reply)?supplement:decision.reply+'\n\n'+supplement)
    assert.equal(out.body[0].text,decision.reply)
    assert.equal(JSON.parse(out.logs.at(-1)!).firstWordMs,1540)
    assert.doesNotMatch(JSON.stringify(out.logs),/zidova|sobe|boju|:field_token/)
  }
})
test('a terminal safety stop cannot become a normal streamed answer or an automatic retry',async()=>{
  const out=await run({live:true,fail:true})
  assert.deepEqual(out.steps,['begin','reserve','model','fail'])
  assert.equal(out.body.length,1)
  assert.equal(out.body[0].value.state,'FAILED')
  assert.doesNotMatch(JSON.stringify(out.body),/zidova/)
})
