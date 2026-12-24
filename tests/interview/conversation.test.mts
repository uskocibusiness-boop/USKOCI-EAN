import test from 'node:test'
import assert from 'node:assert/strict'
import { runInterview } from '../../supabase/functions/_shared/interview/index.ts'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { base, contextOf, envelope, job, ref, respond, task, treeOf } from './dialogue.mts'

test('greetings and wrong-role turns carry the model reply without assignment, lookup or publication',async()=>{
  const prior=(await respond(task)).facts
  const reply='Usluge možete da ponudite u radnom profilu.'
  for (const intent of ['TALK','FIND','UNCLEAR','OFFER']) {
    let searches=0
    const result=await runInterview({...base,facts:prior,requestId:'t2',locationAllowed:true},
      async()=>envelope({...task,intent,reply,missing:[''],services:[{ref:99999}],clear:['title'],changedStops:[1]}),undefined,async()=>{searches++;return 'missing'})
    assert.equal(result.source,'GEMINI')
    assert.equal(result.reply,reply)
    assert.equal(result.status,'ASK')
    assert.equal(searches,0)
    assert.deepEqual(result.facts,{...prior,intent})
  }
  const mismatch=await respond({...job,intent:'REQUEST',reply:'Otvorite zadatak.'},{role:'WORKER'})
  assert.equal(mismatch.status,'ASK')
  assert.deepEqual(mismatch.facts.services,[])
  await assert.rejects(runInterview(base,async()=>envelope({...task,intent:undefined})),/INCOMPLETE_FIELDS/)
})

test('an explicit outstanding question is not a pure aside, even if marked TALK',async()=>{
  for(const role of ['NEED','WORKER'] as const) {
    const need=role==='NEED'
    const input={role,businessEnabled:true}
    const ready=await respond(need?task:job,input)
    const missing=[need?'time':'capacity']
    const reply=need?'Koji termin Vam odgovara?':'Kako nudite tu uslugu?'
    const result=await respond({intent:'TALK',status:'ASK',reply,missing,...(need?{task:null}:{profile:null})},
      {...input,facts:ready.facts})
    assert.equal(result.status,'ASK')
    assert.equal(result.reply,reply)
    assert.deepEqual(result.missing,missing)
    assert.deepEqual(result.facts,{...ready.facts,intent:'TALK'})
  }
})

test('a person offering a budget for hired help is not routed as a worker by keyword',async()=>{
  const result=await respond(task,{text:'Moler sam, nudim 6000 da mi neko okreči hodnik.'})
  assert.equal(result.status,'READY')
  assert.equal(result.facts.intent,'REQUEST')
  assert.equal(result.facts.price?.minor,600000)
})

test('the model selects one main service from the full tree, the other actions survive as details',async()=>{
  const text='Treba mi da mi dovezu, unesu i sastave ormar.'
  const title='Prevoz, unošenje i sklapanje ormara'
  const description='Potrebno je da ista osoba preuzme ormar, preveze ga, unese na drugi sprat bez lifta i sastavi ga.'
  const request=modelRequest({...base,text}).request
  const {count,rows}=treeOf(request)
  assert.equal(count,rows.length)
  for(const label of ['Sastavljanje nameštaja','Prevoz nameštaja']) {
    const {facts}=await respond({...task,title,description,places:['Novi Sad','Novi Sad'],
      services:[{ref:ref(label),modes:['ON_SITE'],path:[]}]},{text})
    assert.equal(facts.services.length,1)
    assert.equal(facts.services[0].label,label)
    assert.equal(facts.description,description)
    assert.ok(rows.some(row=>row[0]===ref(label)))
  }
})

test('optional blanks cannot erase published facts or waive validation of non-empty changes',async()=>{
  const initial=(await respond(task)).facts
  const next=await respond({title:' ',description:null,payment:{},time:{from:'',until:null},places:[],
    services:[],clear:[''],missing:['','duration'],duration:{minutes:0}},{facts:initial})
  assert.deepEqual(next.facts,initial)
  assert.deepEqual(next.missing,['duration'])
  await assert.rejects(respond({people:0}),/INVALID_MODEL_RESPONSE/)
  await assert.rejects(respond({payment:{unknown:null}}),/INVALID_MODEL_RESPONSE/)
  await assert.rejects(respond({inventedField:''}),/INVALID_MODEL_RESPONSE/)
  await assert.rejects(respond({services:[{parent:0,path:[],modes:['ON_SITE']}]}))
  const previous=(await respond(job,{role:'WORKER'})).facts
  const worker=await respond({bio:'',excludedRefs:[],places:[]},{role:'WORKER',facts:previous})
  assert.deepEqual(worker.facts,previous)
})

test('the assistant can wait for an address, then ask its next question only after pin confirmation',async()=>{
  const next='Da li odgovara da majstor donese boju?'
  const city=await respond({reply:{action:'DETAIL',stops:[{city:'Novi Sad'}],next:'details',question:'Gde tačno u Novom Sadu?'},
    services:task.services},{requestId:'city'})
  assert.equal(city.facts.afterMap,undefined)
  const pin=await respond({reply:{action:'PICK',stops:[{city:'Novi Sad'}],next:'details',question:'Pogledajte lokaciju na mapi.'},missing:['pin','price']},
    {facts:city.facts,text:'Ne znam tačno, Detelinara.',requestId:'pin'})
  assert.deepEqual(pin.facts.mapNext,{turnId:'pin',topic:'details'})
  assert.equal(pin.facts.afterMap,undefined)
  delete pin.facts.mapNext
  pin.facts.afterMap={turnId:'pin',reply:next}
  const context=(count:number)=>contextOf(modelRequest({...base,facts:pin.facts,confirmedPlaces:count}).request)
  assert.equal(context(0).lastQuestionAfterMap,undefined)
  assert.equal(context(1).lastQuestionAfterMap,next)
  const answer=await respond({reply:'Kada Vam odgovara?'},{facts:pin.facts,confirmedPlaces:1,text:'Da.',requestId:'reply'})
  assert.equal(answer.facts.afterMap?.reply,next)
  assert.equal(contextOf(modelRequest({...base,facts:answer.facts,confirmedPlaces:1}).request).lastQuestionAfterMap,undefined)
  const changed=await respond({places:['Beograd']},{facts:answer.facts,confirmedPlaces:1,requestId:'changed'})
  assert.equal(changed.facts.afterMap,undefined)
})

test('a blocked model candidate is never accepted even with STOP and valid JSON',async()=>{
  const data=envelope(task)
  const blocked={...data,candidates:[{...data.candidates[0],safetyRatings:[{blocked:true}]}]}
  let calls=0
  await assert.rejects(runInterview(base,async()=>blocked,()=>{calls++}),/CONTENT_REVIEW/)
  assert.equal(calls,1)
})

test('dance lessons can await a mode without a budget or a date, then accept explicit choices',async()=>{
  const text='Trebaju mi casovi latino plesa za mene i devojku'
  const input={text,history:[{role:'assistant' as const,text:'Kako mogu da pomognem?'}]}
  const lessons=ref('Časovi plesa')
  const reply='Da li želite časove uživo ili na daljinu?'
  for (const modes of [[],['ON_SITE','REMOTE']]) {
    const ask=await respond({reply,services:[{ref:lessons,modes}],missing:['mode','payment','time']},input)
    assert.equal(ask.reply,reply)
    assert.deepEqual(ask.facts.services[0]?.modes,[])
    assert.equal(ask.facts.priceMode,undefined)
    assert.equal(ask.facts.schedule,undefined)
    const picked=await respond({services:[{ref:lessons,modes:['REMOTE']}],payment:{mode:'OFFERS'},time:{kind:'FLEXIBLE'}},
      {text:'Onda preko video poziva. Kada god mogu, neka sami predlože koliko bi to koštalo.',facts:ask.facts})
    assert.deepEqual(picked.facts.services[0]?.modes,['REMOTE'])
    assert.equal(picked.facts.priceMode,'OFFERS')
    assert.equal(picked.facts.schedule?.kind,'FLEXIBLE')
    const detail=await respond({time:null,payment:null,description:'Želimo da naučimo osnovne korake u paru.'},
      {text:'Oboje smo početnici',facts:picked.facts})
    assert.deepEqual(detail.facts.schedule,picked.facts.schedule)
    assert.equal(detail.facts.priceMode,'OFFERS')
  }
  const schema=modelRequest({...base,...input}).request.generationConfig.responseJsonSchema as any
  assert.deepEqual(schema.required,['intent','task','status','reply'])
  const changes=schema.properties.task
  assert.deepEqual(changes.type,['object','null'])
  assert.deepEqual(changes.properties.duration.type,['object','null'])
  const choices=changes.properties.time.anyOf
  type Option={type:string,properties?:{kind:{enum:string[]}},required:string[],additionalProperties:boolean}
  const byKind=(key:string)=>choices.find((item:Option)=>item.properties?.kind.enum[0]===key)
  // The order of JSON alternatives can change without dropping support
  // for incomplete tasks. Check each branch by its meaning.
  assert.equal(choices.length,4)
  assert.equal(choices.filter((item:Option)=>item.type==='null').length,1)
  const deadline=byKind('DEADLINE'),fixed=byKind('FIXED_WINDOW')
  assert.deepEqual(byKind('FLEXIBLE').required,['kind'])
  assert.deepEqual(deadline.required,['kind','until'])
  assert.deepEqual(fixed.required,['kind','from'])
  assert.equal(deadline.additionalProperties,false)
  assert.equal(changes.properties.services.maxItems,1)
  const [local,remote]=changes.properties.services.items.anyOf
  for(const row of [local,remote]) {
    const service=row.properties
    assert.ok(service.ref && service.newLevels && !('parent' in service))
    // Find the closest usable category before proposing any missing levels.
    assert.deepEqual(Object.keys(service).slice(0,2),['ref','newLevels'])
    assert.deepEqual(row.required.slice(0,2),['ref','newLevels'])
    assert.equal(service.newLevels.maxItems,8)
    assert.ok(row.required.includes('newLevels') && row.required.includes('modes'))
    assert.equal(row.additionalProperties,false)
    assert.equal(service.modes.maxItems,1)
  }
  assert.deepEqual(local.properties.modes.items.enum,['ON_SITE'])
  assert.ok(!('handoff' in local.properties) && !('ship' in local.properties) && !('exchangeCity' in local.properties))
  assert.deepEqual(remote.properties.modes.items.enum,['REMOTE'])
  assert.equal(remote.properties.modes.minItems,1)
  const handoff=remote.properties.handoff
  assert.equal(handoff.type,'object')
  assert.deepEqual(handoff.required,['ship','exchangeCity'])
  assert.equal(handoff.properties.ship.type,'boolean')
  assert.deepEqual(handoff.properties.exchangeCity.type,['string','null'])
  assert.equal(handoff.additionalProperties,false)
  assert.ok(!('ship' in remote.properties) && !('exchangeCity' in remote.properties))
  assert.ok(!JSON.stringify(schema.properties).includes('"quote"'))
  assert.ok(!schema.required.includes('payment'))
  const [unchanged,offers,price]=changes.properties.payment.anyOf
  assert.equal(unchanged.type,'null')
  assert.deepEqual(offers.properties.mode.enum,['OFFERS'])
  assert.deepEqual(Object.keys(offers.properties),['mode'])
  assert.equal(offers.additionalProperties,false)
  assert.deepEqual(price.properties.mode.enum,['MY_PRICE'])
  assert.ok(price.required.includes('currency'))
  assert.equal(price.properties.minor.minimum,1)
  assert.ok(!('quote' in price.properties))
  const work=modelRequest({...base,role:'WORKER'}).request.generationConfig.responseJsonSchema as any
  assert.deepEqual(work.required,['intent','profile','status','reply'])
  assert.ok(!work.properties.profile.required?.includes('services'))
  assert.deepEqual(work.properties.profile.properties.places.items,{type:'string'})
  assert.equal(work.properties.profile.properties.services.items.properties.modes.maxItems,2)
  assert.equal(work.properties.profile.properties.services.maxItems,undefined)
})

test('a mode-only edit preserves the selected leaf without preventing a later change of service',async()=>{
  const parent=ref('Časovi plesa')
  const path=[{kind:'SERVICE',label:'Časovi latino plesa'}]
  const mode={services:[{modes:['ON_SITE'],path:[]}],places:['Novi Sad']}
  await assert.rejects(respond(mode),/INVALID_MODEL_RESPONSE/)
  for (const service of [{ref:parent,path},{ref:parent}]) {
    const first=await respond({services:[{...service,modes:[]}]})
    const next=await respond(mode,{facts:first.facts,text:'Uživo u Novom Sadu'})
    assert.deepEqual(next.facts.services,[{...first.facts.services[0],modes:['ON_SITE']}])
    const details=await respond({duration:null,places:['Novi Sad']},{facts:next.facts})
    assert.deepEqual(details.facts.services,next.facts.services)
    const changed=await respond({services:[{ref:ref('Časovi engleskog jezika'),modes:['REMOTE']}],clear:['places']},
      {facts:details.facts,text:'Zapravo su mi potrebni časovi engleskog na daljinu.'})
    assert.equal(changed.facts.services[0]?.label,'Časovi engleskog jezika')
  }
  const wall=await respond(task)
  await assert.rejects(respond({services:[{modes:['REMOTE']}]},{facts:wall.facts}),/INVALID_MODEL_RESPONSE/)
})

test('a mode-only edit retains the original transfer for a remote workshop, but not for home visits',async()=>{
  const proposed={ref:ref('Popravka odeće'),modes:['REMOTE'],handoff:{ship:true,exchangeCity:'Novi Sad'}}
  const saved=await respond({services:[proposed]})
  const again=await respond({services:[{modes:['REMOTE']}]},{facts:saved.facts})
  assert.deepEqual(again.facts.services,saved.facts.services)
  const local=await respond({services:[{modes:['ON_SITE']}]},{facts:again.facts})
  assert.equal(local.facts.services[0]?.handoff,undefined)
})

test('draft wording cannot initiate a location lookup or trigger a fresh model turn',async()=>{
  const privateText='Bulevar Izmišljeni 71'
  for (const field of ['title','description'] as const) {
    const draft=await respond({[field]:privateText})
    assert.equal(draft.facts[field],privateText)
    assert.equal(draft.facts.mapRequest,undefined)
  }
})

test('a proposed profile correction stays in the conversation until accepted', async()=>{
  const original='Radim u celoj Vojvodini. Donosim svoj alat.'
  const suggestion='Donosim svoj alat.'
  const question='Da li Vam odgovara kraći opis?'
  const reply=suggestion+'\n\n'+question
  const role='WORKER' as const
  const prior=(await respond({...job,bio:{action:'WRITE',text:original}},{role})).facts
  const first=await respond({status:'READY',services:[],places:['Novi Sad'],bio:{action:'SUGGEST',text:suggestion},reply:question},
    {role,facts:prior,text:'Sada radim samo u Novom Sadu.'})
  assert.equal(first.reply,reply)
  assert.equal(first.facts.bio,original)
  assert.equal(first.facts.bioSuggestion,suggestion)
  assert.deepEqual(first.facts.areas,['Novi Sad'])
  assert.deepEqual(first.facts.services,prior.services)
  const current={...base,role,facts:first.facts,text:'Može, upišite taj opis.',
    history:[{role:'user' as const,text:'Sada radim samo u Novom Sadu.'},{role:'assistant' as const,text:reply}]}
  const empty=modelRequest({...base,role}).request.generationConfig.responseJsonSchema as any
  assert.ok(empty.properties.profile.properties.services.items.required.includes('ref'))
  assert.ok(!('replaceIndex' in empty.properties.profile.properties.services.items.properties))
  assert.ok(!('removeIndices' in empty.properties.profile.properties))
  const {request}=modelRequest(current)
  for(const previewQuestion of [true,false]) {
    const schema=modelRequest({...current,previewQuestion}).request.generationConfig.responseJsonSchema as any
    const delta=schema.properties.profile
    assert.ok(!delta.required?.includes('bio'))
    assert.ok(!delta.required?.includes('services'))
    const last=prior.services.length-1
    for(const row of delta.properties.services.items.anyOf)
      assert.equal(row.properties.replaceIndex.maximum,last)
    assert.equal(delta.properties.removeIndices.items.maximum,last)
    assert.equal(delta.properties.removeIndices.maxItems,prior.services.length)
    const [unchanged,edit]=delta.properties.bio.anyOf
    assert.deepEqual(unchanged.properties.action.enum,['ACCEPT','SKIP'])
    assert.ok(!('text' in unchanged.properties))
    assert.deepEqual(edit.properties.action.enum,['WRITE','SUGGEST'])
    assert.deepEqual(edit.required,['action','text'])
    assert.deepEqual(Object.keys(schema.properties),['intent','profile','status','reply','missing'])
  }
  const state=contextOf(request)
  assert.equal(state.known.bio,original)
  assert.deepEqual(state.known.places,['Novi Sad'])
  assert.equal(request.contents.at(-2)?.parts[0]?.text,reply)
  assert.equal(JSON.stringify(request.systemInstruction).includes(original),false)
  const accepted=await respond({status:'READY',services:[],places:[],bio:{action:'ACCEPT'}},current)
  assert.equal(accepted.facts.bio,suggestion)
  assert.equal(accepted.facts.bioSuggestion,undefined)
  assert.deepEqual(accepted.facts.territoryIds,first.facts.territoryIds)
  const declined=await respond({status:'READY',services:[],places:[],bio:{action:'SKIP'}},{...current,text:'Ne menjajte opis.'})
  assert.equal(declined.facts.bio,original)
  assert.equal(declined.facts.bioSuggestion,undefined)
  assert.deepEqual(declined.facts.services,first.facts.services)
  const ownCopy=await respond({status:'READY',services:[],places:[],bio:{action:'WRITE',text:'kontakt@example.org'}},current)
  assert.equal(ownCopy.facts.bio,'kontakt@example.org')
  assert.equal(first.facts.bio,original)
  for (const bio of [suggestion,{action:'SUGGEST'},{action:'WRITE'}])
    await assert.rejects(respond({status:'READY',services:[],places:[],bio},current))
  const removed=await respond({bio:{action:'SKIP'},clear:['bio']},{...current,text:'Uklonite opis.'})
  assert.equal(removed.facts.bio,undefined)
})
