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
