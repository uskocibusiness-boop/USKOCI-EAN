import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,ref} from './dialogue.mts'
import {assertSchema} from './schema.mts'

const actor:InterviewInput={...base,role:'WORKER',businessEnabled:true,text:'Privatno izrađujem ilustracije na daljinu.'}
const old={ref:ref('Ilustracija'),newLevels:[],modes:['REMOTE'],capacity:'PRIVATE'}
const bio='Crtam ilustracije.'
const ask={intent:'OFFER',status:'ASK',reply:'Da li vam odgovara opis?'}
const ready={intent:'OFFER',status:'READY',reply:'Pogledajte profil.'}
const update=(input:InterviewInput,decision:object)=>runInterview(input,async req=>{
  assertSchema(req.generationConfig.responseJsonSchema,decision)
  return envelope(decision)
})
const initial=async()=> (await update(actor,{...ready,profile:{services:[old],bio:{action:'WRITE',text:bio}}})).facts

test('review an approved bio separately from the actual offer, with an explicit empty decision for wording only',async()=>{
  const facts=await initial()
  const input={...actor,facts,text:'Predložite kraći opis. Ponuda ostaje ista.'}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  const draft={action:'SUGGEST',text:'Ilustrujem.'}
  assert.throws(()=>assertSchema(schema,{...ask,profile:{bio:draft}}),/missing services/)
  assertSchema(schema,{...ask,intent:'TALK',profile:null})
  const review=await update(input,{...ask,profile:{services:[],bio:draft}})
  assert.deepEqual(review.facts.services,facts.services)
  assert.equal(review.facts.bio,bio)
  assert.equal(review.facts.bioSuggestion,draft.text)
})

for(const [parent,name,capacity] of [
  ['Pisanje tekstova','Izrada opisa za herbarijume','BUSINESS'],
  ['Obrada zvuka','Obnova tonskih zapisa sa voštanih valjaka','PRIVATE'],
] as const)test('replace a saved offer with a new specialty before reviewing the bio, '+parent,async()=>{
  assert.ok(!base.catalog!.nodes.some(s=>s.label===name))
  const facts=await initial()
  const change={replaceIndex:0,ref:ref(parent),newLevels:[name],modes:['REMOTE'],capacity}
  const how=capacity==='BUSINESS'?'u okviru radnje':'privatno'
  const input={...actor,facts,text:'Umesto ilustracije samo '+name+', na daljinu, '+how+'. Predložite opis.'}
  const proposed={action:'SUGGEST',text:'Moja ponuda je '+name+'.'}
  const next=await update(input,{...ask,profile:{services:[change],bio:proposed}})
  assert.equal(next.status,'ASK')
  assert.equal(next.facts.bio,bio)
  assert.equal(next.facts.bioSuggestion,proposed.text)
  assert.deepEqual(next.facts.services.map(s=>s.label),[name])
  assert.equal(next.facts.services[0]!.capacity,capacity)
  assert.equal(next.facts.services[0]!.parentId,base.catalog!.nodes.find(s=>s.label===parent)!.id)
  const own='Radim na daljinu.'
  const final=await update({...input,text:'Neka moj opis bude „'+own+'“',facts:next.facts},
    {...ready,profile:{services:[],bio:{action:'WRITE',text:own}}})
  assert.equal(final.status,'READY')
  assert.deepEqual(final.facts.services,next.facts.services)
  assert.equal(final.facts.bio,own)
  assert.equal(final.facts.bioSuggestion,undefined)
  const review={...actor,text:'Šta sad nudim?',facts:final.facts}
  const {known}=contextOf(modelRequest(review).request)
  assert.equal(known.services[0].ref,change.ref)
  assert.deepEqual(known.services[0].newLevels,[name])
  assert.equal(known.services[0].capacity,capacity)
  assert.equal(known.bio,own)
})
