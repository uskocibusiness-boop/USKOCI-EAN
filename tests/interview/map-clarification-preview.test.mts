import assert from 'node:assert/strict'
import test from 'node:test'
import { setImmediate as turn } from 'node:timers/promises'
import { requestInterview } from '../../src/data/interview-stream.ts'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { afterSearch, type MapOutcome } from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import { questionPreview, streamTurn, type QuestionPreview } from '../../supabase/functions/_shared/interview/reply-stream.ts'
import { base, envelope, task } from './dialogue.mts'

const input={...base,requestId:'turn',text:'Izmišljena 22',locationAllowed:true,mapAck:true}
const decision={intent:'REQUEST',status:'ASK',task:{services:task.services},
  reply:{action:'SEARCH',stops:[{city:'Primergrad',lookup:{phrase:input.text}}],next:'time'}}
const answer='Koji je deo grada u pitanju?'

async function search(preview:QuestionPreview,miss:'missing'|'several'|'unavailable') {
  let outcome:MapOutcome|undefined, main=0, follow=0
  const result=await runInterview(input,async()=>{
    main++
    preview(JSON.stringify(decision))
    return envelope(decision)
  },undefined,async()=>miss,undefined,preview.delivered,async (event,detail)=>{
    outcome=event
    return afterSearch(input.language,event,async phase=>{
      if (phase==='reserve') return {state:'RESERVED',claim:'claim'}
      assert.equal(phase,'finish')
      assert.equal(preview.started(),false)
      return {state:'DONE'}
    },reserve=>async body=>{
      follow++
      assert.ok(await reserve('synthetic',1))
      assert.equal(JSON.stringify(body).includes(input.text),false)
      return envelope({reply:answer})
    },detail)
  })
  assert.ok(outcome)
  assert.deepEqual([main,follow,outcome.result,preview.started()],[1,1,miss,false])
  return {result,outcome}
}

for (const miss of ['missing','several','unavailable'] as const)
  test('only the verified '+miss+' question can precede the final write',async()=>{
    let release!:()=>void, finished=false
    const write=new Promise<void>(resolve=>{release=resolve})
    const seen:string[]=[]
    const state=miss==='several'?'FAILED':'DONE'
    const post=async()=>streamTurn(input,async preview=>{
      const {result,outcome}=await search(preview,miss)
      preview.validatedMap(result,outcome,input.requestId)
      preview.validatedMap(result,outcome,input.requestId)
      assert.equal(preview.delivered(),'')
      await write
      finished=true
      return Response.json({state})
    },()=>Response.json({error:'INTERRUPTED'},{status:503}))
    const receipt=requestInterview(post,{url:'https://fixture.invalid',publishableKey:'fixture'},
      {requestId:input.requestId},'synthetic',text=>seen.push(text))
    await turn()
    try {
      assert.deepEqual(seen,[answer])
      assert.equal(finished,false)
    } finally { release() }
    assert.deepEqual(await receipt,{type:'result',value:{state}})
    assert.equal(finished,true)
  })

test('no old search, wrong stop, card, unverified reply or extra question becomes a preview',async()=>{
  const seen:string[]=[]
  const preview=questionPreview(input,text=>seen.push(text))
  const {result,outcome}=await search(preview,'missing')
  const id=input.requestId
  preview.validatedMap(result,outcome,'previous')
  preview.validatedMap(result,{...outcome,stop:2},id)
  preview.validatedMap(result,{...outcome,result:'found'},id)
  preview.validatedMap(result,{...outcome,waitingFor:'service'},id)
  preview.validatedMap({...result,mapAck:true},outcome,id)
  preview.validatedMap({...result,status:'READY'},outcome,id)
  preview.validatedMap({...result,reply:''},outcome,id)
  assert.deepEqual(seen,[])
  preview(JSON.stringify({intent:'TALK',status:'ASK',reply:'Drugo pitanje?'}))
  preview.validatedMap(result,outcome,id)
  assert.deepEqual(seen,['Drugo pitanje?'])
  const broken=questionPreview(input,()=>{throw Error('reader closed')})
  assert.doesNotThrow(()=>broken.validatedMap(result,outcome,id))
  assert.equal(result.reply,answer)
})
