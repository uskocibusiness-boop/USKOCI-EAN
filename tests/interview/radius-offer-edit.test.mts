import assert from 'node:assert/strict'
import {test} from 'node:test'
import {runInterview, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base, envelope, ref, respond} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const input:InterviewInput={...base,role:'WORKER',businessEnabled:true,
  text:'Uklonite krug od 20 km. Krečim samo u Novom Sadu, a voće berem samo u Kikindi.'}
const rows=[{replaceIndex:0,places:['Novi Sad']},{replaceIndex:1,places:['Kikinda']}]
async function start() {
  return (await respond({status:'READY',services:[
    {ref:ref('Krečenje zidova'),modes:['ON_SITE'],capacity:'PRIVATE'},
    {ref:ref('Berba voća'),modes:['ON_SITE'],capacity:'BUSINESS'},
  ],places:['Subotica'],radiusKm:20},input)).facts
}
async function edit(facts:InterviewInput['facts'],profile:object,ask=false) {
  return runInterview({...input,facts},async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
    intent:'OFFER',profile,status:ask?'ASK':'READY',reply:ask?'Gde berete voće?':'Pogledajte izmene.',
    missing:ask?['places']:[],
  })))
}

test('an explicit radius removal and the named areas of two offers form one edit',async()=>{
  const prior=await start()
  const result=await edit(prior,{clear:['radiusKm'],services:rows})
  assert.equal(result.status,'READY')
  assert.deepEqual(result.facts.services.map(s=>s.areas),[['Novi Sad'],['Kikinda']])
  assert.deepEqual(result.facts.services.map(s=>[s.id,s.capacity]),prior.services.map(s=>[s.id,s.capacity]))
  assert.deepEqual(result.facts.areas,['Novi Sad','Kikinda'])
  assert.equal(result.facts.radiusKm,undefined)
  assert.deepEqual(prior.areas,['Subotica'])
  assert.equal(prior.radiusKm,20)
  await assert.rejects(edit(prior,{services:rows}),{section:'places'})
  await assert.rejects(edit(prior,{clear:['radiusKm'],radiusKm:10,services:rows}),{section:'places'})
})

test('the removed circle is never a default for an offer still waiting for a city',async()=>{
  const prior=await start()
  const profile={clear:['radiusKm'],services:[rows[0]]}
  await assert.rejects(edit(prior,profile),{section:'coverage'})
  const ask=await edit(prior,profile,true)
  assert.equal(ask.status,'ASK')
  assert.equal(ask.facts.radiusKm,undefined)
  assert.equal(ask.facts.areas,undefined)
  assert.deepEqual(ask.facts.services.map(s=>s.areas),[['Novi Sad'],undefined])
  const completed=await edit(ask.facts,{services:[rows[1]]})
  assert.equal(completed.status,'READY')
  assert.deepEqual(completed.facts.services.map(s=>s.areas),[['Novi Sad'],['Kikinda']])
})
