import assert from 'node:assert/strict'
import test from 'node:test'
import { afterSearch, confirmedMap, InterviewCatalog, runInterview, type InterviewFacts, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import type { MapAnswer, MapOutcome } from '../../supabase/functions/_shared/interview/map-dialogue.ts'
import { fitHistory, reservationSize, turnCeiling } from '../../supabase/functions/_shared/interview/transport.ts'
import { automaticStop, inlinePointTurn, visibleAfterMap } from '../../src/interview/point-flow.ts'
import { startingPin } from '../../src/interview/geo.ts'
import type { Draft } from '../../src/interview/models.ts'
import { base, contextOf, envelope, ref, task } from './dialogue.mts'

const street = 'Ulica Izmišljena'
const town='Novi Sad'
const stop={city:town,lookup:{phrase:street}}
const destination={city:town,lookup:{phrase:'Bulevar Tih 12'}}
const input = {...base,text:street,locationAllowed:true,requestId:'a'}
const normal = 'Možete li da navedete obližnji objekat?'
const pin='Možete li da potvrdite tačno mesto na mapi?'
const clarify='U kom delu grada se radi?'
const manual='Označite mesto na mapi.'
const smallUsage={promptTokenCount:340,candidatesTokenCount:28,thoughtsTokenCount:5,totalTokenCount:373}
type Topic=NonNullable<InterviewFacts['mapNext']>['topic']|'READY'
const search=(stops:unknown[]=[stop],next:Topic='time')=>({action:'SEARCH',stops,next})
const pick=(stops:unknown[]=[],next:Topic='time',question=manual)=>({action:'PICK',stops,next,question})
const decision={intent:'REQUEST',status:'ASK',task:{services:task.services},reply:search()}
const complete={services:task.services,title:task.title,description:task.description,
  people:task.people,payment:task.payment,time:task.time}
const unique = {latitude:45,longitude:20,city:'Novi Sad',area:'Grbavica',privateLabel:'Ulica Izmišljena 17',
  resolutionId:'r',placeId:'p'}

// This is the second model transport. Its input must be just the outcome
// returned for the actual stop, never the search phrase or provider label.
function answer(result:MapOutcome['result'],text:string,stop=1,count=1):MapAnswer {
  return async outcome=>{
    assert.deepEqual(outcome,{result,townKnown:result!=='town',stop,count})
    return text
  }
}

test('one main decision, one private lookup, then one answer without projecting a public or confirmed location',async()=>{
  const order:string[]=[]
  const searches:string[]=[]
  const result=await runInterview(input,async()=>{
    order.push('decision')
    return envelope(decision)
  },undefined,async query=>{order.push('lookup');searches.push(query);return unique},undefined,undefined,async outcome=>{
    order.push('answer')
    return answer('found',pin)(outcome)
  })
  assert.deepEqual(order,['decision','lookup','answer'])
  assert.deepEqual(searches,[street+', Novi Sad'])
  assert.deepEqual(result.facts.mapRequest?.suggestions,[unique])
  const {mapRequest,...coarse} = result.facts
  assert.ok(!JSON.stringify(coarse).includes(street))
  assert.deepEqual(coarse.locations,['Novi Sad'])
  assert.equal(result.reply,pin)
  assert.deepEqual(result.facts.mapNext,{turnId:'a',topic:'time'})
  assert.equal(result.facts.afterMap,undefined)
  await runInterview({...input,requestId:'b',text:'Tri.',facts:result.facts},async body=>{
    assert.ok(!JSON.stringify(contextOf(body)).includes(street))
    return envelope({intent:'REQUEST',status:'ASK',task:null,reply:'Kada bi Vam odgovaralo?'})
  }, undefined,async query=>{searches.push(query);return unique})
  assert.equal(searches.length,1)
})

for (const outcome of ['several','missing'] as const) {
  test(outcome+' uses only Gemini wording and a literal supplement from the next turn',async()=>{
    const sentence=outcome==='several'?clarify:normal
    const result=await runInterview(input,async()=>envelope(decision),undefined,async()=>outcome,
      undefined,undefined,answer(outcome,sentence))
    assert.equal(result.reply,sentence)
    assert.deepEqual(result.missing,['address'])
    const queries:string[]=[]
    const extend = (text:string,phrase:string,facts:InterviewFacts) =>
      runInterview({...input,facts,text,requestId:'c'},body=>{
        assert.ok(!JSON.stringify(contextOf(body)).includes(street))
        const schema=JSON.stringify(body.generationConfig.responseJsonSchema)
        assert.equal(schema.includes('"extend"'),!!facts.mapRequest)
        assert.equal(schema.includes('"RESUME"'),false)
        const lookup={phrase,extend:true}
        return Promise.resolve(envelope({...decision,task:null,reply:search([{city:town,lookup}])}))
      },undefined,q=>{queries.push(q);return Promise.resolve(unique)},undefined,undefined,
        async next=>next.result==='found'?pin:normal)
    await extend('Broj 17','7',result.facts)
    await extend('Broj 17','81',result.facts)
    await extend('Broj 17','17',{...result.facts,mapRequest:undefined})
    assert.deepEqual(queries,[])
    const updated = await extend('Broj 17','17',result.facts)
    assert.deepEqual(queries,[street+' 17, Novi Sad'])
    assert.equal(updated.reply,pin)
  })
}

test('a district and city are one location while two real stops can share a town',async()=>{
  const city='Novi Sad'
  const first=await runInterview({...input,text:'Potrebna pomoć na Detelinari u Novom Sadu.'},async()=>envelope({
    ...decision,reply:pick([{city,neighborhood:'Detelinara'}]),
  }))
  assert.deepEqual(first.facts.locations,['Detelinara, Novi Sad'])
  const pin=startingPin(first.facts.locations![0]!,'RS',false,null)
  assert.ok(pin?.district)
  assert.equal(pin?.provided,false)
  const next=await runInterview({...input,requestId:'b',facts:first.facts},async()=>envelope({
    ...decision,reply:pick([{city},{city}]),
  }))
  assert.deepEqual(next.facts.locations,[city,city])
  const other=await runInterview(input,async()=>envelope({
    ...decision,reply:pick([{city,neighborhood:city}]),
  }))
  assert.deepEqual(other.facts.locations,[city])
  for(const place of [{city,neighborhood:'Ulica Izmišljena 17'},{city,street},{city:17}]) {
    await assert.rejects(runInterview(input,async()=>envelope({
      ...decision,reply:pick([place]),
    })),/INVALID_MODEL_RESPONSE/)
  }
})

test('a search selects only a follow-up topic and carries no hypothetical answers',async()=>{
  const result=await runInterview(input,async req=>{
    const schema=req.generationConfig.responseJsonSchema as any
    assert.ok(!('map' in schema.properties))
    const tool=schema.properties.reply.anyOf.find((s:any)=>s.properties?.action.enum.includes('SEARCH'))
    assert.deepEqual(tool.required,['action','stops','next'])
    assert.ok(tool.properties.stops.items.required.includes('lookup'))
    const topics=tool.properties.next.enum
    assert.ok(topics.includes('details') && topics.includes('READY') && !topics.includes('address') && !topics.includes('places'))
    assert.doesNotMatch(JSON.stringify(tool),/afterMap|question|ifSeveral|ifOnMap|ifMissing|ifUnavailable/)
    return envelope({...decision,reply:search([{...stop,neighborhood:'Detelinara'}],'details')})
  },undefined,async()=>unique,undefined,undefined,answer('found',pin))
  assert.equal(result.reply,pin)
  assert.equal(result.facts.afterMap,undefined)
  assert.deepEqual(result.facts.mapNext,{turnId:'a',topic:'details'})
  assert.deepEqual(result.facts.mapRequest?.queries,[street+', Novi Sad'])
  assert.equal(result.facts.mapRequest?.suggestions?.length,1)
  const plain=await runInterview(input,async()=>envelope({status:'ASK',intent:'TALK',reply:'Dobar dan!',task:null}))
  assert.equal(plain.facts.mapNext,undefined)
  assert.equal(plain.reply,'Dobar dan!')
})

test('ordered stop objects preserve an unknown town and never shift a private search along the route',async()=>{
  const lookup={phrase:street}
  const calls:string[]=[]
  const find=async (phrase:string)=>{calls.push(phrase);return unique}
  const run=(stops:unknown[],respond:MapAnswer,text=input.text)=>runInterview({...input,text},async()=>envelope({...decision,
    reply:search(stops)}),undefined,find,undefined,undefined,respond)
  const first=await run([{city:null,lookup}],answer('town','Koji grad?'))
  assert.equal(first.facts.pendingStreet?.stop,1)
  assert.ok(!first.facts.locations?.length)
  const mixed=await run([{city:null,lookup:null},{city:town,lookup}],answer('town','Koji grad?',1,2))
  assert.ok(!mixed.facts.mapRequest)
  assert.ok(!mixed.facts.locations?.length)
  assert.deepEqual(calls,[])
  const district=await run([{city:town,neighborhood:'Grbavica',lookup:null}],answer('clarify',normal),'Grbavica, Novi Sad.')
  assert.deepEqual(district.facts.locations,['Grbavica, Novi Sad'])
  assert.deepEqual(calls,[])
  const route=await run([{city:town,neighborhood:'Detelinara',lookup:null},{city:town,lookup}],answer('clarify',normal,1,2),
    'Sa Detelinare do ulice. '+street+'.')
  assert.deepEqual(route.facts.locations,['Detelinara, Novi Sad','Novi Sad'])
  assert.deepEqual(route.facts.mapRequest?.queries,[null,street+', Novi Sad'])
})

test('a confirmation never takes the place of a missing, ambiguous or unavailable stop',async()=>{
  for (const outcome of ['missing','several','unavailable'] as const) {
    const second={city:'Beograd',lookup:{phrase:'Drugi trg'}}
    const text=outcome==='several'?'U kom delu je drugi trg?':outcome==='unavailable'?manual:normal
    let calls=0
    const res=await runInterview({...input,text:street+' i Drugi trg'},async()=>envelope({...decision,
      reply:search([stop,second])}),undefined,async()=>++calls===1?unique:outcome,undefined,undefined,answer(outcome,text,2,2))
    assert.deepEqual(res.facts.mapRequest?.suggestions,[unique,outcome])
    assert.equal(res.reply,text)
    assert.equal(calls,2)
  }
})

test('only the selected map outcome is shown to the answering model, never the provider address',async()=>{
  const privateReply='Ulica Izmišljena 17, potvrdite mesto.'
  for (const [hit,result,sentence] of [[unique,'found',pin],['missing','missing',normal],
    ['several','several',clarify],['unavailable','unavailable',manual]] as const) {
    let calls=0,answers=0
    const res=await runInterview(input,async()=>{calls++;return envelope(decision)},undefined,async()=>hit,
      undefined,undefined,async outcome=>{answers++;return answer(result,sentence)(outcome)})
    assert.deepEqual([calls,answers],[1,1])
    assert.equal(res.reply,sentence)
    assert.equal(JSON.stringify(res).includes(privateReply),false)
  }
  for (const outcome of ['unavailable','missing'] as const) {
    const owner=await runInterview(input,async()=>envelope(decision),undefined,async()=>outcome,
      undefined,undefined,answer(outcome,privateReply))
    assert.equal(owner.reply,privateReply)
    assert.ok(!JSON.stringify(owner.facts).includes(privateReply))
  }
  const direct=await runInterview({...input,locationAllowed:false},async()=>envelope({
    ...decision,reply:privateReply}))
  assert.equal(direct.reply,privateReply)
  assert.equal(direct.facts.mapRequest,undefined)
})

test('a lost map receipt retries settlement only and never bills the main decision a second time',async()=>{
  const phases:string[]=[]
  const finished:Record<string,unknown>[]=[]
  let decisions=0,queries=0,answers=0
  const saved=await runInterview(input,async()=>{decisions++;return envelope(decision)},undefined,
    async()=>{queries++;return unique},undefined,undefined,
    outcome=>afterSearch(input.language,outcome,async(phase,data)=>{
      phases.push(phase)
      if(phase==='reserve') {
        assert.deepEqual(data,{model:'gemini-fixture',reserve:900})
        return {state:'RESERVED',claim:'answer-claim'}
      }
      assert.equal(phase,'finish')
      finished.push(data)
      if(finished.length===1) throw Error('Lost receipt')
      return {state:'DONE'}
    },reserve=>async request=>{
      answers++
      assert.ok(await reserve('gemini-fixture',900))
      assert.deepEqual(JSON.parse(request.contents[0]!.parts[0]!.text),{
        language:input.language,result:'found',townKnown:true,stop:1,count:1,
      })
      assert.ok(!JSON.stringify(request).includes(street))
      return envelope({reply:pin},'STOP',smallUsage)
    }))
  assert.equal(saved.reply,pin)
  assert.deepEqual([decisions,queries,answers],[1,1,1])
  assert.deepEqual(phases,['reserve','finish','finish'])
  assert.deepEqual(finished,[{claim:'answer-claim',usage:smallUsage},{claim:'answer-claim',usage:smallUsage}])
  assert.notEqual(saved.usage.totalTokenCount,smallUsage.totalTokenCount)
})

test('a search cannot contain a prewritten message or use a second top-level map instruction',async()=>{
  let requests=0
  for (const invalid of [{...decision,reply:{...search(),question:pin}},
    {...decision,reply:normal,map:search()},{...decision,reply:search([stop],'places')}]) {
    await assert.rejects(runInterview(input,async()=>envelope(invalid),undefined,
      async()=>{requests++;return unique},undefined,undefined,async()=>{requests++;return pin}),/INVALID_MODEL_RESPONSE/)
  }
  assert.equal(requests,0)
})

test('an inconclusive lookup offers manual placement and passes only the outcome to Gemini',async()=>{
  for(const outcome of ['missing','several'] as const) {
    const result=await runInterview(input,async()=>envelope(decision),undefined,async()=>outcome,
      undefined,undefined,answer(outcome,outcome==='missing'?normal:clarify))
    const next=modelRequest({...input,requestId:'b',facts:result.facts,text:'Nisam siguran.'})
    const context=contextOf(next.request)
    assert.deepEqual(context.clarifyStops,[{stop:1,result:outcome}])
    assert.equal(context.mapState,undefined)
    assert.ok(!JSON.stringify(context).includes(street))
    assert.equal(result.reply,outcome==='missing'?normal:clarify)
    assert.equal(automaticStop({facts:result.facts,missing:result.missing} as Draft,[null]),undefined)
    assert.equal(startingPin(result.facts.locations![0]!,'RS',false,null)?.provided,false)
  }
})

test('no lookup on opting out, a provider refusal or injected phrase', async () => {
  let calls = 0
  const search = async ():Promise<MapSuggestion>=>{calls++;return unique}
  for (const [session,proposal] of [
    [{...input,locationAllowed:false},decision],
    [input,{...decision,status:'BLOCK'}],
  ] as const) {
    await assert.rejects(runInterview(session,async()=>envelope(proposal),undefined,search),
      {message:'INVALID_MODEL_RESPONSE',section:'mapAction'})
  }
  const rejected=await runInterview(input,async()=>envelope({...decision,reply:{
    action:'SEARCH',next:'time',stops:[{city:town,lookup:{phrase:'Druga ulica 98'}}]}}),
    undefined,search,undefined,undefined,answer('clarify',normal))
  assert.equal(rejected.reply,normal)
  assert.equal(calls,0)
})

test('an outage is reported as such and a failed answer never repeats the paid lookup or decision',async()=>{
  const result=await runInterview(input,async()=>envelope(decision),undefined,async()=>{throw Error('outage')},
    undefined,undefined,answer('unavailable',manual))
  assert.equal(result.reply,manual)
  assert.deepEqual(result.facts.mapRequest?.suggestions,['unavailable'])
  let decisions=0,searches=0,answers=0,corrections=0
  await assert.rejects(runInterview(input,async()=>{decisions++;return envelope(decision)},undefined,
    async()=>{searches++;return 'several'},()=>{corrections++;return undefined},undefined,
    async()=>{answers++;return '  '}),/INVALID_REPLY/)
  assert.deepEqual([decisions,searches,answers,corrections],[1,1,1,0])
})

test('request distinguishes manual choice and pending choice, an empty profile can only add services', () => {
  const request = (role:'NEED'|'WORKER', offerAddress=false)=>modelRequest({...base,role,offerAddress}).request
  assert.equal(contextOf(request('NEED')).manualMap,true)
  assert.equal(contextOf(request('NEED',true)).manualMap,false)
  assert.equal(contextOf(request('NEED',true)).locationAllowed,false)
  const fields = JSON.stringify(request('WORKER').generationConfig.responseJsonSchema)
  assert.match(fields,/services/)
  assert.doesNotMatch(fields,/removeIndices|replaceIndex/)
  assert.doesNotMatch(fields,/ifSeveral/)
})

test('another stop remains available without replaying an earlier lookup',async()=>{
  const first=await runInterview({...input,text:street+', Bulevar Tih 12'},async()=>envelope({...decision,
    reply:search([stop,{...destination,city:'Beograd'}])}),undefined,async()=>'several',
    undefined,undefined,answer('several',clarify,1,2))
  const calls:string[]=[]
  const second=await runInterview({...input,text:'17',facts:first.facts,requestId:'b'},async()=>envelope({
    ...decision,task:null,reply:search([{city:town,lookup:{extend:true,phrase:'17'}},{city:'Beograd',lookup:null}]),
  }),undefined,async q=>{calls.push(q);return unique},undefined,undefined,answer('several',clarify,2,2))
  assert.deepEqual(calls,[street+' 17, Novi Sad'])
  assert.deepEqual(second.facts.mapRequest?.suggestions,[unique,'several'])
  assert.deepEqual(second.facts.mapRequest?.queries,[street+' 17, Novi Sad','Bulevar Tih 12, Beograd'])
})

test('manual confirmation remains possible in preview when all other data was ready',async()=>{
  const result=await runInterview(input,async()=>envelope({...decision,task:complete,status:'READY',reply:search([stop],'READY')}),
    undefined,async()=>'several',undefined,undefined,answer('several',clarify))
  assert.equal(result.reply,clarify)
  assert.equal(result.status,'READY')
  assert.deepEqual(result.missing,[])
  assert.equal(result.facts.mapRequest?.suggestions?.[0],'several')
})

test('an oversized Cyrillic history sheds only oldest exchanges before a single reservation',()=>{
  const current = 'Намештај и неколико кутија. '.repeat(14).trim()
  const history = Array.from({length:4},(_,i)=>[
    {role:'user' as const,text:'Порука '+i+' '+'Радови '.repeat(67)},
    {role:'assistant' as const,text:'Одговор '+i+' '+'Који радови? '.repeat(18)},
  ]).flat()
  // A compact one-pass response schema now fits the earlier 34 repeats in full.
  const facts = {services:[],description:'Велики сто и две столице. '.repeat(90)}
  const make = (h:typeof history)=>modelRequest({...input,text:current,facts,history:h}).request
  const short = make([])
  const all = make(history)
  assert.equal(contextOf(all).history.length,history.length)
  const request = fitHistory(all).request
  const ctx = contextOf(request)
  const saved = ctx.history as {role:string;text:string}[]
  assert.ok(saved.length>0 && saved.length<history.length && saved.length%2===0)
  assert.equal(saved[0]?.role,'user')
  assert.ok(saved.at(-1)?.text.startsWith('Одговор 3'))
  assert.deepEqual(request.systemInstruction,short.systemInstruction)
  assert.equal(ctx.text,contextOf(short).text)
  assert.deepEqual(ctx.known,contextOf(short).known)
  assert.ok(reservationSize(JSON.stringify(request),request.generationConfig.maxOutputTokens)<=turnCeiling)
})

test('when a street precedes its city, only Gemini can continue the authorized search on the next turn',async()=>{
  const first=await runInterview(input,async()=>envelope({...decision,reply:search([{...stop,city:null}])}),
    undefined,undefined,undefined,undefined,answer('town','U kom gradu?'))
  assert.equal(first.facts.pendingStreet?.stop,1)
  assert.equal(first.facts.mapRequest,undefined)
  assert.ok(!JSON.stringify(first.facts).includes(street))
  const next={...input,text:'Novi Sad',facts:first.facts,requestId:'b',history:[
    {role:'user' as const,text:street},{role:'assistant' as const,text:first.reply}]}
  const calls:string[]=[]
  const find=(q:string)=>{calls.push(q);return Promise.resolve(unique)}
  const continued={status:'ASK',intent:'REQUEST',task:null,reply:{action:'RESUME',city:town,next:'time'}}
  const ready=await runInterview(next,req=>{
    assert.equal(contextOf(req).pendingStreetStop,1)
    assert.ok(!JSON.stringify(req).includes(street))
    return Promise.resolve(envelope(continued))
  },undefined,find,undefined,undefined,answer('found',pin))
  assert.equal(ready.facts.pendingStreet,undefined)
  assert.deepEqual(calls,[street.toLowerCase()+', Novi Sad'])
  for(const variant of [{locationAllowed:false},{now:'2026-12-20T12:16:00Z'},{history:[]}]) {
    await assert.rejects(runInterview({...next,...variant},()=>Promise.resolve(envelope(continued)),undefined,find),
      {message:'INVALID_MODEL_RESPONSE',section:variant.locationAllowed===false?'mapAction':'resumeContext'})
  }
  await assert.rejects(runInterview(next,async()=>envelope({...decision,reply:search([
    {city:town,lookup:{extend:true,phrase:''}}])}),undefined,find),
    {message:'INVALID_MODEL_RESPONSE',section:'resumeLookup'})
  await runInterview(next,async()=>envelope({...decision,reply:pick([{city:town}])}),undefined,find)
  assert.equal(calls.length,1)
})

test('an empty place placeholder does not discard the question asking for its town',async()=>{
  const reply='U kojem gradu je ta adresa?'
  const proposal={...decision,reply:search([{...stop,city:'',neighborhood:' '}]),missing:['places']}
  const one=await runInterview(input,async()=>envelope(proposal),undefined,undefined,undefined,undefined,answer('town',reply))
  assert.equal(one.reply,reply)
  assert.equal(one.facts.pendingStreet?.stop,1)
  assert.equal(one.facts.locations,undefined)
  for(const stops of [[{city:'',phrase:street}],[{city:0}],[{city:'',lookup:{phrase:34}}]]) {
    await assert.rejects(runInterview(input,async()=>envelope({...proposal,reply:search(stops)})),/INVALID_MODEL_RESPONSE/)
  }
})

test('a city clarification uses Gemini’s private question without calling the geocoder',async()=>{
  const place='Bulevar Primera 12'
  const city='U kojem gradu se obavlja posao?'
  let calls=0
  const provider=async()=>{calls++;return unique}
  const proposal={...decision,reply:search([{city:null,lookup:{phrase:place}}]),missing:['places']}
  const question='U kom gradu je '+place+'?'
  const first=await runInterview({...input,text:place},async()=>envelope(proposal),undefined,provider,
    undefined,undefined,answer('town',question))
  assert.equal(first.reply,question)
  assert.ok(first.facts.pendingStreet && !JSON.stringify(first.facts).includes(place))
  const privateQuestion=await runInterview({...input,text:place},async()=>envelope(proposal),undefined,provider,
    undefined,undefined,answer('town','Koja je šifra ulaza?'))
  assert.equal(privateQuestion.reply,'Koja je šifra ulaza?')
  assert.deepEqual(privateQuestion.facts,first.facts)
  const direct=await runInterview({...input,text:place},async()=>envelope(proposal),undefined,provider,
    undefined,undefined,answer('town',city))
  assert.equal(direct.reply,city)
  assert.ok(!JSON.stringify(direct.facts).includes(place))
  assert.equal(calls,0)
})

test('replacing a stop inside one town cannot reuse an earlier suggestion or lose a confirmed neighbor',async()=>{
  const first=await runInterview({...input,text:street+', Bulevar Tih 12'},async()=>envelope({...decision,
    reply:search([stop,destination])}),undefined,async()=>unique,undefined,undefined,answer('found',pin,1,2))
  for(const confirmedPlaces of [0,2]){
    const result=await runInterview({...input,facts:first.facts,requestId:'b',confirmedPlaces},async()=>envelope({
      ...decision,task:null,changedStops:confirmedPlaces?[1]:[2,2,3,0],reply:search([stop,{city:town,lookup:null}]),
    }),undefined,async()=>unique,undefined,undefined,
      confirmedPlaces?answer('found',pin,1,2):answer('clarify',normal,2,2))
    assert.deepEqual(result.facts.locationChange,{turnId:'b',stops:[confirmedPlaces?1:2]})
    assert.deepEqual(result.facts.mapRequest?.queries,[street+', Novi Sad',null])
    assert.deepEqual(result.facts.mapRequest?.suggestions,[unique,null])
    const follow=await runInterview({...input,text:'U redu',facts:result.facts,requestId:'c'},
      async()=>envelope({intent:'REQUEST',task:null,reply:'Proverite mesto.',status:'ASK'}))
    assert.equal(follow.facts.locationChange,undefined)
  }
})

test('a manual change retains just the next topic until the owner confirms the new point',async()=>{
  const first=await runInterview(input,async()=>envelope({...decision,reply:pick([{city:town}])}))
  const ask='Da li treba popraviti i pukotine?'
  const second=await runInterview({...input,locationAllowed:false,text:'Promenio bih adresu u istom gradu.',
    requestId:'next',facts:first.facts,confirmedPlaces:1},async req=>{
    const schema=req.generationConfig.responseJsonSchema as any
    assert.deepEqual(schema.required,['intent','task','status','reply'])
    const actions=schema.properties.reply.anyOf
    assert.equal(actions.length,2)
    assert.deepEqual(actions[1].required,['action','stops','next','question'])
    assert.ok(!actions[1].properties.stops.items.properties.lookup)
    return envelope({intent:'REQUEST',task:null,status:'ASK',changedStops:[1],missing:['details'],
      reply:pick([],'details','Označite novo mesto.')})
  })
  assert.deepEqual(second.facts.mapNext,{turnId:'next',topic:'details'})
  assert.equal(second.facts.afterMap,undefined)
  const {mapNext,...before}=second.facts
  const confirmed={...before,afterMap:{...mapNext!,reply:ask}}
  const context=contextOf(modelRequest({...input,facts:confirmed,confirmedPlaces:1}).request)
  assert.equal(context.lastQuestionAfterMap,ask)
})

test('a manual replacement in the same city discards the whole stale lookup when no other stop needs it',async()=>{
  const first=await runInterview(input,async()=>envelope(decision),undefined,async()=>unique,
    undefined,undefined,answer('found',pin))
  let calls=0
  for (const locationAllowed of [false,true]) {
    const updated=await runInterview({...input,facts:first.facts,text:'Označiću drugo mesto u istom gradu.',
      requestId:'move',locationAllowed},async body=>{
      assert.ok(!JSON.stringify(body).includes(street))
      return envelope({...decision,task:null,reply:pick([{city:town}]),changedStops:[1]})
    },undefined,async()=>{calls++;return unique})
    assert.equal(updated.facts.mapRequest,undefined)
    assert.deepEqual(updated.facts.locationChange,{turnId:'move',stops:[1]})
    assert.deepEqual(updated.facts.mapNext,{turnId:'move',topic:'time'})
    assert.deepEqual(updated.facts.locations,['Novi Sad'])
    assert.ok(!JSON.stringify(updated).includes(street))
  }
  // With consent but no newly supplied address the old phrase still cannot trigger a lookup.
  const stale=await runInterview({...input,facts:first.facts,text:'Označiću drugo mesto u istom gradu.',requestId:'move'},
    async()=>envelope({...decision,task:null,changedStops:[1]}),undefined,async()=>{calls++;return unique},
    undefined,undefined,answer('clarify',normal))
  assert.equal(stale.facts.mapRequest,undefined)
  assert.equal(calls,0)
  assert.deepEqual(first.facts.mapRequest?.suggestions?.[0],unique)
})

test('a new Gemini request for a pin releases an inconclusive search without a street or a changed city',async()=>{
  const services=[{ref:ref('Bravarski radovi'),modes:['ON_SITE']}]
  for (const outcome of ['missing','several'] as const) {
    const calls:string[]=[]
    const find=async (query:string)=>{calls.push(query);return outcome}
    const first=await runInterview({...input,text:'Treba mi bravar kod Vidikovca u Novom Sadu.'},async()=>envelope({
      ...decision,task:{services},reply:search([{city:town,lookup:{phrase:'Vidikovca'}}]),
    }),undefined,find,undefined,undefined,answer(outcome,normal))
    assert.deepEqual(first.facts.mapRequest?.suggestions,[outcome])
    const next={...input,facts:first.facts,requestId:'manual',text:'Ne znam tačnije, samo Novi Sad.'}
    const ask={intent:'REQUEST',status:'ASK',task:null,reply:pick()}
    const updated=await runInterview(next,async body=>{
      assert.doesNotMatch(JSON.stringify(body),/Vidikovca/)
      return envelope(outcome==='missing'?ask:{...ask,reply:pick([{city:town}]),changedStops:[]})
    },undefined,find)
    assert.deepEqual(updated.facts.locationChange,{turnId:'manual',stops:[1]})
    assert.equal(updated.facts.mapRequest,undefined)
    assert.deepEqual(updated.facts.locations,['Novi Sad'])
    assert.deepEqual(updated.facts.mapNext,{turnId:'manual',topic:'time'})
    const draft:Draft={id:'draft',market:'RS',role:'NEED',version:2,stage:'ASK',updatedAt:input.now,
      resultId:null,baseProfileVersion:null,points:[],pointHints:[],mediaIds:[],facts:updated.facts,missing:updated.missing,
      turns:[{requestId:'manual',state:'DONE',text:next.text,reply:updated.reply,at:input.now}]}
    assert.equal(inlinePointTurn(draft),'manual')
    assert.equal(automaticStop(draft,[null]),0)
    assert.equal(startingPin(updated.facts.locations![0]!,'RS',false,null)?.provided,false)
    assert.equal(visibleAfterMap(draft,false),undefined)
    const following=contextOf(modelRequest({...next,requestId:'later',facts:updated.facts}).request)
    assert.equal(following.clarifyStops,undefined)
    assert.equal(following.lastQuestionAfterMap,undefined)
    // Identical user words cannot retire a search if Gemini is still asking,
    // expects a lookup, or directs the person to a different flow.
    for (const change of [{reply:normal,missing:['places']},{reply:normal,missing:[]},
      {reply:normal,intent:'TALK'},{reply:normal,status:'REVIEW'}]) {
      const still=await runInterview(next,async()=>envelope({...ask,...change}),undefined,find)
      assert.equal(still.facts.locationChange,undefined)
      assert.deepEqual(still.facts.mapRequest,first.facts.mapRequest)
    }
    assert.deepEqual(calls,['Vidikovca, Novi Sad'])
  }
})

test('a pin transition targets only unresolved stops and does not renew a neighboring private proof',async()=>{
  const prior={...input,text:street+', Bulevar Tih 12'}
  const initial={...decision,reply:search([stop,destination])}
  const first=await runInterview(prior,async()=>envelope(initial),undefined,async q=>q.startsWith(street)?unique:'missing',
    undefined,undefined,answer('missing',normal,2,2))
  const original=first.facts.mapRequest!
  original.expiresAt=Date.parse(input.now)+60_000
  let calls=0
  const manual=async(facts:InterviewFacts,change:Record<string,unknown>={},placeIndex?:number,text='Ručno.')=>
    runInterview({...input,requestId:'manual',text,facts,
      ...(placeIndex!==undefined && {focus:{field:'places',placeIndex}})},async body=>{
      assert.doesNotMatch(JSON.stringify(body),/Izmišljena|Bulevar Tih|privateLabel|resolutionId/)
      return envelope({intent:'REQUEST',task:null,status:'ASK',reply:pick(),...change})
    },undefined,async()=>{calls++;return unique})
  for (const destination of ['Novi Sad','Detelinara, Novi Sad']) {
    const result=await manual(first.facts,{reply:pick([{city:town},
      {city:town,...(destination!==town && {neighborhood:'Detelinara'})}])},undefined,
      destination===town?'Ručno.':'Ručno, druga tačka na Detelinari u Novom Sadu.')
    assert.deepEqual(result.facts.locationChange,{turnId:'manual',stops:[2]})
    assert.deepEqual(result.facts.mapRequest,original)
    assert.deepEqual(result.facts.locations,['Novi Sad',destination])
  }
  const verified=await runInterview(prior,async()=>envelope(initial),undefined,async()=>unique,
    undefined,undefined,answer('found',pin,1,2))
  const keep=await manual(verified.facts)
  assert.equal(keep.facts.locationChange,undefined)
  assert.deepEqual(keep.facts.mapRequest,verified.facts.mapRequest)
  const both=await runInterview(prior,async()=>envelope(initial),undefined,async()=> 'several',
    undefined,undefined,answer('several',clarify,1,2))
  const all=await manual(both.facts)
  assert.deepEqual(all.facts.locationChange?.stops,[1,2])
  assert.equal(all.facts.mapRequest,undefined)
  assert.deepEqual((await manual(both.facts,{changedStops:[1]})).facts.locationChange?.stops,[1])
  assert.deepEqual((await manual(both.facts,{},1)).facts.locationChange?.stops,[2])
  assert.equal(calls,0)
})

test('two stops in one city keep the original proof envelope only for an unchanged search, without a new lookup',async()=>{
  const text=street+', '+destination.lookup.phrase
  let searches=0
  const change=async (facts:InterviewFacts,changedStops:number[])=>runInterview({
    ...input,facts,requestId:'manual',text:'Odredište ću označiti na mapi.',
  },async body=>{
    assert.doesNotMatch(JSON.stringify(body),/Izmišljena|Bulevar Tih|resolutionId|privateLabel/)
    return envelope({...decision,task:null,reply:pick([{city:town},{city:town}]),changedStops})
  },undefined,async()=>{searches++;return unique})
  const both=await runInterview({...input,text},async()=>envelope({...decision,reply:search([stop,destination])}),
    undefined,async query=>query.startsWith(street)?unique:'several',undefined,undefined,answer('several',clarify,2,2))
  const original=both.facts.mapRequest!
  original.expiresAt=Date.parse(input.now)+120_000
  const second=await change(both.facts,[2])
  assert.deepEqual(second.facts.locationChange,{turnId:'manual',stops:[2]})
  // A partial edit of that old object in Edge would look like a new lookup
  // to SQL. Contract 74 verifies per-stop removal and the original expiry.
  assert.deepEqual(second.facts.mapRequest,original)
  assert.equal((await change(both.facts,[1,2])).facts.mapRequest,undefined)
  const one=await runInterview({...input,text},async()=>envelope({...decision,reply:search([{city:town,lookup:null},destination])}),
    undefined,async()=> 'several',undefined,undefined,answer('clarify',normal,1,2))
  assert.deepEqual(one.facts.mapRequest?.queries,[null,'Bulevar Tih 12, Novi Sad'])
  assert.equal((await change(one.facts,[2])).facts.mapRequest,undefined)
  assert.equal(searches,0)
})

test('the map confirmation takes precedence over stale chat history and never leaks a street', async () => {
  const followup='Koliko zidova treba okrečiti?'
  const first=await runInterview(input,async()=>envelope({...decision,reply:search([stop],'details')}),
    undefined,async()=>unique,undefined,undefined,answer('found',pin))
  assert.equal(first.reply,pin)
  assert.deepEqual(first.facts.mapNext,{turnId:'a',topic:'details'})
  assert.equal(first.facts.afterMap,undefined)
  const next={...input,text:'Tri zida.',requestId:'b',history:[{role:'assistant' as const,text:pin}]}
  const {mapNext,mapRequest,...rest}=first.facts
  assert.ok(mapRequest)
  const confirmed={...rest,afterMap:{...mapNext,reply:followup}}
  const make=(confirmedPlaces:number)=>modelRequest({...next,confirmedPlaces,facts:confirmedPlaces?confirmed:first.facts}).request
  const context=(confirmedPlaces:number)=>contextOf(make(confirmedPlaces))
  assert.equal(context(0).mapState,'PROPOSED')
  assert.ok(!JSON.stringify(context(0)).includes(street))
  assert.equal(context(0).lastQuestionAfterMap,undefined)
  assert.equal(context(1).mapState,'CONFIRMED')
  assert.equal(context(1).lastQuestionAfterMap,followup)
  assert.equal(context(0).known.address,undefined)
  assert.equal(context(1).known.address,'CONFIRMED_PRIVATE')
  const [pending,known]=[0,1].map(make)
  assert.deepEqual(pending!.systemInstruction,known!.systemInstruction)
  assert.notDeepEqual(pending!.generationConfig.responseJsonSchema,known!.generationConfig.responseJsonSchema)
  assert.ok(!JSON.stringify(context(1)).includes(street))
  const changed={...first.facts,locations:['Novi Sad','Beograd']}
  assert.equal(contextOf(modelRequest({...next,confirmedPlaces:1,facts:changed}).request).mapState,undefined)
})

test('Gemini can offer a review after a proposed map without another conversation turn',async()=>{
  const ready={...decision,task:complete,reply:search([stop],'READY')}
  const run=(proposal:unknown)=>runInterview(input,async()=>envelope(proposal),undefined,async()=>unique,
    undefined,undefined,answer('found',pin))
  const result=await run(ready)
  assert.equal(result.status,'READY')
  assert.equal(result.reply,pin)
  assert.equal(result.facts.mapNext,undefined)
  assert.equal(result.facts.afterMap,undefined)
  assert.deepEqual(result.facts.mapRequest?.suggestions,[unique])
  const stillMissing=await run({...ready,missing:['payment']})
  assert.equal(stillMissing.status,'ASK')
  assert.equal(stillMissing.facts.priceMode,undefined)
  assert.deepEqual(stillMissing.facts.mapNext,{turnId:input.requestId,topic:'payment'})
  await assert.rejects(run({...ready,intent:'OFFER'}),{message:'INVALID_MODEL_RESPONSE',section:'mapAction'})
  const other=await run({...ready,reply:'Usluge se nude u radnom profilu.',intent:'OFFER'})
  assert.equal(other.status,'ASK')
  assert.equal(other.facts.locations,undefined)
  await assert.rejects(run({...ready,task:{...complete,people:null}}))
})

test('a refinement on the open map keeps its proof and takes the new Gemini decision without a second lookup',async()=>{
  const initial=await runInterview(input,async()=>envelope({...decision,task:complete,reply:search([stop],'READY')}),
    undefined,async()=>unique,undefined,undefined,answer('found',pin))
  let searches=0
  const amend=async(facts:InterviewFacts,next:Topic|null,action:'PICK'|'DETAIL'='PICK')=>runInterview({...input,requestId:'refine',
    facts,text:'Ispravka opisa posla.'},async()=>envelope({status:'ASK',intent:'REQUEST',
    reply:next?{action,question:action==='PICK'?pin:normal,stops:[],next}:pin,
    task:{description:'Posebno obratiti pažnju na rad kod prozora.'}}),
    undefined,async()=>{searches++;return unique})
  const ready=await amend(initial.facts,'READY')
  assert.equal(ready.status,'READY')
  assert.equal(ready.facts.description,'Posebno obratiti pažnju na rad kod prozora.')
  assert.deepEqual(ready.facts.mapRequest,initial.facts.mapRequest)
  const ask=await amend(initial.facts,'details')
  assert.equal(ask.status,'ASK')
  assert.deepEqual(ask.facts.mapNext,{topic:'details',turnId:'refine'})
  assert.equal(ask.facts.afterMap,undefined)
  assert.equal((await amend(initial.facts,null)).status,'ASK')
  for(const suggestions of [['missing' as const],['several' as const],[null]]) {
    const uncertain={...initial.facts,mapRequest:{...initial.facts.mapRequest!,suggestions}}
    // Gemini asks for more detail while the result is unresolved. PICK would be a manual override.
    assert.equal((await amend(uncertain,'READY','DETAIL')).status,'ASK')
  }
  assert.equal(searches,0)
})

test('Gemini can offer manual placement with a town, both before and after an inconclusive search',async()=>{
  const city={city:town}
  const start=await runInterview(input,async()=>envelope({...decision,missing:['time'],
    reply:{action:'DETAIL',stops:[city],question:normal,next:'time'}}))
  assert.deepEqual(start.missing,['time','address'])
  assert.deepEqual(start.facts.mapNext,{topic:'time',turnId:'a'})
  let attempts=0
  const find=async()=>{attempts++;return 'several' as const}
  const unresolved=await runInterview({...input,facts:start.facts,requestId:'b'},async()=>envelope({
    ...decision,task:complete,reply:search([stop],'READY')}),undefined,find,undefined,undefined,answer('several',clarify))
  assert.deepEqual(unresolved.facts.mapRequest?.suggestions,['several'])
  assert.equal(unresolved.reply,clarify)
  for(const status of ['ASK','READY']){
    const picked=await runInterview({...input,text:'Označiću na mapi.',facts:unresolved.facts,requestId:'c'},
      async()=>envelope({status,intent:'REQUEST',task:null,reply:pick([city],'READY')}),undefined,find)
    assert.equal(picked.status,'READY')
    assert.deepEqual(picked.facts.locationChange,{turnId:'c',stops:[1]})
    assert.equal(picked.facts.mapRequest,undefined)
  }
  assert.equal(attempts,1)
})

test('an explicitly chosen pin never triggers a stale address search',async()=>{
  let attempts=0
  // A stale lookup alongside PICK is not permission to send a query.
  const result=await runInterview({...input,text:'Na Telepu. '+street},async()=>envelope({...decision,missing:['payment'],
    reply:pick([{city:town,neighborhood:'Telep',lookup:{phrase:street}}],'payment')}),
    undefined,async()=>{attempts++;return unique})
  assert.deepEqual(result.facts.locations,['Telep, Novi Sad'])
  assert.equal(attempts,0)
  assert.deepEqual(result.missing,['payment','pin'])
  assert.deepEqual(result.facts.mapNext,{turnId:'a',topic:'payment'})
})

test('a fuller landmark name can include the same word without sending it twice',async()=>{
  const ask={...decision,reply:search([{city:town,lookup:{phrase:'pozorište'}}])}
  const first=await runInterview({...input,text:'pozorište'},async()=>envelope(ask),undefined,async()=> 'several',
    undefined,undefined,answer('several',clarify))
  const full='Народно позориште'
  const sent:string[]=[]
  await runInterview({...input,requestId:'supplement',facts:first.facts,text:full},
    async()=>envelope({...decision,task:null,reply:search([{city:town,lookup:{phrase:full,extend:true}}])}),
    undefined,async q=>{sent.push(q);return unique},undefined,undefined,answer('found',pin))
  assert.deepEqual(sent,[full+', Novi Sad'])
})

test('a prior suggestion cannot silently authorize another lookup or enter context as a confirmed place',async()=>{
  for (const place of ['Ogled 24','Ispitni most','Ada 24']) {
    const current={...input,text:place}
    const copied='Da li je to '+place+'?'
    const lookup={phrase:place}
    let calls=0
    const missing=async()=>{calls++;return 'missing' as const}
    const run=(topic:Topic)=>runInterview(current,async()=>envelope({...decision,
      reply:search([{city:town,lookup}],topic)}),undefined,missing,undefined,undefined,answer('missing',copied))
    assert.equal((await run('time')).reply,copied)
    const safe=await run('details')
    assert.equal(safe.reply,copied)
    assert.equal(safe.facts.afterMap,undefined)
    assert.deepEqual(safe.facts.mapNext,{turnId:'a',topic:'details'})
    for(const locationAllowed of [true,false]) {
      const next={...current,facts:safe.facts,text:'Još jedan detalj.',requestId:'b',locationAllowed}
      for(const key of ['reply','title','description']) {
        const owner=await runInterview(next,async body=>{
          assert.ok(!JSON.stringify(body.contents).includes(place))
          return envelope({status:'ASK',intent:'REQUEST',reply:key==='reply'?copied:normal,
            task:key==='reply'?null:{[key]:copied}})
        },undefined,missing)
        assert.equal(owner.reply,key==='reply'?copied:normal)
        assert.deepEqual(owner.facts.mapRequest,safe.facts.mapRequest)
      }
    }
    assert.equal(calls,2)
  }
})

test('a short landmark is a whole word, never part of a normal follow-up sentence',async()=>{
  const sentence='Sada izaberite pin.'
  const result=await runInterview({...input,text:'Ada'},async()=>envelope({...decision,
    reply:search([{city:town,lookup:{phrase:'Ada'}}],'time')}),
    undefined,async()=>unique,undefined,undefined,answer('found',sentence))
  assert.equal(result.reply,sentence)
  assert.deepEqual(result.facts.mapNext,{turnId:'a',topic:'time'})
})

test('the follow-up belongs to the confirmed place, not an unused Gemini alternative',async()=>{
  const next='Koje su dimenzije?'
  const anchor=await runInterview(input,async()=>envelope({...decision,reply:search([stop],'details')}),
    undefined,async()=>unique,undefined,undefined,answer('found',pin))
  const {mapNext,mapRequest,...known}=anchor.facts
  assert.ok(mapNext && mapRequest)
  assert.ok(!JSON.stringify(anchor).includes(next))
  const context={...input,requestId:'b',text:'Nastavimo.'}
  for(const confirmedPlaces of [0,1]){
    assert.equal(contextOf(modelRequest({...context,facts:anchor.facts,confirmedPlaces}).request).lastQuestionAfterMap,undefined)
  }
  let issued=0
  const phases:string[]=[]
  let afterMap:InterviewFacts['afterMap']
  const outcome=await confirmedMap(async (phase,extra)=>{
    phases.push(phase)
    if(phase==='map.begin') return {...base,state:'ACQUIRED',...mapNext,facts:known,history:[],confirmedPlaces:1,confirmedLocalities:[town]}
    if(phase==='map.reserve') return {state:'RESERVED',claim:'follow'}
    assert.equal(phase,'map.finish')
    assert.equal(extra.reply,next)
    assert.equal(extra.turnId,mapNext.turnId)
    afterMap={...mapNext,reply:next}
    return {state:'DONE'}
  },reserve=>async req=>{
    issued++
    assert.equal(await reserve('gemini-fixture',900),true)
    assert.equal(contextOf(req).topic,mapNext.topic)
    assert.ok(!JSON.stringify(req).includes(street))
    return envelope({reply:next},'STOP',smallUsage)
  },new InterviewCatalog())
  assert.equal(outcome,'CURRENT')
  assert.deepEqual(phases,['map.begin','map.reserve','map.finish'])
  assert.equal(issued,1)
  const facts={...known,afterMap}
  assert.equal(contextOf(modelRequest({...context,facts,confirmedPlaces:1}).request).lastQuestionAfterMap,next)
  assert.equal(await confirmedMap(async()=>({state:'DONE'}),()=>{throw Error('duplicate generation')},new InterviewCatalog()),'CURRENT')
})

test('an ambiguous departure needs a distinction while a missing result can still offer a pin',async()=>{
  for(const result of ['several','missing'] as const){
    const phrase=result==='several'?'Po čemu se razlikuje Vaše polazište?':'Želite li da označite polazište na mapi?'
    const answer=await afterSearch(input.language,{result,townKnown:true,stop:1,count:2},
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'answer'}:{state:'DONE'},reserve=>async req=>{
        assert.ok(await reserve('fixture',900))
        const guide=req.systemInstruction.parts[0]!.text
        assert.match(guide,/polazišt/iu)
        assert.match(guide,result==='several'?/detalj koji razlikuje/u:/ručno/iu)
        assert.ok(!JSON.stringify(req).includes(street))
        return envelope({reply:phrase},'STOP',smallUsage)
      })
    assert.equal(answer,phrase)
  }
})

test('an unknown town is the only question even when another stop could have suggestions',async()=>{
  const outcome={result:'town' as const,townKnown:false,stop:2,count:2}
  const phrase='U kom gradu je odredište?'
  const reply=await afterSearch(input.language,outcome,
    async phase=>phase==='reserve'?{state:'RESERVED',claim:'answer'}:{state:'DONE'},reserve=>async req=>{
      const size=reservationSize(JSON.stringify(req),req.generationConfig.maxOutputTokens)
      assert.ok(size<=4096 && await reserve('fixture',size))
      const guide=req.systemInstruction.parts[0]!.text
      assert.match(guide,/Pitajte samo u kojem se gradu.*odredište/u)
      assert.doesNotMatch(guide,/detalj koji razlikuje|ručno označi|predloge/u)
      assert.deepEqual(JSON.parse(req.contents[0]!.parts[0]!.text!),{language:input.language,...outcome})
      return envelope({reply:phrase},'STOP',smallUsage)
    })
  assert.equal(reply,phrase)
})

test('a known area allows a manual pin without forcing a street number or rewriting the assistant',async()=>{
  for(const result of ['clarify','missing','manual','unavailable'] as const){
    const reply='Da li možete da pokažete mesto na mapi?'
    const actual=await afterSearch(input.language,{result,townKnown:true,stop:1,count:1},
      async phase=>phase==='reserve'?{state:'RESERVED',claim:'answer'}:{state:'DONE'},reserve=>async req=>{
        assert.ok(await reserve('fixture',900))
        assert.match(req.systemInstruction.parts[0]!.text,/ručno označi/u)
        assert.match(req.systemInstruction.parts[0]!.text,/Ne tražite ponovo.*broj/u)
        assert.ok(!JSON.stringify(req).includes(street))
        return envelope({reply},'STOP',smallUsage)
      })
    assert.equal(actual,reply)
  }
})
