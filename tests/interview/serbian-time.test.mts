import assert from 'node:assert/strict'
import test from 'node:test'
import { modelRequest } from '../../supabase/functions/_shared/interview/gemini.ts'
import {base,respond,task,contextOf} from './dialogue.mts'

test('term flexibility comes from the model even when an utterance contains no timing keywords',async()=>{
  for(const text of ['Термин је флексибилан.', 'Fleksibilan sam.', 'Kada stignete.', 'Može.']){
    const result=await respond({...task,reply:'Zadatak je spreman za pregled.'},{text})
    assert.deepEqual(result.facts.schedule,{kind:'FLEXIBLE'})
    assert.equal(result.reply,'Zadatak je spreman za pregled.')
  }
})

test('the provider can ask about timing once and later supply just the missing end',async()=>{
  const reply='Da li imate određeni rok ili termin, ili ste fleksibilni?'
  const {time:_,...partial}=task
  const start=await respond({...partial,reply,status:'ASK',missing:['time']},{text:'Cena je fleksibilna.'})
  assert.equal(start.reply,reply)
  assert.equal(start.facts.schedule,undefined)
  const known=await respond({time:{kind:'FIXED_WINDOW',from:'2026-12-21T09:00'},missing:['until'],
    reply:'Do kada treba da traje posao?'},{facts:start.facts,text:'Sutra u devet.'})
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
  }
  const deadline=await respond({...task,time:{kind:'FLEXIBLE',until:'2027-01-02'}})
  assert.deepEqual(deadline.facts.schedule,{kind:'FLEXIBLE',endsAt:'2027-01-02T23:00:00.000Z'})
})

test('unknown offsets, gaps, repetitions, past deadlines and reversed intervals cannot be accepted silently',async()=>{
  for(const time of [
    {kind:'FLEXIBLE',until:'2026-12-18'}, {kind:'FLEXIBLE',from:'2027-02-29'},
    {kind:'FIXED_WINDOW',from:'2026-12-20T11:00',until:'2026-12-20T18:00'},
    {kind:'FIXED_WINDOW',from:'2026-12-21T11:00',until:'2026-12-21T09:30'},
    {kind:'FIXED_WINDOW',from:'2026-12-21T11:00'},
    {kind:'FLEXIBLE',until:'2027-03-28T02:30'},{kind:'FLEXIBLE',until:'2027-10-31T02:30'},
    {kind:'FLEXIBLE',until:'2027-03-28T12:00Z'},{kind:'UNKNOWN'},
  ]) await assert.rejects(respond({...task,time},base))
})

test('only the model interprets duration, and omitted or pending terms stay open',async()=>{
  const reply='Da li imate određeni rok ili ste fleksibilni?'
  const first=await respond({...task,status:'ASK',reply,missing:['payment','time','duration'],
    duration:{minutes:480}},{text:'Treba mi majstor za krečenje dnevne sobe u Novom Sadu.'})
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
    const change=await respond({time:null,places:['Beograd'],payment:{mode:'OFFERS'}},{facts:first.facts})
    assert.deepEqual(change.facts.schedule,first.facts.schedule)
    assert.equal(change.facts.price,undefined)
    assert.equal(change.facts.priceMode,'OFFERS')
  }
  for (const time of [{kind:'DEADLINE'},{kind:'DEADLINE',from:'2026-12-23',until:'2026-12-25'}]) {
    await assert.rejects(respond({...task,time}),{message:'INVALID_MODEL_RESPONSE',section:'schedule'})
  }
})
