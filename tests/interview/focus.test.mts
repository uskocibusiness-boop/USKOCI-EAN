import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, validFocus, type InterviewFacts} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope,job,ref,respond,task} from './dialogue.mts'

test('editing a single field preserves all unmentioned facts and the previous immutable draft',async()=>{
  const {facts}=await respond(task)
  const original=structuredClone(facts)
  for (const [field,text,patch,key] of [
    ['title','Promeni naslov',{title:'Krečenje uskog hodnika'},'title'],
    ['description','Dodaj da imam boju.',{description:'Hodnik od 12 m². Boja je već kupljena.'},'description'],
    ['price','Ipak 7500.',{payment:{mode:'MY_PRICE',currency:'RSD',basis:'TOTAL',minor:750000}},'price'],
    ['people','Dvoje.',{people:2},'people'],
    ['time','Sutra u devet do podne.',{time:{kind:'FIXED_WINDOW',from:'2026-12-21T09:00',until:'2026-12-21T12:00'}},'schedule'],
  ] as const) {
    const focus={field}
    const result=await runInterview({...base,facts,focus,text},async request=>{
      const current=contextOf(request)
      assert.equal(current.text,text)
      assert.deepEqual(current.focus,focus)
      assert.equal(current.known.payment.minor,600000)
      return envelope({status:'READY',intent:'REQUEST',reply:'Proverite izmenu.',...patch})
    })
    assert.deepEqual(facts,original)
    assert.notDeepEqual(result.facts[key],original[key])
    assert.deepEqual({...result.facts,[key]:original[key]},original)
  }
})

test('an ambiguous price or time is a provider question and leaves the original terms intact',async()=>{
  const {facts}=await respond(task)
  const reply='Da li da ostavimo 6.000 ili upišemo 7.000 dinara?'
  const result=await respond({reply,missing:['price']},{facts,focus:{field:'price'},text:'Možda 7000 ili 6000.'})
  assert.deepEqual(result.facts,facts)
  assert.equal(result.reply,reply)
  assert.equal(result.status,'ASK')
})

test('places are ordered by the provider and corrections do not overwrite unrelated fields',async()=>{
  const {facts}=await respond({...task,places:['Niš','Novi Sad']})
  const result=await respond({status:'READY',places:['Niš','Kikinda']},
    {facts,text:'Neka druga stanica bude Kikinda.',focus:{field:'places',placeIndex:1}})
  assert.deepEqual(result.facts,{...facts,locations:['Niš','Kikinda']})
  const remote=await respond({status:'READY',clear:['places'],services:[{ref:ref('Izrada veb-sajtova'),modes:['REMOTE']}]},
    {facts,text:'Promena zadatka',focus:{field:'service',serviceIndex:0}})
  assert.equal(remote.facts.locations,undefined)
  assert.equal(remote.facts.services[0]?.label,'Izrada veb-sajtova')
})

test('a mode change needs a matching location patch and prior geographic scope never becomes nationwide implicitly',async()=>{
  const {facts}=await respond({...job,places:['Novi Sad'],radiusKm:15},{role:'WORKER'})
  const next=await respond({status:'READY',places:['Vojvodina'],clear:['radiusKm']},
    {facts,role:'WORKER',focus:{field:'places',placeIndex:0},text:'Cela Vojvodina.'})
  assert.equal(next.facts.radiusKm,undefined)
  assert.equal(next.facts.territoryIds?.length,1)
  assert.deepEqual(next.facts.areas,['Vojvodina'])
  const updated=await respond({status:'READY',clear:['places','bio'],services:[
    {replaceIndex:0,ref:ref('Izrada veb-sajtova'),modes:['REMOTE'],capacity:'PRIVATE'},
  ]},{role:'WORKER',facts:next.facts})
  assert.equal(updated.facts.areas,undefined)
  assert.equal(updated.facts.territoryIds,undefined)
  assert.equal(updated.facts.bio,undefined)
})

test('explicit withdrawal of a term and an incomplete correction preserve all other details',async()=>{
  const {facts}=await respond(task)
  const revised=await respond({clear:['price','schedule'],reply:'Koji termin sada odgovara?'},{facts})
  assert.equal(revised.facts.price,undefined)
  assert.equal(revised.facts.priceBasis,undefined)
  assert.equal(revised.facts.priceMode,undefined)
  assert.equal(revised.facts.schedule,undefined)
  assert.deepEqual(revised.facts.services,facts.services)
  const offers=await respond({status:'READY',payment:{mode:'OFFERS'}},{facts})
  assert.equal(offers.facts.priceMode,'OFFERS')
  assert.equal(offers.facts.price,undefined)
  assert.equal(offers.facts.priceBasis,undefined)
})

test('focused edits validate role, allowed selectors and exact bounds from server facts', async () => {
  const facts: InterviewFacts = { services: [], locations: ['Novi Sad'] }
  for (const bad of [
    { field: 'bio' }, { field: 'radius' }, { field: 'capacity' }, { field: 'missing' },
    { field: 'title', serviceIndex: 0 }, { field: 'service', serviceIndex: 0 },
    { field: 'description', placeIndex: 0 }, { field: 'places', placeIndex: 1 },
    { field: 'places', placeIndex: -1 }, { field: 'time', extra: 'hidden' },
  ]) assert.equal(validFocus(bad,'NEED',facts),false)
  assert.equal(validFocus({ field: 'places',placeIndex: 0 },'NEED',facts),true)
  assert.equal(validFocus({ field: 'price' },'WORKER'),false)
  await assert.rejects(runInterview({ ...base, role: 'NEED', text: 'Niš', facts,
    focus: { field: 'places', placeIndex: 4 } },async()=>envelope(task)),/INVALID_FOCUS/)
})
