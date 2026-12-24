import assert from 'node:assert/strict'
import test from 'node:test'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, ref, respond as malformed } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const task={
  title:'Krečenje zidova',description:'Potrebno je okrečiti hodnik od 12 m².',people:1,
  services:[{ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}],
  status:'READY',payment:{mode:'MY_PRICE',currency:'RSD',minor:600000,basis:'TOTAL'},time:{kind:'FLEXIBLE'},
}
const input={...base,facts:{services:[],locations:['Novi Sad']}}
const defaults={intent:'REQUEST',status:'ASK',reply:'Šta biste želeli da izmenite?',missing:[],
  title:null,description:null,duration:null,payment:null,time:null}

// These fixtures exercise the generated wire contract and its interpretation,
// not the quality of a live model. Invalid shapes are tested separately.
function respond(patch:Record<string,unknown>, changes:Partial<InterviewInput>={}) {
  return runInterview({...input,...changes},async request=>{
    const decision={...defaults,...patch}
    return envelope(checkedDecision(request.generationConfig.responseJsonSchema,decision))
  })
}

test('term flexibility comes from the model even when an utterance contains no timing keywords',async()=>{
  for(const text of ['Термин је флексибилан.', 'Fleksibilan sam.', 'Kada stignete.', 'Može.']){
    const result=await respond({...task,reply:'Zadatak je spreman za pregled.'},{text})
    assert.deepEqual(result.facts.schedule,{kind:'FLEXIBLE'})
    assert.equal(result.reply,'Zadatak je spreman za pregled.')
  }
})

test('an exact start can be kept during clarification and an optional end supplied later',async()=>{
  const reply='Da li imate određeni rok ili termin, ili ste fleksibilni?'
  const {time:_,...partial}=task
  const start=await respond({...partial,reply,status:'ASK',missing:['time']},{text:'Cena je fleksibilna.'})
  assert.equal(start.reply,reply)
  assert.equal(start.facts.schedule,undefined)
  const time={kind:'FIXED_WINDOW',from:'2026-12-21T09:00'}
  const schema=modelRequest({...input,facts:start.facts}).request.generationConfig.responseJsonSchema
  assert.throws(()=>checkedDecision(schema,{...defaults,time:{...time,until:'2026-12-21T10:00'},missing:['until']}),/missing\[0\] enum/)
  const known=await respond({time,missing:['details'],
    reply:'Da li treba zaštititi nameštaj?'},{facts:start.facts,text:'Sutra u devet.'})
  assert.equal(known.facts.schedule?.startsAt,'2026-12-21T08:00:00.000Z')
  const finished=await respond({status:'READY',time:{kind:'FIXED_WINDOW',from:'2026-12-21T09:00',until:'2026-12-21T12:00'}},
    {facts:known.facts,text:'Do podne.'})
  assert.equal(finished.facts.schedule?.endsAt,'2026-12-21T11:00:00.000Z')
})

test('inclusive calendar days in Belgrade have the right UTC bounds through daylight changes',async()=>{
  for(const [day,hours] of [['2026-12-25',24],['2027-03-28',23],['2027-10-31',25]] as const){
    const {facts}=await respond({...task,time:{kind:'FLEXIBLE',from:day,until:day}})
    const interval=facts.schedule!
    assert.equal(Date.parse(interval.endsAt!)-Date.parse(interval.startsAt!),hours*3600_000)
    assert.deepEqual(contextOf(modelRequest({...base,facts}).request).known.time,{kind:'FLEXIBLE',from:day,until:day})
  }
  const deadline=await respond({...task,time:{kind:'FLEXIBLE',until:'2027-01-02'}})
  assert.deepEqual(deadline.facts.schedule,{kind:'FLEXIBLE',endsAt:'2027-01-02T23:00:00.000Z'})
})

test('unknown offsets, gaps, repetitions, past deadlines and reversed intervals cannot be accepted silently',async()=>{
  for(const time of [
    {kind:'FLEXIBLE',until:'2026-12-18'}, {kind:'FLEXIBLE',from:'2027-02-29'},
    {kind:'FIXED_WINDOW',from:'2026-12-20T11:00',until:'2026-12-20T18:00'},
    {kind:'FIXED_WINDOW',from:'2026-12-21T11:00',until:'2026-12-21T09:30'},
    {kind:'FLEXIBLE',until:'2027-03-28T02:30'},{kind:'FLEXIBLE',until:'2027-10-31T02:30'},
    {kind:'FLEXIBLE',until:'2027-03-28T12:00Z'},
  ]) await assert.rejects(respond({...task,time},base))
  for (const time of [{kind:'UNKNOWN'},{kind:'FIXED_WINDOW',until:'2026-12-21T11:00'}])
    await assert.rejects(malformed({time}),{message:'INVALID_MODEL_RESPONSE',section:'schedule'})
})

test('only the model interprets duration, and omitted or pending terms stay open',async()=>{
  const reply='Da li imate određeni rok ili ste fleksibilni?'
  // The provider now reports just the open question. Older decisions with
  // several pending fields must still decode without inventing defaults.
  const text='Treba mi majstor za krečenje dnevne sobe u Novom Sadu.'
  const first=await malformed({...task,status:'ASK',reply,missing:['payment','time','duration'],
    duration:{minutes:480}},{...input,text})
  for (const [topic,field,val] of [
    ['payment','payment',task.payment],['time','time',task.time],['duration','duration',{minutes:480}],
  ] as const) {
    const pending=await respond({reply,missing:[topic],[field]:val},{text})
    assert.equal(pending.facts.priceMode,undefined)
    assert.equal(pending.facts.schedule,undefined)
    assert.equal(pending.facts.durationMinutes,undefined)
  }
  assert.equal(first.reply,reply)
  assert.deepEqual(first.facts.locations,['Novi Sad'])
  assert.equal(first.facts.schedule,undefined)
  assert.equal(first.facts.priceMode,undefined)
  assert.equal(first.facts.durationMinutes,undefined)
  const next=await respond({status:'ASK',reply,missing:['time'],duration:{minutes:120}},
    {text:'Računam od deset do podne za sam rad.',facts:first.facts})
  assert.equal(next.facts.durationMinutes,120)
  const later=await respond({status:'ASK',reply,missing:['time']},
    {text:'Za datum još nisam siguran.',facts:next.facts})
  assert.equal(later.facts.durationMinutes,120)
})

test('local zero seconds preserve the supplied minute and offsets or nonzero seconds are not guessed',async()=>{
  const when='2026-12-22T16:00'
  for (const suffix of ['',':00',':00.000']) {
    const d=await respond({...task,time:{kind:'FIXED_WINDOW',from:when+suffix,until:'2026-12-22T17:30'+suffix}})
    assert.equal(d.facts.schedule?.startsAt,'2026-12-22T15:00:00.000Z')
    assert.equal(d.facts.schedule?.endsAt,'2026-12-22T16:30:00.000Z')
  }
  for (const suffix of [':01',':00.0001',':00Z',':00+01:00','Z']) {
    await assert.rejects(respond({...task,time:{kind:'FLEXIBLE',until:when+suffix}}),
      {message:'INVALID_MODEL_RESPONSE',section:'schedule'})
  }
})

test('a deadline survives a new address and an offer in the same local clock, including daylight time',async()=>{
  for (const [until,utc] of [['2026-12-25T12:00','2026-12-25T11:00:00.000Z'],['2027-07-16T12:00','2027-07-16T10:00:00.000Z']]) {
    const first=await respond({...task,time:{kind:'DEADLINE',until}})
    const ctx=contextOf(modelRequest({...base,facts:first.facts}).request)
    assert.deepEqual(ctx.known.time,{kind:'DEADLINE',until})
    assert.deepEqual(first.facts.schedule,{kind:'FLEXIBLE',endsAt:utc})
    const change=await respond({time:null,reply:{action:'PICK',stops:[{city:'Beograd'}],next:'READY',question:'Označite mesto.'},
      payment:{mode:'OFFERS'}},{facts:first.facts})
    assert.deepEqual(change.facts.schedule,first.facts.schedule)
    assert.equal(change.facts.price,undefined)
    assert.equal(change.facts.priceMode,'OFFERS')
  }
  for (const time of [{kind:'DEADLINE'},{kind:'DEADLINE',from:'2026-12-23',until:'2026-12-25'}]) {
    await assert.rejects(malformed({time}),{message:'INVALID_MODEL_RESPONSE',section:'schedule'})
  }
})

const fixed={kind:'FIXED_WINDOW',from:'2026-12-21T09:00'}
const atNine={kind:'FIXED_WINDOW' as const,startsAt:'2026-12-21T08:00:00.000Z'}
const oneHour={...fixed,until:'2026-12-21T10:00'}
const hourly={...task.payment,basis:'HOURLY'}
const incomplete=(section:string)=>({message:'INCOMPLETE_FIELDS',section})

test('a ride with a fixed departure and a wait has neither an invented end nor an invented total duration',async()=>{
  const description='Potreban mi je prevoz, čekanje od 15 minuta i povratak.'
  const first=await respond({...task,services:[{ref:ref('Prevoz i selidbe'),newLevels:['Prevoz putnika'],modes:['ON_SITE']}],
    title:'Prevoz sa povratkom',description,status:'ASK',missing:['places'],time:fixed,
    reply:'Odakle krećete i kuda idete?'},{facts:{services:[]},text:'Sutra u 9 želim prevoz. Sačekajte me 15 minuta i vratite me. Ukupno 6.000 dinara.'})
  assert.deepEqual(first.facts.schedule,atNine)
  const route=await respond({reply:{action:'PICK',stops:[{city:'Novi Sad'},{city:'Futog'},{city:'Novi Sad'}],
    next:'READY',question:'Označite mesta na mapi.'}},
    {text:'Iz Novog Sada do Futoga, pa nazad u Novi Sad.',facts:first.facts,requestId:'ride-map'})
  assert.equal(route.status,'READY')
  assert.deepEqual(route.facts.locations,['Novi Sad','Futog','Novi Sad'])
  const changed=await respond({status:'READY',payment:{...task.payment,minor:700000},reply:'Cena je ažurirana.'},
    {text:'Ipak 7.000 ukupno.',confirmedPlaces:3,facts:route.facts})
  for (const {facts} of [first,route,changed]){
    assert.deepEqual(facts.schedule,atNine)
    assert.equal(facts.durationMinutes,undefined)
    assert.equal(facts.description,description)
  }
  assert.equal(route.facts.price?.minor,600000)
  assert.equal(changed.facts.price?.minor,700000)
  const later=await respond({status:'READY',time:oneHour},{text:'Završićemo u deset.',facts:changed.facts})
  assert.equal(later.facts.schedule?.endsAt,'2026-12-21T09:00:00.000Z')
  const flexible=await respond({...task,time:{...fixed,kind:'FLEXIBLE'}})
  assert.deepEqual(flexible.facts.schedule,{...atNine,kind:'FLEXIBLE'})
})

test('a new impossible interval is rejected in ASK and READY regardless of total duration',async()=>{
  for(const status of ['ASK','READY']) for (const duration of [null,{minutes:15},{minutes:30}]) {
    for (const until of [fixed.from,'2026-12-21T08:59'])
      await assert.rejects(respond({...task,status,time:{...fixed,until},duration}),incomplete('scheduleOrder'))
    await assert.rejects(respond({...task,status,time:{...fixed,from:'2026-12-20T13:00',until:'2026-12-20T14:00'},duration}),
      incomplete('schedulePast'))
    await assert.rejects(respond({...task,status,time:{...oneHour,from:'2026-12-21T09:02:01'},duration}),
      {message:'INVALID_MODEL_RESPONSE',section:'schedule'})
  }
  await assert.rejects(respond({...task,time:{kind:'DEADLINE',until:'2026-12-20T13:00'}}),incomplete('schedulePast'))
  await assert.rejects(respond({...task,time:{kind:'FLEXIBLE',from:'2026-12-25',until:'2026-12-24'}}),incomplete('scheduleOrder'))
})

test('hourly duration, missing duration and excessive duration have separate outcomes',async()=>{
  for(const time of [fixed,oneHour,{kind:'FLEXIBLE'}]) {
    const total=await respond({...task,time})
    assert.equal(total.facts.durationMinutes,undefined)
    const ask=await respond({...task,time,status:'ASK',payment:hourly,missing:['duration']})
    assert.equal(ask.facts.durationMinutes,undefined)
    await assert.rejects(respond({status:'READY'},{facts:ask.facts}),incomplete('durationRequired'))
    const confirmed=await respond({status:'READY',duration:{minutes:60}},{facts:ask.facts})
    assert.equal(confirmed.facts.durationMinutes,60)
  }
  const {facts}=await respond({...task,time:oneHour})
  for (const status of ['ASK','READY'])
    await assert.rejects(respond({status,duration:{minutes:61}},{facts}),incomplete('durationWindow'))
  await assert.rejects(malformed({duration:{minutes:0}}),{message:'INVALID_MODEL_RESPONSE',section:'duration'})
})

test('a stored zero window can recover without resending the whole task or losing a valid correction marked time',async()=>{
  const prior=await respond({...task,time:oneHour})
  const broken={...prior.facts,schedule:{...atNine,endsAt:atNine.startsAt}}
  assert.deepEqual(contextOf(modelRequest({...base,facts:broken}).request).known.time,fixed)
  for (const duration of [null,{minutes:15},{minutes:30}]) {
    const updated=await respond({status:'READY',duration},{facts:broken,text:'Vreme početka ostaje isto.'})
    assert.deepEqual(updated.facts.schedule,atNine)
    assert.equal(updated.facts.durationMinutes,duration?.minutes)
    assert.deepEqual(updated.facts.price,prior.facts.price)
  }
  const correction=await respond({time:oneHour,missing:['time'],people:2},{facts:broken,text:'Od devet do deset. Dve osobe.'})
  assert.deepEqual(correction.facts.schedule,prior.facts.schedule)
  assert.equal(correction.facts.people,2)
  assert.equal(broken.schedule.endsAt,atNine.startsAt)
  const waiting=await respond({time:fixed,missing:['time']},{text:'Početak u devet, ostalo još ne znam.'})
  assert.deepEqual(waiting.facts.schedule,atNine)
  const unresolved=await respond({time:{kind:'FLEXIBLE',from:null,until:null},missing:['time']},{facts:broken})
  assert.deepEqual(unresolved.facts.schedule,atNine)
  const cleared=await respond({clear:['schedule'],missing:['time']},{facts:broken})
  assert.equal(cleared.facts.schedule,undefined)
})

test('a calendar range stays inclusive for either spelling, wall-clock slots use actual elapsed time',async()=>{
  for (const text of ['Od ponedelja do srede.','Od ponedeljka do srede.']) {
    const result=await respond({...task,time:{kind:'FLEXIBLE',from:'2026-12-21',until:'2026-12-23'}},{text})
    assert.deepEqual(result.facts.schedule,{kind:'FLEXIBLE',startsAt:'2026-12-20T23:00:00.000Z',endsAt:'2026-12-23T23:00:00.000Z'})
    assert.deepEqual(contextOf(modelRequest({...base,facts:result.facts}).request).known.time,
      {kind:'FLEXIBLE',from:'2026-12-21',until:'2026-12-23'})
  }
  for (const [day,minutes] of [['2027-03-28',60],['2027-10-31',180]] as const) {
    const time={kind:'FIXED_WINDOW',from:day+'T01:30',until:day+'T03:30'}
    const {facts}=await respond({...task,time,duration:{minutes}})
    assert.equal(Date.parse(facts.schedule!.endsAt!)-Date.parse(facts.schedule!.startsAt!),minutes*60_000)
    await assert.rejects(respond({...task,time,duration:{minutes:minutes+1}}),incomplete('durationWindow'))
    await assert.rejects(respond({...task,time:{...time,from:day+'T02:30'}}),{message:'INVALID_MODEL_RESPONSE',section:'schedule'})
  }
})

test('the model resolves its own arithmetic error or asks about an explicit conflict, keeping the other details',async()=>{
  const time={kind:'FIXED_WINDOW',from:'2026-12-21T15:00',until:'2026-12-21T17:00'}
  for(const conflict of [false,true]){
    const text='Sutra od 15 do 17 trebaju mi dvojica za selidbu, za obojicu 5500 dinara.'+(conflict?' Biće tri sata rada.':'')
    const data={...defaults,people:2,time,duration:{minutes:180},payment:{mode:'MY_PRICE',currency:'RSD',minor:550000,basis:'TOTAL'},
      services:[{ref:ref('Prevoz robe'),modes:['ON_SITE'],newLevels:[]}],missing:['places']}
    let calls=0
    const proposal=(answer:object)=>(async (req:Parameters<typeof contextOf>[0])=>{
      calls++
      const ctx=contextOf(req)
      assert.equal(ctx.text,text)
      if(calls===2) assert.equal(ctx.correction.section,'durationWindow')
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,answer))
    })
    const clarification='Šta Vam više odgovara, da završimo do 17 ili da predvidimo tri sata za selidbu?'
    const fixed=await runInterview({...base,text},proposal(data),undefined,undefined,feedback=>{
      assert.deepEqual(feedback,{issue:'INCOMPLETE_FIELDS',section:'durationWindow'})
      return proposal({...data,duration:conflict?null:{minutes:120},missing:conflict?['duration']:['places'],
        reply:conflict?clarification:'Na kojoj je adresi preuzimanje?'})
    })
    assert.equal(calls,2)
    assert.equal(fixed.facts.people,2)
    assert.equal(fixed.facts.price?.minor,550000)
    assert.equal(fixed.facts.durationMinutes,conflict?undefined:120)
    assert.equal(fixed.facts.schedule?.startsAt,'2026-12-21T14:00:00.000Z')
    assert.equal(fixed.facts.schedule?.endsAt,'2026-12-21T16:00:00.000Z')
    if(conflict) assert.equal(fixed.reply,clarification)
  }
})
