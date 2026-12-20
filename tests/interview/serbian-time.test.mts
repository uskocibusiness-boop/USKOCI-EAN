import assert from 'node:assert/strict'
import test from 'node:test'
import {base,respond,task} from './dialogue.mts'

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

test('an ASK cannot silently set missing terms or invent an eight-hour workday',async()=>{
  const reply='Da li imate određeni rok ili ste fleksibilni?'
  const first=await respond({...task,status:'ASK',reply,missing:['payment','time'],
    duration:{minutes:480,quote:'osam sati'}},{text:'Treba mi majstor za krečenje dnevne sobe u Novom Sadu.'})
  assert.equal(first.reply,reply)
  assert.deepEqual(first.facts.locations,['Novi Sad'])
  assert.equal(first.facts.schedule,undefined)
  assert.equal(first.facts.priceMode,undefined)
  assert.equal(first.facts.durationMinutes,undefined)
  const next=await respond({status:'ASK',reply,missing:['time'],duration:{minutes:120,quote:'dva sata'}},
    {text:'Posao traje dva sata.',facts:first.facts})
  assert.equal(next.facts.durationMinutes,120)
  const untrusted=await respond({status:'ASK',reply,duration:{minutes:480,quote:'osam sati'}},
    {text:'Nisam siguran.',facts:next.facts,history:[{role:'assistant',text:'Da li traje osam sati?'}]})
  assert.equal(untrusted.facts.durationMinutes,120)
})
