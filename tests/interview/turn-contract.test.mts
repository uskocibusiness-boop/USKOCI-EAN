import {test} from 'node:test'
import assert from 'node:assert/strict'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {runInterview,type InterviewInput} from '../../supabase/functions/_shared/interview/index.ts'
import {base,contextOf,envelope} from './dialogue.mts'
import {checkedDecision} from './schema.mts'

const ask={intent:'REQUEST',status:'ASK',time:null,duration:null,title:null,description:null,
  payment:null,missing:[],reply:'Koji je sledeći korak?'}
const turn=(input:InterviewInput,output:object)=>runInterview(input,async request=>{
  return envelope(checkedDecision(request.generationConfig.responseJsonSchema,output))
})

test('provider schema represents a departure without inventing a return time',async()=>{
  const input={...base,text:'Sutra u devet, tamo sačekajte 15 minuta pa nazad.'}
  const time={kind:'FIXED_WINDOW',from:'2026-12-21T09:00'}
  const result=await turn(input,{...ask,time,missing:['places'],reply:'Odakle polazite i do kog mesta idete?'})
  assert.equal(result.facts.schedule?.startsAt,'2026-12-21T08:00:00.000Z')
  assert.equal(result.facts.schedule?.endsAt,undefined)
  assert.equal(result.facts.durationMinutes,undefined)
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  for (const bad of [{...ask,missing:['until']},{...ask,time:{kind:'FIXED_WINDOW'}},
    {...ask,time:{...time,from:42}}, {...ask,wrong:true},{...ask,reply:undefined}])
    assert.throws(()=>checkedDecision(schema,bad))
})

test('a withheld lookup never reappears through an old or planned question, but its topic is available',()=>{
  const afterMap={turnId:'prior',reply:'Kada Vam odgovara kod SPENS-a?',topic:'time'}
  const facts={services:[],locations:['Novi Sad'],afterMap}
  for (const confirmedPlaces of [0,1]) for (const locationAllowed of [true,false]){
    const input={...base,text:'Sutra oko tri.',requestId:'second',confirmedPlaces,facts,locationAllowed}
    const withheld=modelRequest({...input,canRepeatMapQuestion:false}).request
    const ctx=contextOf(withheld)
    assert.equal(ctx.plannedQuestion,undefined)
    assert.equal(ctx.lastQuestionAfterMap,undefined)
    assert.equal(ctx.afterMapTopic,confirmedPlaces?'time':undefined)
    assert.doesNotMatch(JSON.stringify(withheld.contents),/SPENS/i)
    const old={...facts,afterMap:{...afterMap,topic:'SPENS'}}
    assert.doesNotMatch(JSON.stringify(modelRequest({...input,facts:old,canRepeatMapQuestion:false}).request.contents),/SPENS/i)
    const allowed=contextOf(modelRequest({...input,canRepeatMapQuestion:true}).request)
    assert.equal(allowed.lastQuestionAfterMap,confirmedPlaces ? afterMap.reply : undefined)
    assert.equal(allowed.plannedQuestion,undefined)
    assert.deepEqual(facts.afterMap,afterMap)
  }
})

test('a withheld map topic cannot replace a newer visible question',()=>{
  const afterMap={turnId:'private',topic:'time',reply:'Secret landmark'}
  const input={...base,confirmedPlaces:1,locationAllowed:false,canRepeatMapQuestion:false,
    requestId:'next',facts:{services:[],locations:['City'],afterMap}}
  const history:InterviewInput['history']=[
    {role:'user',text:''},{role:'assistant',text:'',privateMap:true},
    {role:'user',text:'U nedelju'},{role:'assistant',text:'Koliko nudite?'},
  ]
  for (const n of [2,4]) {
    const {request}=modelRequest({...input,history:history.slice(0,n)})
    const data=contextOf(request)
    assert.equal(data.afterMapTopic,n===2?'time':undefined)
    assert.equal(data.lastQuestionAfterMap,undefined)
    assert.doesNotMatch(JSON.stringify(request.contents),/Secret landmark/)
  }
})

test('the same map follow-up in history is not promoted over a later question',()=>{
  const reply='Kada vam odgovara?'
  const afterMap={turnId:'chosen',reply,topic:'time'}
  const next='Koliko nudite?'
  for (const lead of ['', 'Ovde je mapa.\n']) {
    const history:InterviewInput['history']=[
      {role:'user',text:'Kod hale',sharedLocation:true},{role:'assistant',text:lead+reply},
      {role:'user',text:'U nedelju'},{role:'assistant',text:next},
    ]
    const input={...base,text:'Pošaljite ponude.',locationAllowed:true,canRepeatMapQuestion:true,
      confirmedPlaces:1,requestId:'next',facts:{services:[],locations:['Novi Sad'],afterMap}}
    for (const count of [2,4]) {
      const {request}=modelRequest({...input,history:history.slice(0,count)})
      assert.equal(contextOf(request).lastQuestionAfterMap,undefined)
      assert.equal(JSON.stringify(request.contents).split(reply).length,2)
      assert.equal(request.contents.at(-2)?.parts[0]?.text,count===4?next:lead+reply)
    }
    assert.equal(contextOf(modelRequest({...input,history:[]}).request).lastQuestionAfterMap,reply)
  }
})

test('an aside does not answer the actual question the user saw after the map',async()=>{
  const next='Koliko ljudi treba da pomogne?'
  const input={...base,requestId:'first',text:'Označiću sam.'}
  const pin=await turn(input,{...ask,missing:['people'],reply:{
    action:'PICK',stops:[{city:'Novi Sad'}],next:'people',question:'Potvrdite mesto.'}})
  assert.deepEqual(pin.facts.mapNext,{turnId:'first',topic:'people'})
  assert.equal(pin.facts.afterMap,undefined)
  delete pin.facts.mapNext
  pin.facts.afterMap={turnId:'first',topic:'people',reply:next}
  const confirmed={...base,confirmedPlaces:1,facts:pin.facts,requestId:'second',text:'Ko može da mi piše?'}
  const aside=await turn(confirmed,{...ask,intent:'TALK',reply:'Vi možete prvi da pišete iz prijave.'})
  const resume={...confirmed,facts:aside.facts,requestId:'third',text:'Dvoje.'}
  assert.equal(contextOf(modelRequest(resume).request).lastQuestionAfterMap,next)
  const answered=await turn(resume,{...ask,people:2,reply:'Koliki je budžet ili želite ponude?'})
  assert.equal(answered.facts.people,2)
  assert.equal(contextOf(modelRequest({...resume,facts:answered.facts}).request).lastQuestionAfterMap,undefined)
})

test('coverage repairs never ask a worker to edit a task route',()=>{
  const {request}=modelRequest({...base,role:'WORKER'},{issue:'INCOMPLETE_FIELDS',section:'places'})
  const hint=request.systemInstruction.parts.at(-1)!.text
  assert.doesNotMatch(hint,/map\.|lookup|SEARCH/)
  assert.match(hint,/područj/)
})

test('recent profile variants are not cut off at character 420; accepted text survives',async()=>{
  for (const length of [419,420,421]) {
    const bio='Radim sa drvetom. '.repeat(22).padEnd(length-12,'a')+' samo ručno.'
    assert.equal(bio.length,length)
    const history:InterviewInput['history']=[{role:'user',text:'Predloži tekst.'},
      {role:'assistant',text:bio},{role:'user',text:'I druga varijanta?'},{role:'assistant',text:'Druga verzija.'}]
    const input:InterviewInput={...base,role:'WORKER',history,text:'Prihvatam prvu.'}
    assert.equal(contextOf(modelRequest(input).request).history[1].text,bio)
    const result=await turn(input,{intent:'OFFER',status:'ASK',places:[],services:[],missing:['service'],
      reply:'Koje usluge nudite?',bio:{action:'WRITE',text:bio}})
    assert.equal(result.facts.bio,bio)
  }
})

test('a contact in private text gives the server no authority to infer publication intent',async()=>{
  const text='Možete me dobiti na primer@example.invalid, treba mi šest kutija.'
  const reply='Da li je važno da kutije budu iste veličine?'
  let calls=0
  const result=await runInterview({...base,text},async request=>{
    calls++
    const context=contextOf(request)
    assert.equal(context.text,text)
    assert.equal(context.redacted,undefined)
    assert.equal(context.currentTopic,undefined)
    assert.doesNotMatch(JSON.stringify(request.systemInstruction),/primer@example/)
    return envelope(checkedDecision(request.generationConfig.responseJsonSchema,{...ask,reply}))
  })
  assert.equal(calls,1)
  assert.equal(result.reply,reply)
  assert.equal(result.facts.description,undefined)
})

test('a question resolved before the pin is never displayed as conversation history',async()=>{
  const input={...base,text:'Označiću sam.',requestId:'a'}
  const pin=await turn(input,{...ask,missing:['people'],reply:{
    action:'PICK',stops:[{city:'Novi Sad'}],next:'people',question:'Označite mesto.'}})
  assert.equal(pin.facts.afterMap,undefined)
  assert.deepEqual(pin.facts.mapNext,{turnId:'a',topic:'people'})
  const price=await turn({...input,facts:pin.facts,requestId:'b',text:'Ukupno tri hiljade.'},
    {...ask,missing:['people'],payment:{mode:'MY_PRICE',currency:'RSD',minor:300000,basis:'TOTAL'}})
  assert.equal(price.facts.afterMap,undefined)
  assert.equal(price.facts.mapNext,undefined,'a later turn supersedes an unconfirmed follow-up')
  const two=await turn({...input,facts:price.facts,requestId:'c',text:'Potrebno je dvoje.'},
    {...ask,missing:['places'],people:2})
  assert.equal(two.facts.afterMap,undefined)
  assert.equal(two.facts.price?.minor,300000)
})

test('calendar days stay inclusive on a follow-up, not one day longer',async()=>{
  const time={kind:'FLEXIBLE',from:'2027-03-27',until:'2027-03-29'}
  const result=await turn({...base,text:'Od 27. do 29. marta.'},{...ask,time})
  assert.deepEqual(contextOf(modelRequest({...base,facts:result.facts}).request).known.time,time)
  const deadline={kind:'DEADLINE',until:'2027-10-31'}
  const last=await turn({...base,text:'Neka bude rok 31. oktobar.'},{...ask,time:deadline})
  assert.deepEqual(contextOf(modelRequest({...base,facts:last.facts}).request).known.time,deadline)
})

test('a correction contains the exact diagnostic without a bad patch, then retains all independent facts',async()=>{
  let attempts=0
  const from='2026-12-21T09:00'
  const input={...base,text:'Dolazak sutra u 9, ukupno 3000. Sačekajte me petnaest minuta.'}
  const data={...ask,reply:'Gde je polazak?',missing:['places'],description:'Potrebno je sačekati 15 minuta.',
    payment:{mode:'MY_PRICE',minor:300000,currency:'RSD',basis:'TOTAL'}}
  const fixed={kind:'FIXED_WINDOW',from}
  const out=await runInterview(input,async req=>{
    attempts++
    const invalid={...data,time:{...fixed,until:from}}
    return envelope(checkedDecision(req.generationConfig.responseJsonSchema,invalid))
  },undefined,undefined,feedback=>{
    assert.equal(feedback.section,'scheduleOrder')
    return async req=>{
      attempts++
      assert.equal(contextOf(req).text,input.text)
      assert.equal(contextOf(req).known.time,undefined)
      const valid={...data,time:fixed}
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,valid))
    }
  })
  assert.equal(attempts,2)
  assert.equal(out.facts.price?.minor,300000)
  assert.equal(out.facts.description,data.description)
  assert.equal(out.facts.durationMinutes,undefined)
  assert.equal(out.facts.schedule?.endsAt,undefined)
})

test('a legacy zero window does not stop an unrelated question or poison the next request',async()=>{
  const start='2026-12-21T08:00:00.000Z'
  const facts={services:[],schedule:{kind:'FIXED_WINDOW' as const,startsAt:start,endsAt:start}}
  const first=await turn({...base,facts,text:'Ko može da me kontaktira?'},{...ask,intent:'TALK',reply:'Možete prvi pisati iz prijave.'})
  assert.equal(first.facts.schedule?.startsAt,start)
  assert.equal(first.facts.schedule?.endsAt,undefined)
  assert.equal(facts.schedule.endsAt,start)
})
