import assert from 'node:assert/strict'
import test from 'node:test'
import { runInterview, type InterviewFacts, type MapSuggestion } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { fitHistory, reservationSize, turnCeiling } from '../../supabase/functions/_shared/interview/transport.ts'
import { automaticStop, inlinePointTurn, visibleAfterMap } from '../../src/interview/point-flow.ts'
import { startingPin } from '../../src/interview/geo.ts'
import type { Draft } from '../../src/interview/models.ts'
import { base, contextOf, envelope, ref, task } from './dialogue.mts'

const street = 'Ulica Izmišljena'
const stop = {stop:1,phrase:street,ifSeveral:'U kom delu grada se radi?',ifOnMap:'Možete li da potvrdite tačno mesto na mapi?'}
const input = {...base,text:street,locationAllowed:true,requestId:'a'}
const normal = 'Možete li da navedete obližnji objekat?'
const decision = {status:'ASK',reply:normal,services:task.services,places:['Novi Sad'],lookup:[stop]}
const unique = {latitude:45,longitude:20,city:'Novi Sad',area:'Grbavica',privateLabel:'Ulica Izmišljena 17',
  resolutionId:'r',placeId:'p'}

test('one private search and one model call, never projected as a public or confirmed location', async () => {
  let calls = 0
  const searches:string[]=[]
  const result = await runInterview(input,async () => {
    calls++
    return envelope(decision)
  },undefined,async query=>{searches.push(query);return unique})
  assert.equal(calls,1)
  assert.deepEqual(searches,[street+', Novi Sad'])
  assert.deepEqual(result.facts.mapRequest?.suggestions,[unique])
  const {mapRequest,...coarse} = result.facts
  assert.ok(!JSON.stringify(coarse).includes(street))
  assert.deepEqual(coarse.locations,['Novi Sad'])
  assert.equal(result.reply,stop.ifOnMap)
  await runInterview({...input,requestId:'b',text:'Tri.',facts:result.facts},async body=>{
    assert.ok(!JSON.stringify(contextOf(body)).includes(street))
    return envelope({status:'ASK',reply:'Kada bi Vam odgovaralo?'})
  }, undefined,async query=>{searches.push(query);return unique})
  assert.equal(searches.length,1)
})

for (const outcome of ['several','missing'] as const) {
  test(outcome+' uses only Gemini wording and a literal supplement from the next turn', async () => {
    const result = await runInterview(input,()=>Promise.resolve(envelope(decision)),undefined,()=>Promise.resolve(outcome))
    assert.equal(result.reply, outcome==='several'?stop.ifSeveral:normal)
    assert.deepEqual(result.missing,['address'])
    const queries:string[]=[]
    const extend = (text:string,phrase:string,facts:InterviewFacts) =>
      runInterview({...input,facts,text,requestId:'c'},body=>{
        assert.ok(!JSON.stringify(contextOf(body)).includes(street))
        const schema=JSON.stringify(body.generationConfig.responseJsonSchema)
        assert.equal(schema.includes('"extend"'),!!facts.mapRequest)
        assert.equal(schema.includes('"RESUME"'),false)
        const lookup={phrase,extend:true,ifOnMap:stop.ifOnMap,ifSeveral:stop.ifSeveral,
          ifMissing:normal,ifUnavailable:'Označite mesto na mapi.'}
        return Promise.resolve(envelope({status:'ASK',intent:'REQUEST',reply:normal,
          map:{action:'SEARCH',stops:[{city:'Novi Sad',lookup}],afterMap:{step:'ASK',question:'Kada je potrebno?'}}}))
      },undefined,q=>{queries.push(q);return Promise.resolve(unique)})
    await extend('Broj 17','7',result.facts)
    await extend('Broj 17','81',result.facts)
    await extend('Broj 17','17',{...result.facts,mapRequest:undefined})
    assert.deepEqual(queries,[])
    const updated = await extend('Broj 17','17',result.facts)
    assert.deepEqual(queries,[street+' 17, Novi Sad'])
    assert.equal(updated.reply,stop.ifOnMap)
  })
}

test('a district and city are one location while two real stops can share a town',async()=>{
  const city='Novi Sad'
  const first=await runInterview({...input,text:'Potrebna pomoć u centru grada.'},async()=>envelope({
    ...decision,places:[{city,area:'Detelinara'}],missing:['pin'],lookup:[],
  }))
  assert.deepEqual(first.facts.locations,['Detelinara, Novi Sad'])
  const pin=startingPin(first.facts.locations![0]!,'RS',false,null)
  assert.ok(pin?.district)
  assert.equal(pin?.provided,false)
  const next=await runInterview({...input,requestId:'b',facts:first.facts},async()=>envelope({
    ...decision,places:[{city},{city}],lookup:[],
  }))
  assert.deepEqual(next.facts.locations,[city,city])
  const other=await runInterview(input,async()=>envelope({
    ...decision,places:[{city,area:city}],lookup:[],
  }))
  assert.deepEqual(other.facts.locations,[city])
  for(const place of [{city,area:'Ulica Izmišljena 17'},{city,street},{city:17}]) {
    await assert.rejects(runInterview(input,async()=>envelope({
      ...decision,places:[place],lookup:[],
    })),/INVALID_MODEL_RESPONSE/)
  }
})

test('a search plan includes a separate continuation selected by Gemini in the same generation',async()=>{
  const question='Koliko veliki je prostor za rad?'
  const answer=await runInterview(input,async req=>{
    const schema=req.generationConfig.responseJsonSchema as any
    assert.ok(schema.required.includes('map'))
    assert.deepEqual(schema.properties.map.anyOf[1].required,['action','stops','afterMap'])
    assert.ok(schema.properties.map.anyOf[1].properties.stops.items.required.includes('lookup'))
    const steps=schema.properties.map.anyOf[1].properties.afterMap.anyOf
    assert.deepEqual(steps.map((s:any)=>s.required),[['step'],['step','topic','question']])
    const topics=steps[1].properties.topic.enum
    assert.ok(topics.includes('details') && !topics.includes('address') && !topics.includes('places'))
    assert.equal(Object.keys(schema.properties.map.anyOf[1].properties)[0],'afterMap')
    return envelope({intent:'REQUEST',status:'ASK',reply:normal,missing:['address','details'],
      services:task.services,map:{stops:[{city:'Novi Sad',neighborhood:'Detelinara',
        lookup:{phrase:street,ifSeveral:stop.ifSeveral,ifOnMap:stop.ifOnMap}}],afterMap:{step:'ASK',topic:'details',question}}})
  },undefined,async()=>unique)
  assert.equal(answer.reply,stop.ifOnMap)
  assert.equal(answer.facts.afterMap?.reply,question)
  assert.deepEqual(answer.facts.mapRequest?.queries,[street+', Novi Sad'])
  assert.equal(answer.facts.mapRequest?.suggestions?.length,1)
  const plain=await runInterview(input,async()=>envelope({status:'ASK',intent:'TALK',reply:'Dobar dan!',map:null}))
  assert.equal(plain.facts.afterMap,undefined)
  assert.equal(plain.reply,'Dobar dan!')
})

test('ordered stop objects preserve an unknown town and never shift a private search along the route',async()=>{
  const lookup={phrase:street,ifOnMap:stop.ifOnMap}
  const previous={status:'ASK',intent:'REQUEST',services:task.services,missing:['places'],reply:'Koji grad?'}
  const calls:string[]=[]
  const find=async (phrase:string)=>{calls.push(phrase);return unique}
  const run=(stops:unknown[])=>runInterview(input,async()=>envelope({...previous,
    map:{stops,afterMap:{step:'ASK',question:'Kada?'}}}),undefined,find)
  const first=await run([{city:null,lookup}])
  assert.equal(first.facts.pendingStreet?.stop,1)
  assert.ok(!first.facts.locations?.length)
  const mixed=await run([{city:null,lookup:null},{city:'Novi Sad',lookup}])
  assert.ok(!mixed.facts.mapRequest)
  assert.ok(!mixed.facts.locations?.length)
  assert.deepEqual(calls,[])
  const manual=await run([{city:'Novi Sad',neighborhood:'Grbavica',lookup:null}])
  assert.deepEqual(manual.facts.locations,['Grbavica, Novi Sad'])
  assert.deepEqual(calls,[])
  const route=await run([{city:'Novi Sad',neighborhood:'Detelinara',lookup:null},{city:'Novi Sad',lookup}])
  assert.deepEqual(route.facts.locations,['Detelinara, Novi Sad','Novi Sad'])
  assert.deepEqual(route.facts.mapRequest?.queries,[null,street+', Novi Sad'])
})

test('a confirmation never takes the place of a missing, ambiguous or unavailable stop',async()=>{
  for (const outcome of ['missing','several','unavailable'] as const) {
    const second={...stop,stop:2,phrase:'Drugi trg',ifSeveral:'U kojem delu je Drugi trg?'}
    let calls=0
    const res=await runInterview({...input,text:street+' i Drugi trg'},async()=>envelope({...decision,
      places:['Novi Sad','Beograd'],lookup:[stop,second]}),undefined,async()=>++calls===1?unique:outcome)
    assert.deepEqual(res.facts.mapRequest?.suggestions,[unique,outcome])
    assert.equal(res.reply,outcome==='several'?second.ifSeveral:normal)
    assert.equal(calls,2)
  }
})

test('select the actual map outcome before saving a reply and keep other model sentences private', async () => {
  const privateReply = 'Ulica Izmišljena 17, potvrdite mesto.'
  const hint={...stop,ifMissing:'Postoji li neki drugi objekat u blizini?',ifUnavailable:'Možete li sami označiti mesto na mapi?'}
  const answer={...decision,lookup:[hint],reply:privateReply}
  for (const outcome of [unique,'missing','several','unavailable'] as const) {
    let calls=0
    const res=await runInterview(input,async()=>{calls++;return envelope(answer)},undefined,async()=>outcome)
    assert.equal(calls,1)
    assert.equal(res.reply,outcome==='unavailable'?hint.ifUnavailable:outcome==='missing'?hint.ifMissing:outcome==='several'?hint.ifSeveral:hint.ifOnMap)
    assert.equal(JSON.stringify(res).includes(privateReply),false)
  }
  for (const outcome of ['unavailable','missing'] as const) {
    await assert.rejects(runInterview(input,async()=>envelope({...answer,
      lookup:[{...hint,ifMissing:privateReply,ifUnavailable:privateReply}]}),undefined,async()=>outcome),/PRIVATE_REPLY/)
  }
  await assert.rejects(runInterview({...input,locationAllowed:false},async()=>envelope(answer)),/PRIVATE_REPLY/)
})

test('a failed or ambiguous lookup explains only the outcome and stop to Gemini, never a selected map',async()=>{
  for(const outcome of ['missing','several'] as const) {
    const result=await runInterview(input,async()=>envelope({...decision,
      lookup:[{...stop,ifMissing:normal}]}),undefined,async()=>outcome)
    const next=modelRequest({...input,requestId:'b',facts:result.facts,text:'Nisam siguran.'})
    const context=contextOf(next.request)
    assert.deepEqual(context.clarifyStops,[{stop:1,result:outcome}])
    assert.equal(context.mapState,undefined)
    assert.ok(!JSON.stringify(context).includes(street))
    assert.equal(result.reply,outcome==='missing'?normal:stop.ifSeveral)
    assert.equal(automaticStop({facts:result.facts,missing:result.missing} as Draft,[null]),undefined)
  }
})

test('no lookup on opting out, a provider refusal or injected phrase', async () => {
  let calls = 0
  const search = async ():Promise<MapSuggestion>=>{calls++;return unique}
  for (const [session,answer] of [
    [{...input,locationAllowed:false},decision],
    [input,{...decision,status:'BLOCK'}],
    [input,{...decision,lookup:[{...stop,phrase:'Druga ulica 98'}]}],
  ] as const) {
    await runInterview(session,async ()=>envelope(answer),undefined,search)
  }
  assert.equal(calls,0)
})

test('outage does not ask a misleading question or lose the paid answer', async () => {
  const result = await runInterview(input,async ()=>envelope(decision),undefined,async ()=>{throw Error('outage')})
  assert.equal(result.reply,normal)
  assert.deepEqual(result.facts.mapRequest?.suggestions,['unavailable'])
  const bad = await runInterview(input,async ()=>envelope({...decision,
    lookup:[{...stop,ifSeveral:'Jeste li u ulici Ulica Izmišljena 17?'}]}),undefined,async ()=>'several')
  assert.equal(bad.reply,normal)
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
  const first = await runInterview({...input,text:street+', Bulevar Tih 12'},async ()=>envelope({...decision,
    places:['Novi Sad','Beograd'],lookup:[stop,{...stop,stop:2,phrase:'Bulevar Tih 12'}]}),undefined,async ()=>'several')
  const calls:string[] = []
  const second = await runInterview({...input,text:'17',facts:first.facts,requestId:'b'},async ()=>envelope({
    status:'ASK',reply:normal,lookup:[{...stop,extend:true,phrase:'17'}],
  }),undefined,async q=>{calls.push(q);return unique})
  assert.deepEqual(calls,[street+' 17, Novi Sad'])
  assert.deepEqual(second.facts.mapRequest?.suggestions,[unique,'several'])
  assert.deepEqual(second.facts.mapRequest?.queries,[street+' 17, Novi Sad','Bulevar Tih 12, Beograd'])
})

test('manual confirmation remains possible in preview when all other data was ready',async()=>{
  const result = await runInterview(input,async ()=>envelope({...task,status:'READY',reply:'Pogledajte unos.',lookup:[stop]}),
    undefined,async ()=>'several')
  assert.equal(result.reply,stop.ifSeveral)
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
  const first=await runInterview(input,()=>Promise.resolve(envelope({...decision,places:[],missing:['address'],reply:'U kom gradu?'})))
  assert.equal(first.facts.pendingStreet?.stop,1)
  assert.equal(first.facts.mapRequest,undefined)
  assert.ok(!JSON.stringify(first.facts).includes(street))
  const next={...input,text:'Novi Sad',facts:first.facts,requestId:'b',history:[
    {role:'user' as const,text:street},{role:'assistant' as const,text:first.reply}]}
  const look={...stop,extend:true,phrase:''}
  const calls:string[]=[]
  const find=(q:string)=>{calls.push(q);return Promise.resolve(unique)}
  const continued={status:'ASK',intent:'REQUEST',reply:normal,map:{action:'RESUME',city:'Novi Sad',
    ifOnMap:stop.ifOnMap,ifSeveral:stop.ifSeveral,ifMissing:normal,ifUnavailable:'Označite mesto na mapi.',
    afterMap:{step:'ASK',question:'Kada je potrebno?'}}}
  const ready=await runInterview(next,req=>{
    assert.equal(contextOf(req).pendingStreetStop,1)
    assert.ok(!JSON.stringify(req).includes(street))
    return Promise.resolve(envelope(continued))
  },undefined,find)
  assert.equal(ready.facts.pendingStreet,undefined)
  assert.deepEqual(calls,[street.toLowerCase()+', Novi Sad'])
  for(const variant of [{locationAllowed:false},{now:'2026-12-20T12:16:00Z'},{history:[]}]) {
    await assert.rejects(runInterview({...next,...variant},()=>Promise.resolve(envelope(continued)),undefined,find),
      {message:'INVALID_MODEL_RESPONSE',section:'resumeContext'})
  }
  await assert.rejects(runInterview(next,()=>Promise.resolve(envelope({...decision,lookup:[look]})),undefined,find),
    {message:'INVALID_MODEL_RESPONSE',section:'resumeLookup'})
  await runInterview(next,()=>Promise.resolve(envelope({...decision,lookup:[]})),undefined,find)
  assert.equal(calls.length,1)
})

test('an empty place placeholder does not discard the question asking for its town',async()=>{
  const reply='U kojem gradu je ta adresa?'
  const answer={...decision,reply,places:[{city:'',area:' '}],missing:['places']}
  const one=await runInterview(input,async()=>envelope(answer))
  assert.equal(one.reply,reply)
  assert.equal(one.facts.pendingStreet?.stop,1)
  assert.equal(one.facts.locations,undefined)
  for(const places of [[{city:''},{city:'Beograd'}],[{city:'',phrase:street}],[{city:0}]]) {
    await assert.rejects(runInterview(input,async()=>envelope({...answer,places})),/INVALID_MODEL_RESPONSE/)
  }
})

test('a city clarification uses Gemini’s private question without calling the geocoder',async()=>{
  const place='Bulevar Primera 12'
  const city='U kojem gradu se obavlja posao?'
  let calls=0
  const provider=async()=>{calls++;return unique}
  const answer={...decision,places:[],missing:['places'],reply:'U kom gradu je '+place+'?',
    lookup:[{...stop,phrase:place,ifSeveral:city}]}
  const first=await runInterview({...input,text:place},async()=>envelope(answer),undefined,provider)
  assert.equal(calls,0)
  assert.equal(first.reply,answer.reply)
  assert.ok(first.facts.pendingStreet && !JSON.stringify(first.facts).includes(place))
  const direct=await runInterview({...input,text:place},async()=>envelope({...answer,
    reply:'Koja je šifra ulaza?'}),undefined,provider)
  assert.equal(direct.reply,city)
  assert.ok(!JSON.stringify(direct.facts).includes(place))
  assert.equal(calls,0)
})

test('replacing a stop inside one town cannot reuse an earlier suggestion or lose a confirmed neighbor',async()=>{
  const places=['Novi Sad','Novi Sad']
  const first=await runInterview({...input,text:street+', Bulevar Tih 12'},async()=>envelope({...decision,
    places,lookup:[stop,{...stop,stop:2,phrase:'Bulevar Tih 12'}]}),undefined,async()=>unique)
  for(const confirmedPlaces of [0,2]){
    const result=await runInterview({...input,facts:first.facts,requestId:'b',confirmedPlaces},async()=>envelope({
      ...decision,places,changedStops:confirmedPlaces?[1]:[2,2,3,0],lookup:[stop],
    }),undefined,async()=>unique)
    assert.deepEqual(result.facts.locationChange,{turnId:'b',stops:[confirmedPlaces?1:2]})
    assert.deepEqual(result.facts.mapRequest?.queries,[street+', Novi Sad',null])
    assert.deepEqual(result.facts.mapRequest?.suggestions,[unique,null])
    const follow=await runInterview({...input,text:'U redu',facts:result.facts,requestId:'c'},
      async()=>envelope({reply:'Proverite mesto.',status:'ASK'}))
    assert.equal(follow.facts.locationChange,undefined)
  }
})

test('Gemini supplies the next question when a confirmed pin is moved manually inside the same city',async()=>{
  const first=await runInterview(input,async()=>envelope({...decision,lookup:[]}))
  const ask='Da li treba popraviti i pukotine?'
  const second=await runInterview({...input,locationAllowed:false,text:'Promenio bih adresu u istom gradu.',
    requestId:'next',facts:first.facts,confirmedPlaces:1},async req=>{
    const schema=req.generationConfig.responseJsonSchema as any
    assert.ok(schema.required.includes('map') && schema.required.includes('missing'))
    assert.deepEqual(schema.properties.map.anyOf[1].required,['action','stops','afterMap'])
    assert.ok(!schema.properties.map.anyOf[1].properties.stops.items.properties.lookup)
    return envelope({status:'ASK',changedStops:[1],missing:['pin','details'],reply:'Označite novo mesto.',map:{stops:[],afterMap:{step:'ASK',question:ask}}})
  })
  assert.deepEqual(second.facts.afterMap,{turnId:'next',reply:ask})
  const context=contextOf(modelRequest({...input,facts:second.facts,confirmedPlaces:1}).request)
  assert.equal(context.lastQuestionAfterMap,ask)
})

test('a manual replacement in the same city discards the whole stale lookup when no other stop needs it',async()=>{
  const first=await runInterview(input,async()=>envelope(decision),undefined,async()=>unique)
  const ask='Kada Vam odgovara?'
  let calls=0
  for (const locationAllowed of [false,true]) {
    const updated=await runInterview({...input,facts:first.facts,text:'Označiću drugo mesto u istom gradu.',
      requestId:'move',locationAllowed},async body=>{
      assert.ok(!JSON.stringify(body).includes(street))
      // An ungrounded old phrase must not count as a fresh lookup either.
      return envelope({...decision,lookup:locationAllowed?[stop]:[],changedStops:[1],missing:['pin'],afterMap:{step:'ASK',question:ask}})
    },undefined,async()=>{calls++;return unique})
    assert.equal(updated.facts.mapRequest,undefined)
    assert.deepEqual(updated.facts.locationChange,{turnId:'move',stops:[1]})
    assert.deepEqual(updated.facts.afterMap,{turnId:'move',reply:ask})
    assert.deepEqual(updated.facts.locations,['Novi Sad'])
    assert.ok(!JSON.stringify(updated).includes(street))
  }
  assert.equal(calls,0)
  assert.deepEqual(first.facts.mapRequest?.suggestions?.[0],unique)
})

test('a new Gemini request for a pin releases an inconclusive search without a street or a changed city',async()=>{
  const services=[{ref:ref('Bravarski radovi'),modes:['ON_SITE']}]
  const afterMap='Kada Vam je potreban bravar?'
  for (const outcome of ['missing','several'] as const) {
    const calls:string[]=[]
    const find=async (query:string)=>{calls.push(query);return outcome}
    const first=await runInterview({...input,text:'Treba mi bravar kod Vidikovca u Novom Sadu.'},async()=>envelope({
      ...decision,services,missing:['address'],lookup:[{...stop,phrase:'Vidikovca'}],
    }),undefined,find)
    assert.deepEqual(first.facts.mapRequest?.suggestions,[outcome])
    const next={...input,facts:first.facts,requestId:'manual',text:'Ne znam tačnije, samo Novi Sad.'}
    const ask={intent:'REQUEST',status:'ASK',reply:'Označite mesto na mapi.',missing:['pin'],afterMap:{step:'ASK',question:afterMap}}
    const updated=await runInterview(next,async body=>{
      assert.doesNotMatch(JSON.stringify(body),/Vidikovca/)
      return envelope(outcome==='missing'?ask:{...ask,places:['Novi Sad'],changedStops:[],lookup:[]})
    },undefined,find)
    assert.deepEqual(updated.facts.locationChange,{turnId:'manual',stops:[1]})
    assert.equal(updated.facts.mapRequest,undefined)
    assert.deepEqual(updated.facts.locations,['Novi Sad'])
    assert.deepEqual(updated.facts.afterMap,{turnId:'manual',reply:afterMap})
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
    for (const change of [{missing:['address','pin']},{missing:['places']},{missing:[]},
      {lookup:[stop]},{intent:'TALK'},{status:'REVIEW'}]) {
      const still=await runInterview(next,async()=>envelope({...ask,...change}),undefined,find)
      assert.equal(still.facts.locationChange,undefined)
      assert.deepEqual(still.facts.mapRequest,first.facts.mapRequest)
    }
    assert.deepEqual(calls,['Vidikovca, Novi Sad'])
  }
})

test('a pin transition targets only unresolved stops and does not renew a neighboring private proof',async()=>{
  const places=['Novi Sad','Novi Sad']
  const prior={...input,text:street+', Bulevar Tih 12'}
  const initial={...decision,places,lookup:[stop,{...stop,stop:2,phrase:'Bulevar Tih 12'}]}
  const first=await runInterview(prior,async()=>envelope(initial),undefined,async q=>q.startsWith(street)?unique:'missing')
  const original=first.facts.mapRequest!
  original.expiresAt=Date.parse(input.now)+60_000
  let calls=0
  const manual=async(facts:InterviewFacts,change:Record<string,unknown>={},placeIndex?:number)=>
    runInterview({...input,requestId:'manual',text:'Ručno.',facts,
      ...(placeIndex!==undefined && {focus:{field:'places',placeIndex}})},async body=>{
      assert.doesNotMatch(JSON.stringify(body),/Izmišljena|Bulevar Tih|privateLabel|resolutionId/)
      return envelope({status:'ASK',reply:'Označite mesto.',missing:['pin'],afterMap:{step:'ASK',question:normal},...change})
    },undefined,async()=>{calls++;return unique})
  for (const destination of ['Novi Sad','Detelinara, Novi Sad']) {
    const result=await manual(first.facts,{places:['Novi Sad',destination]})
    assert.deepEqual(result.facts.locationChange,{turnId:'manual',stops:[2]})
    assert.deepEqual(result.facts.mapRequest,original)
    assert.deepEqual(result.facts.locations,['Novi Sad',destination])
  }
  const verified=await runInterview(prior,async()=>envelope(initial),undefined,async()=>unique)
  const keep=await manual(verified.facts)
  assert.equal(keep.facts.locationChange,undefined)
  assert.deepEqual(keep.facts.mapRequest,verified.facts.mapRequest)
  const both=await runInterview(prior,async()=>envelope(initial),undefined,async()=> 'several')
  const all=await manual(both.facts)
  assert.deepEqual(all.facts.locationChange?.stops,[1,2])
  assert.equal(all.facts.mapRequest,undefined)
  assert.deepEqual((await manual(both.facts,{changedStops:[1]})).facts.locationChange?.stops,[1])
  assert.deepEqual((await manual(both.facts,{},1)).facts.locationChange?.stops,[2])
  assert.equal(calls,0)
})

test('two stops in one city keep the original proof envelope only for an unchanged search, without a new lookup',async()=>{
  const places=['Novi Sad','Novi Sad']
  const destination={...stop,stop:2,phrase:'Bulevar Tih 12'}
  const text=street+', '+destination.phrase
  let searches=0
  const change=async (facts:InterviewFacts,changedStops:number[])=>runInterview({
    ...input,facts,requestId:'manual',text:'Odredište ću označiti na mapi.',
  },async body=>{
    assert.doesNotMatch(JSON.stringify(body),/Izmišljena|Bulevar Tih|resolutionId|privateLabel/)
    return envelope({...decision,places,lookup:[],changedStops,missing:['pin']})
  },undefined,async()=>{searches++;return unique})
  const both=await runInterview({...input,text},async()=>envelope({...decision,places,lookup:[stop,destination]}),
    undefined,async query=>query.startsWith(street)?unique:'several')
  const original=both.facts.mapRequest!
  original.expiresAt=Date.parse(input.now)+120_000
  const second=await change(both.facts,[2])
  assert.deepEqual(second.facts.locationChange,{turnId:'manual',stops:[2]})
  // A partial edit of that old object in Edge would look like a new lookup
  // to SQL. Contract 74 verifies per-stop removal and the original expiry.
  assert.deepEqual(second.facts.mapRequest,original)
  assert.equal((await change(both.facts,[1,2])).facts.mapRequest,undefined)
  const one=await runInterview({...input,text},async()=>envelope({...decision,places,lookup:[destination]}),
    undefined,async()=> 'several')
  assert.deepEqual(one.facts.mapRequest?.queries,[null,'Bulevar Tih 12, Novi Sad'])
  assert.equal((await change(one.facts,[2])).facts.mapRequest,undefined)
  assert.equal(searches,0)
})

test('the map confirmation takes precedence over stale chat history and never leaks a street', async () => {
  const reply=stop.ifOnMap
  const followup='Koliko zidova treba okrečiti?'
  const first=await runInterview(input,async()=>envelope({...decision,afterMap:{step:'ASK',question:followup},missing:['pin','details']}),
    undefined,async()=>unique)
  assert.equal(first.reply,reply)
  assert.deepEqual(first.facts.afterMap,{turnId:'a',reply:followup})
  const next={...input,text:'Tri zida.',facts:first.facts,requestId:'b',history:[{role:'assistant' as const,text:reply}]}
  const context=(confirmedPlaces:number)=>contextOf(modelRequest({...next,confirmedPlaces}).request)
  assert.equal(context(0).mapState,'PROPOSED')
  assert.ok(!JSON.stringify(context(0)).includes(street))
  assert.equal(context(0).lastQuestionAfterMap,undefined)
  assert.equal(context(1).mapState,'CONFIRMED')
  assert.equal(context(1).lastQuestionAfterMap,followup)
  assert.equal(context(0).known.address,undefined)
  assert.equal(context(1).known.address,'CONFIRMED_PRIVATE')
  const [pending,confirmed]=[0,1].map(confirmedPlaces=>modelRequest({...next,confirmedPlaces}).request)
  assert.deepEqual(pending!.systemInstruction,confirmed!.systemInstruction)
  assert.notDeepEqual(pending!.generationConfig.responseJsonSchema,confirmed!.generationConfig.responseJsonSchema)
  assert.ok(!JSON.stringify(context(1)).includes(street))
  const changed={...first.facts,locations:['Novi Sad','Beograd']}
  assert.equal(contextOf(modelRequest({...next,confirmedPlaces:1,facts:changed}).request).mapState,undefined)
})

test('Gemini can offer a review after a proposed map without another conversation turn',async()=>{
  const ready={...task,status:'ASK',reply:normal,lookup:[stop],missing:['pin'],afterMap:{step:'READY'}}
  const result=await runInterview(input,async()=>envelope(ready),undefined,async()=>unique)
  assert.equal(result.status,'READY')
  assert.equal(result.reply,stop.ifOnMap)
  assert.equal(result.facts.afterMap,undefined)
  assert.deepEqual(result.facts.mapRequest?.suggestions,[unique])
  const stillMissing=await runInterview(input,async()=>envelope({...ready,missing:['payment']}))
  assert.equal(stillMissing.status,'ASK')
  assert.equal(stillMissing.facts.priceMode,undefined)
  const other=await runInterview(input,async()=>envelope({...ready,intent:'OFFER'}))
  assert.equal(other.status,'ASK')
  assert.equal(other.facts.locations,undefined)
  await assert.rejects(runInterview(input,async()=>envelope({...ready,people:null})))
})

test('a refinement on the open map keeps its proof and takes the new Gemini decision without a second lookup',async()=>{
  const initial=await runInterview(input,async()=>envelope({...task,status:'ASK',reply:normal,lookup:[stop],
    missing:['pin'],afterMap:{step:'READY'}}),undefined,async()=>unique)
  let searches=0
  const amend=async(facts:InterviewFacts,afterMap:unknown)=>runInterview({...input,requestId:'refine',
    facts,text:'Ispravka opisa posla.'},async()=>envelope({status:'ASK',intent:'REQUEST',reply:stop.ifOnMap,
    description:'Posebno obratiti pažnju na rad kod prozora.',places:[],lookup:[],missing:['address'],afterMap}),
    undefined,async()=>{searches++;return unique})
  const ready=await amend(initial.facts,{step:'READY'})
  assert.equal(ready.status,'READY')
  assert.equal(ready.facts.description,'Posebno obratiti pažnju na rad kod prozora.')
  assert.deepEqual(ready.facts.mapRequest,initial.facts.mapRequest)
  const ask=await amend(initial.facts,{step:'ASK',question:'Kolika je površina?'})
  assert.equal(ask.status,'ASK')
  assert.deepEqual(ask.facts.afterMap,{reply:'Kolika je površina?',turnId:'refine'})
  assert.equal((await amend(initial.facts,null)).status,'ASK')
  for(const suggestions of [['missing' as const],['several' as const],[null]]) {
    const uncertain={...initial.facts,mapRequest:{...initial.facts.mapRequest!,suggestions}}
    assert.equal((await amend(uncertain,{step:'READY'})).status,'ASK')
  }
  assert.equal(searches,0)
})

test('Gemini can offer manual placement with a town, both before and after an inconclusive search',async()=>{
  const after='Koliko bi trajao čas?'
  const city={city:'Novi Sad',lookup:null}
  const start=await runInterview(input,async()=>envelope({status:'ASK',intent:'REQUEST',services:task.services,
    reply:normal,missing:['time'],map:{action:'DETAIL',stops:[city],afterMap:{step:'ASK',question:after}}}))
  assert.deepEqual(start.missing,['time','address'])
  assert.deepEqual(start.facts.afterMap,{reply:after,turnId:'a'})
  let attempts=0
  const search=async()=>{attempts++;return 'several' as const}
  const unresolved=await runInterview({...input,facts:start.facts,requestId:'b'},async()=>envelope({
    ...task,status:'ASK',intent:'REQUEST',reply:normal,missing:[],map:{action:'SEARCH',
      stops:[{...city,lookup:{phrase:street,ifSeveral:stop.ifSeveral}}],afterMap:{step:'READY'}}}),undefined,search)
  assert.deepEqual(unresolved.facts.mapRequest?.suggestions,['several'])
  assert.equal(unresolved.reply,stop.ifSeveral)
  for(const status of ['ASK','READY']){
    const pick=await runInterview({...input,text:'Označiću na mapi.',facts:unresolved.facts,requestId:'c'},
      async()=>envelope({status,intent:'REQUEST',reply:'Označite mesto na mapi.',missing:[],
        map:{action:'PICK',stops:[city],afterMap:{step:'READY'}}}),undefined,search)
    assert.equal(pick.status,'READY')
    assert.deepEqual(pick.facts.locationChange,{turnId:'c',stops:[1]})
    assert.equal(pick.facts.mapRequest,undefined)
  }
  assert.equal(attempts,1)
})

test('an explicitly chosen pin never triggers a stale address search',async()=>{
  let attempts=0
  const result=await runInterview(input,async()=>envelope({intent:'REQUEST',status:'ASK',services:task.services,
    reply:'Označite mesto na mapi.',missing:['payment'],map:{action:'PICK',stops:[
      {city:'Novi Sad',neighborhood:'Telep',lookup:{phrase:street}}],afterMap:{step:'ASK',question:'Koji iznos nudite?'}}}),
    undefined,async()=>{attempts++;return unique})
  assert.deepEqual(result.facts.locations,['Telep, Novi Sad'])
  assert.equal(attempts,0)
  assert.deepEqual(result.missing,['payment','pin'])
  assert.equal(result.facts.afterMap?.reply,'Koji iznos nudite?')
})

test('a fuller landmark name can include the same word without sending it twice',async()=>{
  const ask={...decision,lookup:[{...stop,phrase:'pozorište'}]}
  const first=await runInterview({...input,text:'pozorište'},async()=>envelope(ask),undefined,async()=> 'several')
  const full='Народно позориште'
  const sent:string[]=[]
  await runInterview({...input,requestId:'supplement',facts:first.facts,text:full},
    async()=>envelope({...ask,lookup:[{...stop,phrase:full,extend:true}]}),
    undefined,async q=>{sent.push(q);return unique})
  assert.deepEqual(sent,[full+', Novi Sad'])
})

test('a private suggestion may be used in this turn but not a later unrelated question or a public field',async()=>{
  for (const place of ['Ogled 24','Ispitni most','Ada 24']) {
    const current={...input,text:place}
    const copied='Da li je to '+place+'?'
    const privateResult={...decision,reply:copied,lookup:[{...stop,phrase:place,ifMissing:copied}]}
    let calls=0
    const missing=async()=>{calls++;return 'missing' as const}
    assert.equal((await runInterview(current,async()=>envelope(privateResult),undefined,missing)).reply,copied)
    const safe=await runInterview(current,async()=>envelope({...privateResult,reply:normal,
      missing:['pin','details'],afterMap:{step:'ASK',question:copied}}),undefined,missing)
    assert.equal(safe.reply,copied)
    assert.equal(safe.facts.afterMap,undefined)
    for(const locationAllowed of [true,false]) {
      const next={...current,facts:safe.facts,text:'Još jedan detalj.',requestId:'b',locationAllowed}
      for(const key of ['reply','title','description']) {
        await assert.rejects(runInterview(next,async body=>{
          assert.ok(!JSON.stringify(body.contents).includes(place))
          return envelope({status:'ASK',intent:'REQUEST',reply:normal,[key]:copied})
        },undefined,missing),key==='reply' ? /PRIVATE_REPLY/ : /INVALID_MODEL_RESPONSE/)
      }
    }
    assert.equal(calls,2)
  }
})

test('a short landmark is a whole word, never part of a normal follow-up sentence',async()=>{
  const question='Kada Vam odgovara?'
  const ifOnMap='Sada izaberite pin.'
  const result=await runInterview({...input,text:'Ada'},async()=>envelope({...decision,
    lookup:[{...stop,phrase:'Ada',ifOnMap}],afterMap:{step:'ASK',question},missing:['pin','details']}),
    undefined,async()=>unique)
  assert.equal(result.reply,ifOnMap)
  assert.equal(result.facts.afterMap?.reply,question)
})

test('the follow-up belongs to the confirmed place, not an unused Gemini alternative',async()=>{
  const next='Koje su dimenzije?'
  const pin='Proverite prikazano mesto.'
  for (const [reply,ifOnMap,expected,after] of [
    [next,pin,pin,next], [pin,next,pin,next], [next,next,next,undefined],
  ] as const) {
    let calls=0, searches=0
    const answer=await runInterview(input,async()=>{
      calls++
      return envelope({...decision,reply,missing:['pin','details'],lookup:[{...stop,ifOnMap}],
        afterMap:{step:'ASK',topic:'details',question:next}})
    },undefined,async()=>{searches++;return unique})
    assert.deepEqual([calls,searches],[1,1])
    assert.equal(answer.reply,expected)
    assert.equal(answer.facts.afterMap?.reply,after)
    const context={...input,facts:answer.facts,requestId:'b'}
    assert.equal(contextOf(modelRequest({...context,confirmedPlaces:0}).request).lastQuestionAfterMap,undefined)
    assert.equal(contextOf(modelRequest({...context,confirmedPlaces:1}).request).lastQuestionAfterMap,after)
  }
})
