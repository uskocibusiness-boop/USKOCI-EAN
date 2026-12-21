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
