import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision,previousAreaDecision} from './schema.mts'

async function turn(text:string, data:Record<string,unknown>, facts?:InterviewFacts) {
  let calls=0
  const result=await runInterview({...base,role:'WORKER',text,facts,businessEnabled:true}, async req=>{
    calls++
    const decide=facts && 'places' in data ? previousAreaDecision : checkedDecision
    return envelope(decide(req.generationConfig.responseJsonSchema,
      {intent:'OFFER',status:'READY',reply:'Pregledajte podatke.',...data}))
  })
  assert.equal(calls,1)
  return result.facts
}
const row=(name:string,places?:string[])=>({
  ref:ref(name),newLevels:[],modes:['ON_SITE'],capacity:'PRIVATE',...(places&&{places}),
})
const start=()=>turn('Krečim u Novom Sadu, berem voće u Kikindi i držim engleski na daljinu.',{
  services:[row('Krečenje zidova',['Novi Sad']),row('Berba voća',['Kikinda']),
    {...row('Časovi engleskog jezika'),modes:['REMOTE']}],
})
const text='Dodajte i Beograd samo za krečenje.'
const edit={replaceIndex:0,places:['Novi Sad','Beograd']}
const union=['Kikinda','Beograd','Novi Sad']

test('an equal summary is redundant, never a default for a split profile',async()=>{
  const saved=await start()
  const before=structuredClone(saved)
  const normal=await turn(text,{services:[edit]},saved)
  const echoed=await turn(text,{services:[edit],places:union},saved)
  assert.deepEqual(echoed,normal)
  const adding=await turn('Držim i nemački samo u Nišu.',{
    services:[{...row('Časovi nemačkog jezika',['Niš']),replaceIndex:null}],
    places:['Niš',...union],
  },echoed)
  assert.deepEqual(adding.services.map(s=>s.areas),[['Novi Sad','Beograd'],['Kikinda'],undefined,['Niš']])
  assert.deepEqual(echoed.services.map(s=>s.areas),[['Novi Sad','Beograd'],['Kikinda'],undefined])
  assert.deepEqual(echoed.services.slice(1),before.services.slice(1))
  const next=await turn('Berba samo u Subotici.',{
    services:[{replaceIndex:1,places:['Subotica']}],places:['Beograd','Subotica','Novi Sad'],
  },echoed)
  assert.deepEqual(next.services.map(s=>s.areas),[['Novi Sad','Beograd'],['Subotica'],undefined])
  const removed=await turn('Ne bavim se više berbom, krečim samo u Beogradu.',{
    services:[{replaceIndex:0,places:['Beograd']}],removeIndices:[1],places:['Beograd'],
  },next)
  assert.deepEqual(removed.services.map(s=>s.areas),[['Beograd'],undefined])
  assert.deepEqual(saved,before)
})

test('an exact aggregate does not spread a wide territory into a narrower offer during ASK',async()=>{
  const saved=await start()
  const next=await turn('Mogu da berem voće u celoj Srbiji. Krečim i u još jednom gradu.',{
    services:[{replaceIndex:1,places:['Srbija']}],places:['Novi Sad','Srbija'],
    status:'ASK',missing:['places'],reply:'U kom još gradu krečite?',
  },saved)
  assert.deepEqual(next.areas,['Srbija'])
  assert.deepEqual(next.services.map(s=>s.areas),[['Novi Sad'],['Srbija'],undefined])
})

test('mismatched or unconfirmed summary cannot extend, shrink, replace or initialize a service area',async()=>{
  const saved=await start()
  const before=structuredClone(saved)
  const asking={status:'ASK',missing:['places'],reply:'U kom mestu?'}
  for (const data of [
    {places:['Srbija']},{places:['Novi Sad']},{places:['Novi Sad','Kikinda']},
    {places:[...union,'Subotica']},{places:union,clear:['places']},{places:union,radiusKm:40},
    {places:union,removeIndices:[1]},{places:union,services:[]},
    {...asking,places:union,services:[edit,{...row('Dostava paketa i dokumenata'),replaceIndex:null}]},
    {...asking,places:[...union,'Nepoznat kraj']},
  ]) {
    await assert.rejects(turn(text,{services:[edit],...data},saved),/INVALID_MODEL_RESPONSE|INVALID_COVERAGE/)
    assert.deepEqual(saved,before)
  }
})
