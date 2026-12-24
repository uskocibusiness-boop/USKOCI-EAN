import test from 'node:test'
import assert from 'node:assert/strict'
import { runInterview, type InterviewFacts, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { newMapRequest } from '../../supabase/functions/_shared/interview/map-request.ts'
import { base, contextOf, envelope, task } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const city='Novi Sad', street='Ulica Zamišljena'
const input={...base,locationAllowed:true,requestId:'edit',text:'Ipak nije 76 nego 86.'}
const expiresAt=Date.parse(base.now)+90000
const point={city,area:null,placeId:'gn:3194360',latitude:45.25,longitude:19.84,resolutionId:'proof',
  privateLabel:'Druga ulica 76'}
const saved={turnId:'origin',expiresAt,queries:[street+' 76, '+city],suggestions:[point]}
const facts:InterviewFacts={locations:[city],services:[],mapRequest:saved}

test('one SEARCH after a city continuation changes only the house number, even without redundant flags',async()=>{
  const text='Na adresi '+street+' 76.'
  const first=await runInterview({...input,requestId:'first',text},async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
      services:task.services.map(s=>({...s,newLevels:[]})),
      reply:{action:'SEARCH',next:'time',stops:[{city:null,lookup:{phrase:street+' 76'}}]}})),
    undefined,async()=>assert.fail('no city'),undefined,undefined,async()=> 'Koji je grad?')
  const resumed=await runInterview({...input,requestId:'origin',text:city,facts:first.facts,
    history:[{role:'user',text,privateMap:true},{role:'assistant',text:first.reply,privateMap:true}]},
    async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
      reply:{action:'RESUME',city,next:'time'}})),undefined,async()=>point,undefined,undefined,async()=>'Potvrdite mesto.')
  assert.ok(resumed.facts.mapRequest)
  // The saved draft receives a short-lived expiry from the proof trigger.
  const old={...resumed.facts,mapRequest:{...resumed.facts.mapRequest,expiresAt}}
  for(const town of [city,'Нови Сад']) {
    const queries:string[]=[]
    const result=await runInterview({...input,facts:old},async req=>{
      const ctx=contextOf(req)
      assert.deepEqual(ctx.editableStops,[1])
      assert.doesNotMatch(JSON.stringify(ctx),/zamišljena|druga ulica/iu)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{intent:'REQUEST',status:'ASK',
        reply:{action:'SEARCH',next:'time',stops:[{city:town,lookup:{phrase:'86'}}]}}))
    },undefined,async q=>{queries.push(q);return {...point,resolutionId:'new'}},
    ()=>assert.fail('no correction'),undefined,async outcome=>{
      assert.equal(outcome.result,'found')
      return 'Da li je sada oznaka na dobrom mestu?'
    })
    assert.deepEqual(queries,[street.toLowerCase()+' 86, '+town])
    assert.deepEqual(result.facts.mapRequest?.queries,queries)
    assert.equal(result.facts.mapRequest?.turnId,input.requestId)
    assert.equal(result.facts.mapNext?.topic,'time')
  }
})

test('one same-city number is the same edit with either script, with or without either flag',()=>{
  for(const extend of [undefined,true]) for(const marked of [false,true]) {
    for(const phrase of ['86','Улица Замишљена 86']) {
      const updated:InterviewFacts={services:[],locations:['Нови Сад'],
        ...(marked&&{locationChange:{turnId:'edit',stops:[1]}})}
      const lookup=newMapRequest({...input,text:'Ипак није 76 него 86.',facts},updated,[{stop:1,phrase,extend}])
      assert.deepEqual(lookup?.queries,[street+' 86, Нови Сад'])
    }
  }
})

test('an isolated number cannot revive a private location, use an unverified name or cross stops',()=>{
  const find=(phrase='86',extra:Partial<InterviewInput>={},after:Partial<InterviewFacts>={})=>
    newMapRequest({...input,facts,...extra},{services:[],locations:[city],...after},[{stop:1,phrase}])
  for(const text of ['186','86/2','86A','86/3','86:30','86,40','86-88','86@example.invalid','Kontakt 060 86 222 33'])
    assert.equal(find('86',{text}),undefined,text)
  for(const phrase of ['76','87','Druga ulica 86','Ulica Zamislјena 86'])
    assert.equal(find(phrase),undefined,phrase)
  assert.equal(find('86A',{text:'86A',facts:undefined}),undefined)
  assert.deepEqual(find('86A/2',{text:'Nova oznaka je 86A/2.'})?.queries,[street+' 86A/2, '+city])
  for(const extra of [
    {locationAllowed:false},{role:'WORKER' as const},{requestId:'origin'},{confirmedPlaces:1},
    {focus:{field:'places' as const,placeIndex:1}},{now:new Date(expiresAt).toISOString()},
    {facts:undefined,history:[{role:'user' as const,text:street+' 76.',sharedLocation:true as const}]},
    {facts:{...facts,mapRequest:{...saved,expiresAt:undefined}}},
    {facts:{...facts,mapRequest:{...saved,suggestions:['several' as const]}}},
    {facts:{...facts,mapRequest:{...saved,suggestions:[{...point,resolutionId:''}]}}},
    {facts:{...facts,mapRequest:{...saved,queries:['Naziv bez broja, '+city]}}},
  ]) assert.equal(find('86',extra),undefined)
  for(const changed of [{locations:['Beograd']},{locations:[city,city]},
    {locationChange:{turnId:'edit',stops:[2]}},{locationChange:{turnId:'previous',stops:[1]}}])
    assert.equal(find('86',{},changed),undefined)
  const multi={...facts,locations:[city,city],mapRequest:{...saved,
    queries:[...saved.queries,'Drugi trg 18, '+city],suggestions:[point,point]}}
  assert.equal(find('86',{facts:multi},{locations:multi.locations}),undefined)
})
