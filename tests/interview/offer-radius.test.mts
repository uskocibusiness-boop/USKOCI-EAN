import assert from 'node:assert/strict'
import {test} from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,envelope,ref} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const job=(name:string,mode='ON_SITE')=>({ref:ref(name),newLevels:[],modes:[mode],capacity:'PRIVATE'})
const initial={...job('Krečenje zidova'),places:['Novi Sad']}
const remote=job('Časovi gitare','REMOTE')
async function change(text:string,profile:object,facts?:InterviewInput['facts']) {
  const result=await runInterview({...base,role:'WORKER',text,facts},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{
      intent:'OFFER',profile,status:'READY',reply:'Pogledajte svoj predlog.',
    })))
  assert.equal(result.status,'READY')
  return result.facts
}
const start=()=>change('Privatno držim gitaru onlajn i krečim u Novom Sadu. Bez opisa.',
  {services:[remote,initial],bio:{action:'SKIP'}})
test('one local service can supply the centres of the profile radius alongside remote work',async()=>{
  const old=await start()
  const before=structuredClone(old)
  const row={...job('Košenje trave'),replaceIndex:1,places:['Kikinda']}
  for(const patch of [
    {radiusKm:15,services:[row]},
    {radiusKm:15,services:[row],replaceAllPlaces:['Kikinda']},
    {radiusKm:15,services:[{...job('Košenje trave'),replaceIndex:1}],replaceAllPlaces:['Kikinda']},
  ]){
    const next=await change('Umesto krečenja privatno kosim travu u Kikindi do 15 km. Gitara ostaje.',patch,old)
    assert.deepEqual(next.areas,['Kikinda'])
    assert.equal(next.radiusKm,15)
    assert.equal(next.territoryIds,undefined)
    assert.equal(next.services.length,2)
    assert.deepEqual(next.services[0],old.services[0])
    assert.equal(next.services[1]?.label,'Košenje trave')
    assert.equal(next.services[1]?.areas,undefined)
    assert.equal(next.services[1]?.territoryIds,undefined)
    assert.deepEqual(old,before)
  }
  const same=await change('I do 5 km od istog mesta.',{radiusKm:5},old)
  assert.deepEqual(same.areas,['Novi Sad'])
  assert.equal(same.radiusKm,5)
  assert.equal(same.services[1]?.territoryIds,undefined)
  await assert.rejects(change('Promena', {radiusKm:20,services:[row],replaceAllPlaces:['Novi Sad']},old),{section:'places'})
  assert.deepEqual(old,before)
})
test('two named service territories never silently become one radius',async()=>{
  const old=await change('Krečim u Novom Sadu, kosim u Kikindi, oba posla privatno. Bez opisa.',
    {services:[initial,{...job('Košenje trave'),places:['Kikinda']}],bio:{action:'SKIP'}})
  const before=structuredClone(old)
  await assert.rejects(change('Okolina',{services:[{replaceIndex:1,places:['Kikinda']}],radiusKm:25},old),
    {section:'places',reason:'AREA_RADIUS'})
  await assert.rejects(change('Okolina',{radiusKm:25},old),{section:'places'})
  assert.deepEqual(before,old)
  const shared=await change('Za oba ubuduće 25 km oko Kikinde.',{replaceAllPlaces:['Kikinda'],radiusKm:25},old)
  assert.deepEqual(shared.areas,['Kikinda'])
  assert.equal(shared.radiusKm,25)
  assert.ok(shared.services.every(s=>!s.territoryIds && !s.areas))
})
