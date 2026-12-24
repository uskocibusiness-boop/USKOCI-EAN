import assert from 'node:assert/strict'
import test from 'node:test'
import {runInterview} from '../../supabase/functions/_shared/interview/index.ts'
import {modelRequest} from '../../supabase/functions/_shared/interview/gemini.ts'
import {assertSchema} from './schema.mts'
import {base,contextOf,envelope,ref,respond,task} from './dialogue.mts'

const day='2026-12-24T'
const initial=()=>respond({...task,duration:{minutes:20},time:{kind:'FLEXIBLE',from:day+'09:00',until:day+'13:00'}})
const quote={mode:'MY_PRICE',currency:'RSD',minor:150000,basis:'TOTAL'}
const period={kind:'FLEXIBLE',from:day+'10:00',until:day+'13:00'}
const edit={services:[],payment:quote,time:period,duration:{minutes:30}}
const asker={intent:'REQUEST',status:'ASK',reply:'Možemo li da proverimo još jedan uslov?',task:[{time:period},{payment:quote},{duration:edit.duration},{services:[]}]}

test('a clarification topic does not silently undo simultaneous edits to time, cost or duration',async()=>{
  for (const key of ['time','payment','duration']) {
    const {facts}=await initial()
    const input={...base,facts,text:'Od deset umesto od devet, kraj isti. Pola sata posla, 1.500 dinara ukupno.'}
    const updated=await runInterview(input,async request=>{
      const proposal={...asker,missing:[key]}
      assertSchema(request.generationConfig.responseJsonSchema,proposal)
      return envelope(proposal)
    })
    assert.equal(updated.facts.price?.minor,150000)
    assert.equal(updated.facts.durationMinutes,30)
    const {known}=contextOf(modelRequest({...input,facts:updated.facts}).request)
    assert.deepEqual(known.time,period)
    assert.deepEqual(known.duration,edit.duration)
    assert.deepEqual(known.payment,quote)
    assert.equal('durationMinutes' in known,false)
    assert.equal(updated.status,'ASK')
    assert.deepEqual(updated.missing,[key])
  }
})

test('after a pin the assistant can accept the time and ask about budget, or the reverse, without sending any default',async()=>{
  const {facts}=await initial()
  delete facts.price
  delete facts.priceMode
  delete facts.schedule
  delete facts.description
  delete facts.title
  delete facts.durationMinutes
  const input={...base,facts,confirmedPlaces:1,locationAllowed:true,text:'Od 10 do 13.'}
  const accept=async (update:object,question:string,missing:string)=>runInterview({...input,text:missing==='time'?'Ukupno 1.500 dinara.':input.text},async request=>{
    const answer={intent:'REQUEST',task:[update],reply:question,status:'ASK',missing:[missing]}
    assertSchema(request.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  const timed=await accept({time:period},'Imate li budžet ili želite ponude?','payment')
  assert.equal(timed.facts.priceMode,undefined)
  assert.ok(timed.facts.schedule)
  const priced=await accept({payment:quote},'Kada Vam odgovara?','time')
  assert.equal(priced.facts.schedule,undefined)
  assert.equal(priced.facts.price?.minor,quote.minor)
})

test('a changed interval accounts for both bounds, an unrelated change need not send time',async()=>{
  const {facts}=await initial()
  const input={...base,facts}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  const one=(time:unknown)=>({...asker,task:[{time}]})
  const start={kind:'FIXED_WINDOW',from:period.from}
  assert.throws(()=>assertSchema(schema,one(start)))
  assertSchema(schema,one({...start,until:null}))
  assertSchema(schema,{...asker,task:[{payment:quote}]})
  const withoutEnd=await runInterview(input,async()=>envelope(one({...start,until:null})))
  assert.equal(withoutEnd.facts.schedule?.endsAt,undefined)
  assert.equal(withoutEnd.facts.schedule?.startsAt,'2026-12-24T09:00:00.000Z')
  const next=await runInterview(input,async()=>envelope({...asker,task:{payment:quote}}))
  assert.deepEqual(next.facts.schedule,facts.schedule)
})

test('changing a location and price together is one actionable search, never a ready prose-only move',async()=>{
  const {facts}=await initial()
  const input={...base,text:'Sada je kod SPENS-a. Neka mi se jave sa ponudama.',facts,
    requestId:'move',locationAllowed:true,confirmedPlaces:1}
  const wire={intent:'REQUEST',status:'READY',task:[{payment:{mode:'OFFERS'}}]}
  const bad={...wire,reply:'Nova lokacija je spremna.',changedStops:[1]}
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  assert.throws(()=>assertSchema(schema,bad))
  await assert.rejects(runInterview(input,async()=>envelope(bad)),{section:'mapStops'})
  let searches=0
  const output=await runInterview(input,async()=>{
    const next={...wire,reply:{action:'SEARCH',stops:[{city:'Novi Sad',lookup:{phrase:'SPENS'}}],
      next:'READY',changedStops:[1]}}
    assertSchema(schema,next)
    return envelope(next)
  },undefined,async query=>{
    searches++
    assert.equal(query,'SPENS, Novi Sad')
    return {resolutionId:'proof',placeId:'place',city:'Novi Sad',area:null,latitude:45,longitude:20}
  },undefined,undefined,async event=>{
    assert.equal(event.result,'found')
    return 'Da li je to mesto?'
  })
  assert.equal(searches,1)
  assert.equal(output.facts.priceMode,'OFFERS')
  assert.equal(output.facts.price,undefined)
  assert.deepEqual(output.facts.locationChange?.stops,[1])
  assert.equal(output.facts.mapRequest?.turnId,'move')
})

test('a second message can refine the service, add the first price and time in either order and keep the scope',async()=>{
  const {facts}=await respond({services:[{ref:ref('Molerski radovi'),modes:['ON_SITE']}],scope:'Hodnik od 12 m².'})
  const input={...base,facts,text:'Samo krečenje hodnika. Raspolažem sa 1500 dinara. Od 10 do 13, pola sata rada.'}
  const detail={services:[{ref:ref('Krečenje zidova'),newLevels:[],modes:['ON_SITE']}]}
  const edits=[detail,{payment:quote},{time:period},{duration:edit.duration},{people:1}]
  for (const order of [edits,edits.slice().reverse()]) {
    let calls=0
    const result=await runInterview(input,async request=>{
      ++calls
      const decision={intent:'REQUEST',status:'ASK',task:order,missing:['places'],reply:'Gde se nalazi hodnik?'}
      assertSchema(request.generationConfig.responseJsonSchema,decision)
      return envelope(decision)
    })
    assert.equal(calls,1)
    assert.equal(result.facts.services[0]?.label,'Krečenje zidova')
    assert.equal(result.facts.scope,facts.scope)
    assert.equal(result.facts.price?.minor,quote.minor)
    assert.equal(result.facts.people,1)
    assert.equal(result.facts.durationMinutes,30)
    assert.deepEqual(contextOf(modelRequest({...input,facts:result.facts}).request).known.time,period)
  }
})

test('independent edits work in any order and a released deadline stays empty after reloading',async()=>{
  const before=await respond({...task,time:{kind:'DEADLINE',until:day+'15:00'},payment:{mode:'OFFERS'}})
  const input={...base,facts:before.facts,text:'Menja se obim. Sada treba troje ljudi. Mogu da ponudim 1.500 dinara ukupno i više ne žurim.'}
  const description='Treba mi krečenje celog hodnika.'
  const updates=[{people:3},{payment:quote},{time:{kind:'FLEXIBLE',from:null,until:null}},{description:[description],title:before.facts.title}]
  const schema=modelRequest(input).request.generationConfig.responseJsonSchema
  // Limiting the array to eight slots repeated every nested branch in
  // the provider grammar and made all completed edits fail before decoding.
  assert.equal('maxItems' in (schema.properties as {task:object}).task,false)
  const proposal=(ops:unknown)=>({intent:'REQUEST',status:'READY',task:ops,reply:'Pogledajte izmene.'})
  for(const order of [updates,updates.slice().reverse(),[...updates.slice(2),...updates.slice(0,2)]]) {
    const wire=proposal(order)
    assertSchema(schema,wire)
    const {facts}=await runInterview(input,async()=>envelope(wire))
    assert.deepEqual(facts.schedule,{kind:'FLEXIBLE'})
    assert.equal(facts.description,description)
    assert.equal(facts.people,3)
    assert.equal(facts.price?.minor,150000)
    const known=contextOf(modelRequest({...input,facts}).request).known
    assert.deepEqual(known.time,{kind:'FLEXIBLE'})
    assert.deepEqual(known.payment,quote)
  }
  assert.deepEqual(before.facts.schedule,{kind:'FLEXIBLE',endsAt:day+'14:00:00.000Z'})
  for(const ops of [[],[{people:1,time:period}],[{reply:'Nije polje'}], [{status:'READY'}]]) {
    assert.throws(()=>assertSchema(schema,proposal(ops)))
    await assert.rejects(runInterview(input,async()=>envelope(proposal(ops))),{section:'shape'})
  }
  for (const ops of [[{people:3},{people:1}], [...updates,{title:'Drugi naslov'}], [{description:['Prvi opis.']},...updates]]) {
    await assert.rejects(runInterview(input,async()=>envelope(proposal(ops))),{section:'shape'})
  }
  // An older one-field decision still decodes against an existing draft.
  const legacy=await runInterview(input,async()=>envelope(proposal([{description:[description]}])))
  assert.equal(legacy.facts.title,before.facts.title)
  assert.equal(legacy.facts.description,description)
})

test('narrowing an existing service and accepting a bio report a conflicting index precisely',async()=>{
  const work={...base,role:'WORKER' as const,businessEnabled:true}
  const offer={ref:ref('Časovi plesa'),modes:['ON_SITE'],capacity:'BUSINESS'}
  const prior=await respond({services:[offer],places:['Subotica']},work)
  const selection={...offer,replaceIndex:0,newLevels:['Časovi salse']}
  const bio={action:'WRITE',text:'Držim časove salse za početnike.'}
  const turn={...work,facts:prior.facts,text:'Odgovara opis. Samo salsu želim.',history:[
    {role:'user' as const,text:'Predložite opis.'},{role:'assistant' as const,text:bio.text}]}
  const wire=(profile:object)=>({intent:'OFFER',status:'READY',profile,reply:'Možete pregledati predlog.'})
  const contradictory=wire({services:[selection],removeIndices:[0],bio})
  const result=await runInterview(turn,async()=>envelope(contradictory),undefined,undefined,
    feedback=>async request=>{
      assert.equal(feedback.section,'offerIndex')
      assert.deepEqual(contextOf(request).correction,{section:'offerIndex',issue:'INVALID_MODEL_RESPONSE'})
      const fixed=wire({services:[selection],bio})
      assertSchema(request.generationConfig.responseJsonSchema,fixed)
      return envelope(fixed)
    })
  assert.equal(result.facts.services.length,1)
  assert.equal(result.facts.services[0]?.label,'Časovi salse')
  assert.equal(result.facts.services[0]?.capacity,'BUSINESS')
  assert.deepEqual(result.facts.areas,['Subotica'])
  assert.equal(result.facts.bio,bio.text)
  const accepted=await runInterview(turn,async request=>{
    const answer=wire({bio})
    assertSchema(request.generationConfig.responseJsonSchema,answer)
    return envelope(answer)
  })
  assert.deepEqual(accepted.facts.services,prior.facts.services)
  assert.equal(accepted.facts.bio,bio.text)
})
