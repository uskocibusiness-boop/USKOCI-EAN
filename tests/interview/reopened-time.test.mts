import test from 'node:test'
import assert from 'node:assert/strict'
import { runInterview, type InterviewInput } from '../../supabase/functions/_shared/interview/index.ts'
import { base, contextOf, envelope, respond, task } from './dialogue.mts'
import { checkedDecision } from './schema.mts'

const ask={intent:'REQUEST',status:'ASK',reply:'Koje vreme Vam sada odgovara?'}
const day='2026-12-24T'
const old={kind:'FIXED_WINDOW',from:day+'09:00',until:day+'14:00'}
const first=()=>respond({...task,time:old,duration:{minutes:20}})
function step(input:InterviewInput, changes:object) {
  return runInterview(input,async req=>envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...ask,...changes})))
}

test('a missing bound uses the same representation on introduction and revision, while required values stay required',async()=>{
  const {facts}=await first()
  for(const input of [base,{...base,facts}]) {
    const open=await step(input,{time:{kind:'FLEXIBLE',from:null,until:null}})
    assert.deepEqual(open.facts.schedule,{kind:'FLEXIBLE'})
    const start=await step(input,{time:{kind:'FIXED_WINDOW',from:old.from,until:null}})
    assert.equal(start.facts.schedule?.startsAt,'2026-12-24T08:00:00.000Z')
    assert.equal(start.facts.schedule?.endsAt,undefined)
    await assert.rejects(step(input,{time:{kind:'FIXED_WINDOW',from:null,until:null}}),/no matching branch/)
    await assert.rejects(step(input,{time:{kind:'DEADLINE',until:null}}),/no matching branch/)
  }
})

test('adding a second bound preserves the first one, including partial responses in the older format',async()=>{
  const range={kind:'FLEXIBLE',from:'2026-12-24',until:'2026-12-28'}
  const expected={kind:'FLEXIBLE',startsAt:'2026-12-23T23:00:00.000Z',endsAt:'2026-12-28T23:00:00.000Z'}
  for (const [a,b] of [['from','until'],['until','from']] as const) {
    const {facts}=await respond({...task,time:{kind:range.kind,[a]:range[a]}})
    const add={kind:range.kind,[b]:range[b]}
    const input={...base,facts}
    await assert.rejects(step(input,{time:add}),/no matching branch/)
    assert.deepEqual((await step(input,{time:range})).facts.schedule,expected)
    assert.deepEqual((await respond({time:add},input)).facts.schedule,expected)
    assert.deepEqual((await step(input,{time:null})).facts.schedule,facts.schedule)
    assert.deepEqual((await step(input,{time:{...range,[a]:null}})).facts.schedule,
      {kind:range.kind,...(b==='from'?{startsAt:expected.startsAt}:{endsAt:expected.endsAt})})
  }
  const {facts}=await first()
  const input={...base,facts}
  const edit=await respond({time:{kind:old.kind,from:day+'10:00'}},input)
  assert.equal(edit.facts.schedule?.endsAt,facts.schedule?.endsAt)
  assert.equal(edit.facts.schedule?.startsAt,'2026-12-24T09:00:00.000Z')
  const deadline=await step(input,{time:{kind:'DEADLINE',until:range.until}})
  assert.deepEqual(deadline.facts.schedule,{kind:'FLEXIBLE',endsAt:expected.endsAt})
})

test('the model can already ask for a new slot while saving new work duration, with no hidden clear or early publication',async()=>{
  const {facts}=await first()
  for(const [minutes,now,section] of [[90,'2026-12-25T07:00:00Z','schedulePast'],[360,base.now,'durationWindow']] as const){
    const input={...base,facts,now,text:'Trajanje se promenilo, termin ćemo pomeriti.'}
    const update={duration:{minutes}}
    await assert.rejects(step(input,update),{section})
    const pending=await step(input,{...update,missing:['time']})
    assert.equal(pending.status,'ASK')
    assert.equal(pending.facts.durationMinutes,minutes)
    assert.deepEqual(pending.facts.schedule,facts.schedule)
    const next={...input,facts:pending.facts}
    await assert.rejects(step(next,{status:'READY'}),{section})
    const fixed=await step({...next,text:'Odgovara subota od osam do šest uveče.'},
      {status:'READY',time:{kind:'FIXED_WINDOW',from:'2026-12-26T08:00',until:'2026-12-26T18:00'}})
    assert.equal(fixed.status,'READY')
    assert.equal(fixed.facts.durationMinutes,minutes)
  }
})

test('asking about the prior duration can accompany a shorter slot but cannot bypass checks on an explicitly invalid slot',async()=>{
  const input={...base,facts:(await first()).facts,text:'Imam vremena samo od 12 do 12 i 10.'}
  const time={kind:'FIXED_WINDOW',from:day+'12:00',until:day+'12:10'}
  const update={time,missing:['duration'],reply:'Koliko vremena sada treba za rad?'}
  await assert.rejects(step(input,{...update,time:{...time,until:day+'11:00'}}),{section:'scheduleOrder'})
  for (const topic of ['time','duration']) {
    const reopened=await step(input,{...update,missing:[topic],duration:{minutes:25}})
    assert.equal(reopened.status,'ASK')
    assert.equal(reopened.facts.durationMinutes,25)
    assert.equal(reopened.facts.schedule?.endsAt,'2026-12-24T11:10:00.000Z')
    await assert.rejects(step({...input,facts:reopened.facts},{status:'READY'}),{section:'durationWindow'})
    const resolved=await step({...input,facts:reopened.facts},{status:'READY',time:old})
    assert.equal(resolved.facts.durationMinutes,25)
  }
  await assert.rejects(step(input,{...update,missing:['payment'],duration:{minutes:25}}),{section:'durationWindow'})
  const pending=await step(input,update)
  assert.equal(pending.status,'ASK')
  assert.equal(pending.facts.durationMinutes,20)
  const next={...input,facts:pending.facts,text:'Dovoljno je deset minuta.'}
  await assert.rejects(step(next,{status:'READY'}),{section:'durationWindow'})
  const result=await step(next,{duration:{minutes:10},status:'READY'})
  assert.equal(result.facts.durationMinutes,10)
  assert.equal(result.facts.schedule?.endsAt,'2026-12-24T11:10:00.000Z')
})

test('either topic retains a first conflicting duration until the user resolves the pair',async()=>{
  const time={kind:'FIXED_WINDOW',from:day+'09:00',until:day+'09:30'}
  const {durationMinutes:_,schedule:__,...saved}=(await first()).facts
  for (const topic of ['duration','time']) for (const split of [false,true]) {
    const facts=split ? (await step({...base,facts:saved,text:'U četvrtak između devet i pola deset.'},{time})).facts : saved
    const out=await step({...base,facts,text:split?'Treba nam ceo sat.':'Imamo pola sata od 9 u četvrtak, a za posao treba sat.'},
      {reply:'Posao traje duže od termina. Šta biste promenili?',missing:[topic],duration:{minutes:60},...(!split && {time})})
    assert.equal(out.facts.durationMinutes,60)
    assert.equal(out.facts.schedule?.endsAt,'2026-12-24T08:30:00.000Z')
    const next={...base,facts:out.facts}
    await assert.rejects(step(next,{status:'READY'}),{section:'durationWindow'})
    const end=await step({...next,text:'Onda imamo do deset.'},{status:'READY',time:{...time,until:day+'10:00'}})
    assert.equal(end.facts.durationMinutes,60)
    const shorter=await step({...next,text:'Zapravo dvadeset minuta.'},{status:'READY',duration:{minutes:20}})
    assert.equal(shorter.facts.durationMinutes,20)
    assert.deepEqual(shorter.facts.schedule,out.facts.schedule)
  }
})

test('a correction keeps one complete model reply, never a concatenation of two questions',async()=>{
  const input={...base,facts:(await first()).facts,previewQuestion:true}
  for (const [answer,expected] of [
    [' '+ask.reply,' '+ask.reply],
    ['\n'+ask.reply+' ','\n'+ask.reply+' '],
    ['Koji bi Vam dan odgovarao?', 'Koji bi Vam dan odgovarao?'],
  ] as const) {
    let calls=0
    const result=await runInterview(input,async req=>{
      calls++
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...ask,time:{...old,until:old.from}}))
    },undefined,undefined,feedback=>async req=>{
      calls++
      assert.equal(feedback.section,'scheduleOrder')
      assert.equal(contextOf(req).deliveredQuestion,ask.reply)
      return envelope(checkedDecision(req.generationConfig.responseJsonSchema,{...ask,reply:answer,missing:['time']}))
    },()=>ask.reply)
    assert.equal(result.reply,expected)
    assert.equal(calls,2)
  }
})
