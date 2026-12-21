import assert from 'node:assert/strict'
import test from 'node:test'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { modelTransport, reservationSize, turnCeiling } from '../../supabase/functions/_shared/interview/transport.ts'
import { base,contextOf,envelope } from './dialogue.mts'

test('the current photo-only question reaches the model in one turn, without a synthetic caption', async () => {
  const photos=Array.from({length:6},(_,i)=>({mimeType:'image/jpeg' as const,data:String(i)+'x'.repeat(100_000)}))
  const input={...base,text:'',chatImageCount:photos.length,
    ...{photos:['hidden-path'],mediaIds:['hidden-id'],photoSubjects:[{index:1,subject:'WALL'}],selectedPhotoCount:2}}
  const {request}=modelRequest(input)
  const serialized=JSON.stringify(request)
  const ctx=contextOf(request)
  assert.equal(ctx.text,'')
  assert.doesNotMatch(serialized,/hidden-path|hidden-id|photoSubjects|selectedPhotoCount|Prepoznaj predmet|Ne vidite same/)
  const ceiling=reservationSize(serialized,request.generationConfig.maxOutputTokens,photos.length)
  assert.ok(ceiling<=turnCeiling,'reservation: '+ceiling)
  let calls=0,charged=0
  const reply='Na zidu se vidi tamniji trag. Želite li da se utvrdi uzrok ili da se zid okreči?'
  const service=modelTransport('fixture','gemini-fixture',async (_,amount)=>{
    charged++
    assert.equal(amount,ceiling)
    return true
  },async (_,init)=>{
    calls++
    const sent=JSON.parse(String(init?.body))
    assert.deepEqual(sent.contents,[{role:'user',parts:[
      ...photos.map(inlineData=>({inlineData})),...request.contents[0]!.parts,
    ]}])
    return Response.json(envelope({status:'ASK',reply}))
  },photos)
  assert.ok(service)
  assert.equal((await runInterview(input,service)).reply,reply)
  await assert.rejects(service(request),/ALREADY_SENT/)
  assert.equal(calls,1)
  assert.equal(charged,1)
  assert.equal(JSON.stringify(request),serialized)
  const next=modelRequest({...base,history:[{role:'assistant',text:reply}]}).request
  assert.doesNotMatch(JSON.stringify(next),/inlineData|hidden-id|hidden-path/)
})

test('empty turns, wrong role and invalid attachment counts never reach the provider',async()=>{
  const send=async()=>{throw Error('unexpected AI call')}
  for (const count of [0,-1,7,NaN,1.5]) {
    await assert.rejects(runInterview({...base,text:' ',chatImageCount:count},send),/INVALID_INTERVIEW_CONTEXT/)
  }
  await assert.rejects(runInterview({...base,role:'WORKER',chatImageCount:1},send),/INVALID_INTERVIEW_CONTEXT/)
})

test('six private images and a long message reserve once and share just the stable prefix count',async()=>{
  const images=Array.from({length:6},(_,n)=>({mimeType:'image/jpeg' as const,data:n+'private-image-bytes'}))
  let counts=0,generated=0,reservations=0
  const subjects=['Potrebno mi je da sredim stan. '.repeat(250),'Потребно ми је да средим стан. '.repeat(250)]
  const send=async (url:unknown,init?:RequestInit)=>{
    const data=JSON.parse(String(init?.body))
    if(String(url).endsWith(':countTokens')){
      counts++
      const parts=data.contents[0].parts
      assert.equal(parts.length,1)
      assert.ok(parts[0].text.includes('Krečenje zidova'))
      assert.doesNotMatch(JSON.stringify(data),/private-image-bytes|sredim stan|средим стан/)
      return Response.json({totalTokens:9800})
    }
    generated++
    assert.equal(data.contents[0].parts.length,7)
    assert.ok(subjects.includes(JSON.parse(data.contents[0].parts[6].text).text))
    return Response.json(envelope({status:'ASK',intent:'REQUEST',reply:'Koji deo stana prvo sređujete?'}))
  }
  for (const text of subjects){
    const input={...base,history:[],text,requestId:'synthetic',locationAllowed:true,chatImageCount:6}
    const {request}=modelRequest(input)
    assert.ok(reservationSize(JSON.stringify(request),2304,6)>turnCeiling)
    await runInterview(input,modelTransport('fixture','gemini-long',async (_model,amount)=>{
      reservations++
      assert.ok(amount<=turnCeiling && amount>9800+7200)
      return true
    },send as typeof fetch,images))
  }
  assert.equal(counts,1)
  assert.equal(reservations,2)
  assert.equal(generated,2)
})

test('a true oversize or an invalid token count cannot send images or spend a reservation',async()=>{
  const photos=Array.from({length:6},()=>({mimeType:'image/jpeg' as const,data:'private-bytes'}))
  const {request}=modelRequest({...base,text:'Probni opis. '.repeat(600),chatImageCount:6})
  let attempts=0,paid=0
  for(const count of [null,0,50000]){
    const send=async (url:unknown,init?:RequestInit)=>{
      assert.ok(String(url).endsWith(':countTokens'))
      assert.doesNotMatch(String(init?.body),/private-bytes/)
      attempts++
      return Response.json({totalTokens:count})
    }
    const execute=modelTransport('fixture','gemini-ceiling',async()=>{paid++;return true},send as typeof fetch,photos)!
    await assert.rejects(execute(request),count? /MESSAGE_SIZE/:/MODEL_UNAVAILABLE/)
  }
  assert.equal(paid,0)
  assert.equal(attempts,3)
})

const history=Array.from({length:4},(_,i)=>[
  {role:'user' as const,text:'Опис '+i+' '+('Соба и ходник. '.repeat(15)).trim()},
  {role:'assistant' as const,text:'Питање '+i+' '+('Која боја? '.repeat(10)).trim()},
]).flat()
const photos=Array.from({length:6},(_,i)=>({mimeType:'image/jpeg' as const,data:'image-'+i}))
const current={...base,text:'Потребно кречење и припрема зидова. '.repeat(40).trim(),
  facts:{services:[],description:'Сачуван опис.'},history,requestId:'synthetic',locationAllowed:true,chatImageCount:6}

test('a necessary prefix count preserves all eight recent messages and six images, trimming only to the exact limit',async()=>{
  const make=(keep:number)=>modelRequest({...current,history:history.slice(8-keep)}).request
  const request=make(8), original=JSON.stringify(request)
  const prefix=request.systemInstruction.parts[0]!.text
  const cost=(keep:number)=>reservationSize(JSON.stringify(make(keep)),2304,6)
  assert.ok(cost(0)>turnCeiling)
  assert.deepEqual(contextOf(request).history,history)
  for (const keep of [8,4]) {
    const variable=cost(keep)-Buffer.byteLength(prefix)
    const count=keep===8?9800:turnCeiling-variable
    const calls:string[]=[]
    const execute=modelTransport('fixture','gemini-context-'+keep,async(_,amount)=>{
      assert.equal(amount,variable+count)
      assert.ok(amount<=turnCeiling)
      calls.push('reserve')
      return true
    },async(url,init)=>{
      const wire=JSON.parse(String(init?.body))
      if(String(url).endsWith(':countTokens')) {
        calls.push('count')
        assert.deepEqual(wire,{contents:[{role:'user',parts:[{text:prefix}]}]})
        return Response.json({totalTokens:count})
      }
      calls.push('generate')
      const parts=wire.contents[0].parts
      assert.deepEqual(parts.slice(0,6),photos.map(inlineData=>({inlineData})))
      const context=JSON.parse(parts[6].text)
      assert.deepEqual(context,{...contextOf(request),history:history.slice(8-keep)})
      assert.equal(context.text,current.text)
      assert.equal(context.known.description,current.facts.description)
      return Response.json({})
    },photos)!
    await execute(request)
    await assert.rejects(execute(request),/ALREADY_SENT/)
    assert.deepEqual(calls,['count','reserve','generate'])
    assert.equal(JSON.stringify(request),original)
  }
})

test('if trimming history alone suffices, no prefix request is added',async()=>{
  const input={...base,history,chatImageCount:5}
  const request=modelRequest(input).request
  const saved=contextOf(request).history
  assert.ok(saved.length>0 && saved.length<history.length && saved.length%2===0)
  assert.deepEqual(saved,history.slice(-saved.length))
  const calls:string[]=[]
  await modelTransport('fixture','gemini-no-count',async(_,amount)=>{
    assert.equal(amount,reservationSize(JSON.stringify(request),2304,5))
    calls.push('reserve')
    return true
  },async url=>{
    calls.push(String(url).endsWith(':generateContent')?'generate':'unexpected')
    return Response.json({})
  },photos.slice(0,5))!(request)
  assert.deepEqual(calls,['reserve','generate'])
})

test('a stalled prefix body expires once for all waiters and cannot poison the next turn',async t=>{
  t.mock.timers.enable({apis:['setTimeout']})
  const request=modelRequest(current).request
  let counts=0,charges=0,generated=0,started!:()=>void,signal:AbortSignal|null|undefined
  const reading=new Promise<void>(resolve=>{started=resolve})
  const create=()=>modelTransport('fixture','gemini-paused-prefix',async()=>{charges++;return true},async(url,init)=>{
    if(!String(url).endsWith(':countTokens')){generated++;return Response.json({})}
    if(++counts!==1) return Response.json({totalTokens:9800})
    signal=init?.signal
    return Object.assign(new Response(),{json:()=>{started();return new Promise<never>(()=>{})}})
  },photos)!
  const both=[create()(request),create()(request)].map(p=>assert.rejects(p,/MODEL_UNAVAILABLE/))
  await reading
  t.mock.timers.tick(3999)
  assert.equal(signal?.aborted,false)
  t.mock.timers.tick(1)
  await Promise.all(both)
  assert.equal(signal?.aborted,true)
  assert.deepEqual([counts,charges,generated],[1,0,0])
  await create()(request)
  assert.deepEqual([counts,charges,generated],[2,1,1])
})
