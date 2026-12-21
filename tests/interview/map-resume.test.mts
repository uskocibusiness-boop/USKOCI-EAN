import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import type {SearchMap} from '../../supabase/functions/_shared/interview/map-search.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,contextOf,envelope,task} from './dialogue.mts'

const samples=[
  ['Ulica je Bulevar oslobođenja 81. Potreban utovar dve kutije u automobil.','Bulevar oslobođenja 81','Novi Sad'],
  ['Trebaju mi časovi klavira uživo. Na adresi Karađorđeva 17.','Karađorđeva 17','Kragujevac'],
  ['Потребна помоћ у Улици Пример 49.','Улица Пример 49','Крагујевац','Улици Пример 49'],
] as const
const cityQuestion='U kom gradu ili naselju se radi?'
const afterMap={step:'ASK',question:'Da li odgovara dolazak uveče?'}
const outcomes={ifOnMap:'Potvrdite položaj na mapi.',ifMissing:'Koji je drugi orijentir u blizini?',
  ifSeveral:'U kom delu grada je to?',ifUnavailable:'Možete li sami označiti položaj na mapi?'}
const decision={status:'ASK',intent:'REQUEST',reply:'Možete li precizirati mesto?',
  missing:['details','time','payment'],services:task.services}
const stop=(city:string,lookup:unknown=outcomes)=>({city,lookup})
function first(phrase:string) {
  const reply='U kom gradu je '+phrase+'?'
  return {...decision,reply,missing:['places','details','time','payment'],map:{action:'SEARCH',afterMap,
    stops:[{city:null,lookup:{...outcomes,phrase,ifSeveral:reply,ifMissing:cityQuestion}}]}}
}
function begin(text:string):InterviewInput {return {...base,text,requestId:'a',locationAllowed:true}}
function next(city:string,action='RESUME',lookup:unknown=outcomes) {
  return {...decision,map:{action,afterMap,stops:[stop(city,lookup)]}}
}
function allowed(input:InterviewInput) {
  const {request}=modelRequest(input)
  return JSON.stringify(request.generationConfig.responseJsonSchema).includes('"RESUME"')
}
async function continuing():Promise<InterviewInput> {
  const [text,phrase,city]=samples[0]
  const input=begin(text)
  const a=await runInterview(input,()=>Promise.resolve(envelope(first(phrase))))
  return {...input,facts:a.facts,text:city,requestId:'b',history:[{role:'user',text},{role:'assistant',text:a.reply}]}
}

test('the private first address gets one Gemini town question and only an explicit RESUME may look it up later',async()=>{
  for(const [text,phrase,city,source=phrase] of samples) {
    const input=begin(text)
    const queries:string[]=[]
    let calls=0
    const search:SearchMap=query=>{
      queries.push(query)
      return Promise.resolve({latitude:45,longitude:20,city,area:null,resolutionId:'proof',placeId:'point'})
    }
    const a=await runInterview(input,req=>{
      calls++
      assert.ok(!JSON.stringify(req.generationConfig.responseJsonSchema).includes('"RESUME"'))
      return Promise.resolve(envelope(first(phrase)))
    },undefined,search)
    assert.equal(a.reply,cityQuestion)
    assert.equal(a.facts.pendingStreet?.stop,1)
    assert.equal(a.facts.locations,undefined)
    assert.equal(a.facts.afterMap,undefined)
    assert.equal(JSON.stringify(a).includes(phrase),false)
    assert.equal(queries.length,0)
    const follow:InterviewInput={...input,facts:a.facts,text:city+'.',requestId:'b',
      history:[{role:'user',text},{role:'assistant',text:a.reply}]}
    assert.ok(allowed(follow))
    const b=await runInterview(follow,req=>{
      calls++
      assert.equal(contextOf(req).pendingStreetStop,1)
      assert.ok(!JSON.stringify(req).toLowerCase().includes(source.toLowerCase()))
      return Promise.resolve(envelope(next(city)))
    },undefined,search)
    assert.equal(calls,2)
    assert.deepEqual(queries,[source.toLowerCase()+', '+city])
    assert.equal(b.reply,outcomes.ifOnMap)
    assert.equal(b.facts.pendingStreet,undefined)
    assert.deepEqual(b.facts.locations,[city])
    assert.deepEqual(b.facts.afterMap,{turnId:'b',reply:afterMap.question})
    assert.equal(b.facts.mapRequest?.turnId,'b')
    const {mapRequest,...publicFacts}=b.facts
    assert.equal(mapRequest?.suggestions?.length,1)
    assert.ok(!JSON.stringify(publicFacts).toLowerCase().includes(phrase.toLowerCase()))
  }
})

test('only the strict one-stop SEARCH with a null town may use the Gemini town alternative',async()=>{
  const [text,phrase]=samples[0]
  const input=begin(text)
  const ask=first(phrase)
  const lookup=ask.map.stops[0]!.lookup
  const run=(answer:unknown)=>runInterview(input,()=>Promise.resolve(envelope(answer)))
  const safe='Koje mesto imate u vidu?'
  assert.equal((await run({...ask,reply:safe})).reply,safe)
  assert.equal((await run({...ask,map:{...ask.map,stops:[{city:null,lookup:{
    ...lookup,ifSeveral:'Да ли је то на Булевару ослобођења?'}}]}})).reply,cityQuestion)
  for(const stops of [[{city:'',lookup}],[{city:null,lookup},{city:null,lookup}],
    [{city:null,lookup:{...lookup,ifMissing:ask.reply}}],[{city:null,lookup:{...lookup,ifMissing:'Bulevar oslobođenja?'}}]]) {
    await assert.rejects(run({...ask,map:{...ask.map,stops}}),/PRIVATE_REPLY/)
  }
  await assert.rejects(run({...decision,reply:ask.reply,places:[],lookup:[{...lookup,stop:1}]}),/PRIVATE_REPLY/)
})

test('the pending route is bound to one authorized stop, its history, expiry and explicit map decision',async()=>{
  const input=await continuing()
  const city=input.text
  const facts=input.facts!
  const marker=facts.pendingStreet!
  const queries:string[]=[]
  const run=(context:InterviewInput,answer:unknown)=>runInterview(context,()=>Promise.resolve(envelope(answer)),
    undefined,query=>{queries.push(query);return Promise.resolve('missing')})
  for(const changed of [
    {locationAllowed:false},{history:[]},{confirmedPlaces:1},{now:new Date(marker.expiresAt).toISOString()},
    {facts:{...facts,locations:['Novi Sad']}},{facts:{...facts,pendingStreet:{...marker,stop:2}}},
    {facts:{...facts,pendingStreet:{...marker,length:marker.length+1}}},
  ]){
    const invalid={...input,...changed}
    assert.equal(allowed(invalid),false)
    await assert.rejects(run(invalid,next(city)),/INVALID_MODEL_RESPONSE/)
  }
  const resume=next(city)
  for(const stops of [[stop(city),stop('Beograd')],[stop('')],[stop(city,null)],
    [stop(city,{...outcomes,phrase:'Druga 83'})],[stop(city,{...outcomes,extend:false})],
    [stop(city,{...outcomes,ifMissing:undefined})],[{...stop(city),neighborhood:'Liman'}]]) {
    await assert.rejects(run(input,{...resume,map:{...resume.map,stops}}),/INVALID_MODEL_RESPONSE/)
  }
  await assert.rejects(run(input,{...resume,changedStops:[2]}),/INVALID_MODEL_RESPONSE/)
  for(const action of ['DETAIL','PICK','SEARCH']){
    const ignored=await run(input,next(city,action,{...outcomes,phrase:'',extend:true}))
    assert.equal(ignored.facts.mapRequest,undefined)
    assert.equal(ignored.facts.pendingStreet,undefined)
  }
  assert.equal(queries.length,0)
  const changed=await run({...input,text:'Druga 83, Novi Sad'},next(city,'SEARCH',{...outcomes,phrase:'Druga 83'}))
  assert.equal(changed.reply,outcomes.ifMissing)
  assert.deepEqual(queries,['Druga 83, Novi Sad'])
})
