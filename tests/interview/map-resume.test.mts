import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview, type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import type {SearchMap} from '../../supabase/functions/_shared/interview/map-search.ts'
import type {MapAnswer, MapOutcome} from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {InvalidModelResponse} from '../../supabase/functions/_shared/interview/services.ts'
import {base,contextOf,envelope,task} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const samples=[
  ['Ulica je Bulevar oslobođenja 81. Potreban utovar dve kutije u automobil.','Bulevar oslobođenja 81','Novi Sad'],
  ['Trebaju mi časovi klavira uživo. Na adresi Karađorđeva 17.','Karađorđeva 17','Kragujevac'],
  ['Потребна помоћ у Улици Пример 49.','Улица Пример 49','Крагујевац','Улици Пример 49'],
] as const
const cityQuestion='U kom gradu ili naselju se radi?'
const confirm='Potvrdite položaj na mapi.'
const decision={status:'ASK',intent:'REQUEST',missing:['places']}
function replyFor(result:MapOutcome['result'],question:string):MapAnswer {
  return async outcome=>{
    assert.deepEqual(outcome,{result,townKnown:result!=='town',stop:1,count:1})
    return question
  }
}
function first(phrase:string) {
  return {...decision,services:task.services.map(row=>({...row,newLevels:[]})),
    reply:{action:'SEARCH',next:'time',stops:[{city:null,lookup:{phrase}}]}}
}
function begin(text:string):InterviewInput {return {...base,text,requestId:'a',locationAllowed:true}}
function next(city:string) {
  return {...decision,reply:{action:'RESUME',city,next:'time'}}
}
function invalid(section:string) {
  return (error:unknown)=>{
    assert.ok(error instanceof InvalidModelResponse)
    assert.equal(error.message,'INVALID_MODEL_RESPONSE')
    assert.deepEqual(JSON.parse(JSON.stringify(error)),{section})
    return true
  }
}
function allowed(input:InterviewInput) {
  const {request}=modelRequest(input)
  return JSON.stringify(request.generationConfig.responseJsonSchema).includes('"RESUME"')
}
async function continuing():Promise<InterviewInput> {
  const [text,phrase,city]=samples[0]
  const input=begin(text)
  const a=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,
    first(phrase))),undefined,undefined,undefined,undefined,replyFor('town',cityQuestion))
  return {...input,facts:a.facts,text:city,requestId:'b',history:[{role:'user',text},{role:'assistant',text:a.reply}]}
}

test('the RESUME schema accepts one city and a next topic without a question or lookup',async()=>{
  const input=await continuing()
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  assert.equal(JSON.stringify(schema).includes('"extend"'),false)
  const fields=schema.properties as {reply:{anyOf:{
    properties?:{action?:{enum:string[]}},additionalProperties?:boolean,required?:string[]
  }[]}}
  const choices=fields.reply.anyOf.filter(s=>s.properties?.action?.enum.includes('RESUME'))
  assert.equal(choices.length,1)
  const branch=choices[0]!
  assert.deepEqual(branch.properties?.action?.enum,['RESUME'])
  assert.equal(branch.additionalProperties,false)
  const keys=['action','city','next']
  assert.deepEqual(Object.keys(branch.properties!).sort(),keys)
  assert.deepEqual(branch.required?.slice().sort(),keys)
  const resume=next(input.text)
  checkedDecision(schema,resume)
  for(const forbidden of [{question:cityQuestion},{stops:[]},{lookup:{}},{next:{step:'READY'}}])
    assert.throws(()=>checkedDecision(schema,{...resume,reply:{...resume.reply,...forbidden}}))
})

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
      return Promise.resolve(envelope(checkedDecision(req.generationConfig.responseJsonSchema,first(phrase))))
    },undefined,search,undefined,undefined,replyFor('town',cityQuestion))
    assert.equal(a.reply,cityQuestion)
    assert.equal(a.facts.pendingStreet?.stop,1)
    assert.equal(a.facts.locations,undefined)
    assert.equal(a.facts.afterMap,undefined)
    assert.equal(a.facts.mapNext,undefined)
    assert.equal(JSON.stringify(a).includes(phrase),false)
    assert.equal(queries.length,0)
    const follow:InterviewInput={...input,facts:a.facts,text:city+'.',requestId:'b',
      history:[{role:'user',text},{role:'assistant',text:a.reply}]}
    assert.ok(allowed(follow))
    const b=await runInterview(follow,req=>{
      calls++
      assert.equal(contextOf(req).pendingStreetStop,1)
      assert.equal(contextOf(req).mapState,'AWAITING_CITY')
      assert.equal(contextOf(req).known.address,'PRIVATE_NEEDS_CITY')
      assert.ok(!JSON.stringify(req).toLowerCase().includes(source.toLowerCase()))
      return Promise.resolve(envelope(checkedDecision(req.generationConfig.responseJsonSchema,next(city))))
    },undefined,search,undefined,undefined,replyFor('found',confirm))
    assert.equal(calls,2)
    assert.deepEqual(queries,[source.toLowerCase()+', '+city])
    assert.equal(b.reply,confirm)
    assert.equal(b.facts.pendingStreet,undefined)
    assert.deepEqual(b.facts.locations,[city])
    assert.equal(b.facts.afterMap,undefined)
    assert.deepEqual(b.facts.mapNext,{turnId:'b',topic:'time'})
    assert.equal(b.facts.mapRequest?.turnId,'b')
    const {mapRequest,...publicFacts}=b.facts
    assert.equal(mapRequest?.suggestions?.length,1)
    assert.ok(!JSON.stringify(publicFacts).toLowerCase().includes(phrase.toLowerCase()))
  }
})

test('a resumed search uses exactly the corresponding Gemini outcome and does not reuse its private span',async()=>{
  const input=await continuing()
  const answer=next(input.text)
  for(const [outcome,question] of [
    ['missing','Koji je drugi orijentir u blizini?'],
    ['several','U kom delu grada je to?'],
    ['unavailable','Možete li sami označiti položaj na mapi?'],
  ] as const){
    const queries:string[]=[]
    const result=await runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,answer)),undefined,query=>{
      queries.push(query)
      return Promise.resolve(outcome)
    },undefined,undefined,replyFor(outcome,question))
    assert.deepEqual(queries,['bulevar oslobođenja 81, Novi Sad'])
    assert.equal(result.reply,question)
    assert.deepEqual(result.facts.mapRequest?.suggestions,[outcome])
    assert.equal(result.facts.pendingStreet,undefined)
    const other={...input,facts:result.facts,requestId:'c'}
    assert.equal(allowed(other),false)
    await assert.rejects(runInterview(other,()=>Promise.resolve(envelope(answer))),invalid('resumeContext'))
  }
})

test('the town question in private chat cannot itself set a town or an entrance',async()=>{
  const [text,phrase]=samples[0]
  const input=begin(text)
  const ask=first(phrase)
  const run=(question:string,stops=ask.reply.stops)=>runInterview(input,async req=>
    envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...ask,reply:{...ask.reply,stops}})),
    undefined,async()=>assert.fail('town unknown'),undefined,undefined,async outcome=>{
      assert.equal(outcome.result,'town')
      assert.equal(outcome.townKnown,false)
      assert.equal(outcome.count,stops.length)
      return question
    })
  const own='U kom gradu je '+phrase+'?'
  assert.equal((await run(own)).reply,own)
  assert.equal((await run(cityQuestion)).reply,cityQuestion)
  const unsafe='Na adresi Bulevar oslobođenja 91, stan 3?'
  for (const stops of [ask.reply.stops,[...ask.reply.stops,...ask.reply.stops]]) {
    const result=await run(unsafe,stops)
    assert.equal(result.reply,unsafe)
    assert.equal(result.facts.mapRequest,undefined)
    assert.equal(JSON.stringify(result.facts).includes('oslobođenja'),false)
  }
  await assert.rejects(runInterview(input,async()=>envelope({...decision,reply:own,lookup:[]})),invalid('mapAction'))
})

test('the pending route is bound to one authorized stop, its history, expiry and explicit map decision',async()=>{
  const input=await continuing()
  const city=input.text
  const facts=input.facts!
  const marker=facts.pendingStreet!
  const queries:string[]=[]
  const clarification='Da li znate neki obližnji orijentir?'
  const run=(context:InterviewInput,answer:unknown)=>runInterview(context,()=>Promise.resolve(envelope(answer)),
    undefined,query=>{queries.push(query);return Promise.resolve('missing')},undefined,undefined,replyFor('missing',clarification))
  for(const changed of [
    {locationAllowed:false},{history:[]},{confirmedPlaces:1},{now:new Date(marker.expiresAt).toISOString()},
    {facts:{...facts,locations:['Novi Sad']}},{facts:{...facts,pendingStreet:{...marker,stop:2}}},
    {facts:{...facts,pendingStreet:{...marker,length:marker.length+1}}},
  ]){
    const unavailable={...input,...changed}
    assert.equal(allowed(unavailable),false)
    await assert.rejects(run(unavailable,next(city)),invalid(unavailable.locationAllowed?'resumeContext':'mapAction'))
  }
  const resume=next(city)
  for(const change of [{changedStops:[2]},{clear:['places']}]) {
    await assert.rejects(run(input,{...resume,...change}),invalid('resumeContext'))
  }
  await assert.rejects(run(input,{...resume,intent:'OFFER'}),invalid('mapAction'))
  for(const value of ['',null,0,undefined])
    await assert.rejects(run(input,{...resume,reply:{...resume.reply,city:value}}),invalid('resumeCity'))
  for(const change of [{stops:[{city},{city:'Beograd'}]},{stops:[{city}]},{lookup:null},
    {phrase:'Druga 83'},{extend:false},{neighborhood:'Liman'},{nextTopic:'time'},{question:cityQuestion}]) {
    await assert.rejects(run(input,{...resume,reply:{...resume.reply,...change}}),invalid('shape'))
  }
  await assert.rejects(run(input,{...resume,lookup:[{stop:1,extend:true,phrase:''}]}),invalid('mapAction'))
  await assert.rejects(run(input,{...resume,reply:{...resume.reply,action:'INVALID'}}),invalid('mapAction'))
  await assert.rejects(run(input,{...decision,reply:{action:'SEARCH',stops:42,next:'time'}}),invalid('mapStops'))
  await assert.rejects(run(input,{...decision,reply:{action:'SEARCH',next:'time',
    stops:[{city,lookup:{phrase:'',extend:true}}]}}),invalid('resumeLookup'))
  for(const action of ['DETAIL','PICK']){
    const manual={...decision,reply:{action,next:'time',question:'Možete li označiti mesto?',stops:[{city}]}}
    const ignored=await run(input,checkedDecision(modelRequest(input).request.generationConfig.responseJsonSchema,manual))
    assert.equal(ignored.facts.mapRequest,undefined)
    assert.equal(ignored.facts.pendingStreet,undefined)
  }
  assert.equal(queries.length,0)
  const replacement={...input,text:'Druga 83, Novi Sad'}
  const search={...decision,reply:{action:'SEARCH',next:'time',stops:[{city,lookup:{phrase:'Druga 83'}}]}}
  const changed=await run(replacement,checkedDecision(modelRequest(replacement).request.generationConfig.responseJsonSchema,search))
  assert.equal(changed.reply,clarification)
  assert.deepEqual(queries,['Druga 83, Novi Sad'])
})
