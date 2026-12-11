'use strict';
// Owner, 26.11.2026: a person who named only a day reads only that day; a from-to keeps its times; only "do" or "od" stay as said.
const test=require('node:test'),assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');
const h=createHarness();
const {needScheduleText:text}=h.load('src/data/needDetailPresentation.ts');
const {fixedRange,publicSummary}=h.load('src/ui/v2/draftSummary.ts');
const now=new Date('2026-11-26T12:00:00Z');
test('a named day alone is that day, never 00:00 - 00:00 or an invented whole day',()=>{
  const v=text({kind:'FIXED_WINDOW',startsAt:'2026-11-28T00:00:00+01:00',endsAt:'2026-11-29T00:00:00+01:00'},'Europe/Belgrade',now);
  assert.ok(!v.includes('00:00'),v); assert.ok(!/ceo dan/.test(v),v); assert.match(v,/28\. nov/);
  const card=fixedRange('2026-11-28T00:00:00+01:00','2026-11-29T00:00:00+01:00');
  assert.ok(card && !card.includes('00:00') && /28\. nov/.test(card),card);
});
test('a day with hours keeps its hours',()=>{
  const v=text({kind:'FIXED_WINDOW',startsAt:'2026-11-28T09:00:00+01:00',endsAt:'2026-11-28T13:00:00+01:00'},'Europe/Belgrade',now);
  assert.match(v,/09:00/); assert.match(v,/13:00/);
});
test('a flexible date range crossing summer time stays readable on task cards',()=>{
  const v=text({kind:'FLEXIBLE',startsAt:'2026-11-28T00:00:00+01:00',endsAt:'2027-05-29T00:00:00+02:00'},'Europe/Belgrade',now);
  assert.match(v,/28\. nov/); assert.match(v,/28\. maj 2027/);
  assert.doesNotMatch(v,/UTC[+−-]/);
});
test('two repeated wall-clock times during rollback still show both offsets',()=>{
  const v=text({kind:'FIXED_WINDOW',startsAt:'2026-10-25T00:30:00Z',endsAt:'2026-10-25T01:30:00Z'},'Europe/Belgrade',now);
  assert.match(v,/UTC\+02:00/); assert.match(v,/UTC\+01:00/);
});
test('a named local day survives both daylight-saving transitions on detail and draft cards',()=>{
  for (const [start,end,day] of [
    ['2026-03-29T00:00:00+01:00','2026-03-30T00:00:00+02:00',/29\. mar/],
    ['2026-10-25T00:00:00+02:00','2026-10-26T00:00:00+01:00',/25\. okt/],
  ]) {
    const detail=text({kind:'FIXED_WINDOW',startsAt:start,endsAt:end},'Europe/Belgrade',now);
    assert.match(detail,day); assert.doesNotMatch(detail,/00:00/);
    const card=fixedRange(start,end);
    assert.match(card,day); assert.doesNotMatch(card,/00:00/);
  }
});
test('non-midnight seconds must not be mistaken for a whole named day',()=>{
  const start='2026-11-28T00:00:30+01:00',end='2026-11-29T00:00:30+01:00';
  const detail=text({kind:'FIXED_WINDOW',startsAt:start,endsAt:end},'Europe/Belgrade',now);
  assert.match(detail,/00:00/); assert.match(detail,/29\. nov/);
  assert.match(fixedRange(start,end),/00:00/);
});
test('draft cards show actual bounds even when a named flexible day or week is used',()=>{
  const f=(key,value)=>({key,value,privacyClass:'PUBLIC',status:'CONFIRMED'});
  for (const kind of ['TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE','REMOTE_ANYTIME']) {
    const facts=[f('need.schedule_kind',kind),f('need.starts_at','2026-11-28T17:00:00+01:00')];
    assert.match(publicSummary(facts).schedule,/17:00/);
    assert.equal(publicSummary([...facts,f('need.ends_at','2026-11-28T16:00:00+01:00')]).schedule,undefined);
  }
  assert.equal(publicSummary([f('need.schedule_kind','WEEK_FLEXIBLE')]).schedule,'Ove nedelje');
  assert.equal(publicSummary([f('need.schedule_kind','REMOTE_ANYTIME')]).schedule,'Bilo kada');
});
test('a deadline-only flexible fact reads as a completion deadline on draft and review cards',()=>{
  const end='2026-12-07T20:00:00+01:00';
  const f=(key,value)=>({key,value,privacyClass:'PUBLIC',status:'CONFIRMED'});
  const draft=publicSummary([f('need.schedule_kind','FLEXIBLE'),f('need.ends_at',end)]).schedule;
  const review=text({kind:'FLEXIBLE',startsAt:null,endsAt:end},'Europe/Belgrade',now);
  assert.match(draft,/^Rok do 7\. dec(?: 2026)? · 20:00$/);
  assert.equal(draft,review);
});
