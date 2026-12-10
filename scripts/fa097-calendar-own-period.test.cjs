'use strict';
// WI-52 / FA-097, FA-071: my own marked time of a Dogovor joins the schedule. It says the side its Dogovor says (not always
// "Uskačete"), is not drawn as a confirmed term once its Dogovor has closed, and a failed read of these times is said on screen and
// read again by "Pokušajte ponovo" instead of looking like "no term".
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness } = require('./ux-component-harness.cjs');

const agenda = () => createHarness().load('src/ui/calendar/agenda.ts');
const ev = (id, own) => ({ eventId: `${own ? 'period:' : ''}${id}`, agreementId: id, agreementVersion: 1,
  startsAt: '2026-12-10T10:00:00Z', endsAt: '2026-12-10T12:00:00Z', agreementStatus: 'CONFIRMED', source: 'AGREEMENT' });
const dogovor = (id, side, stanje) => ({ id, verzija: 1, stanje, naslov: 'Selidba', rezim: 'NA_LOKACIJI', putanjaTekst: 'Novi Sad',
  cena: { prikaz: '' }, ucesnici: [{ viSte: true, uloga: side, ime: 'Ja' }, { viSte: false, uloga: side === 'narucilac' ? 'uskocer' : 'narucilac', ime: 'Ana' }] });
const items = (events, agreements) => agenda().agendaItems({ events, agreements, from: '2026-12-07', to: '2026-12-14' });

test('FA-097: my own marked time on my own task says "Vaš zadatak", a schedule event stays "Uskačete"', () => {
  const [own] = items([ev('a1', true)], [dogovor('a1', 'narucilac', 'CONFIRMED')]);
  assert.equal(own.role, 'Vaš zadatak');
  const [work] = items([ev('a2', false)], [dogovor('a2', 'uskocer', 'CONFIRMED')]);
  assert.equal(work.role, 'Uskačete');
});

test('FA-097: a marked time of a closed Dogovor is not a confirmed term; of an unknown one it names no side', () => {
  const closed = items([ev('a1', true)], [dogovor('a1', 'narucilac', 'CANCELLED')]);
  assert.equal(closed.some(item => item.key === 'event:period:a1'), false);
  const [unknown] = items([ev('a3', true)], null);
  assert.equal(unknown.role, null);
  assert.notEqual(unknown.fallbackTitle, 'Potvrđen Dogovor');
});

test('FA-071: the route reads the marked times again on retry and tells the screen when they failed', () => {
  const route = fs.readFileSync(path.join(__dirname, '..', 'src/app/(app)/raspored.tsx'), 'utf8');
  assert.match(route, /const retry = \(\) => \{[^}]*periods\.refresh/);
  assert.match(route, /periodsFailed=\{periodsFailed\}/);
  const screen = fs.readFileSync(path.join(__dirname, '..', 'src/ui/calendar/AgendaScreen.tsx'), 'utf8');
  assert.match(screen, /Vaša označena vremena trenutno nisu učitana\./);
});

test('personal period commands use the original account and exact server receipt', async () => {
  const id = '11111111-1111-4111-8111-111111111111', other = '22222222-2222-4222-8222-222222222222';
  const session = { user: { id }, accountRevision: 1 }, calls = [];
  const start = new Date('2026-12-10T10:00:00Z'), end = new Date('2026-12-10T12:00:00Z');
  const iso = date => date.toISOString();
  const saved = { authoritative: true, agreementId: id, startsAt: iso(start), endsAt: iso(end), overlaps: [other] };
  let reply = saved, wait = null;
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ rpc: (name, args) => {
      calls.push([name,args]); return wait ?? Promise.resolve({ data: reply, error: null });
    }}) },
  });
  const service = h.load('src/data/agreementPeriodClientService.ts');
  const set = () => service.setMyAgreementPeriod(id,start,end);
  assert.equal((await set()).ok,true);
  for (const changed of [{agreementId:other},{endsAt:iso(start)},{startsAt:'2026-02-30T10:00:00Z'},
    {overlaps:[other,other]},{overlaps:[id]},{overlaps:['not-an-id']},{authoritative:false}]) {
    reply = {...saved,...changed}; assert.equal((await set()).ok,false,JSON.stringify(changed));
  }
  const before = calls.length;
  assert.equal((await service.setMyAgreementPeriod(id,start,new Date('2027-01-01T00:00:00Z'))).ok,false);
  assert.equal(calls.length,before);
  reply = {authoritative:true,agreementId:other,cleared:true};
  assert.equal((await service.clearMyAgreementPeriod(id)).ok,false);
  reply = {...reply,agreementId:id};
  assert.equal((await service.clearMyAgreementPeriod(id)).ok,true);
  const range = {authoritative:true,from:iso(start),to:iso(end),periods:[{agreementId:id,startsAt:iso(start),endsAt:iso(end)}]};
  const read = () => service.readMyAgreementPeriods(start,end);
  reply=range;assert.equal((await read()).ok,true);
  for (const changed of [{from:iso(end)},{periods:[range.periods[0],range.periods[0]]},
    {periods:[{...range.periods[0],startsAt:iso(end)}]},{periods:[{...range.periods[0],endsAt:'2026-12-10T09:00:00Z'}]}]) {
    reply={...range,...changed};assert.equal((await read()).ok,false,JSON.stringify(changed));
  }
  let release; wait = new Promise(resolve => { release = resolve; });
  const pending=set(); session.accountRevision++; release({data:saved,error:null});
  const stale=await pending;assert.equal(stale.ok,false);assert.equal(stale.kod,'AUTH_ACCOUNT_CHANGED');
});

test('personal period sheet sends one command, retains the owner and ignores a retired result',async()=>{
 const {React,RTR,createHarness,deferred,mount,nodes,target,unmount}=require('./ux-component-harness.cjs');
 const agreementId='11111111-1111-4111-8111-111111111111',account={accountId:agreementId,accountRevision:1};
 const saved={agreementId,startsAt:'2026-12-10T07:00:00Z',endsAt:'2026-12-10T15:00:00Z',overlaps:[]};
 const calls=[],shown=[];let closed=0,current=true,answer=deferred();
 const h=createHarness({'src/ui/product/ProductSheet.tsx':{ProductSheet:p=>React.createElement('ProductSheet',p,p.children(()=>{closed++;}),p.footer(()=>{closed++;}))},
  'src/data/agreementPeriodClientService.ts':{setMyAgreementPeriod:(...args)=>{calls.push(['set',...args]);return answer.promise;},clearMyAgreementPeriod:(...args)=>{calls.push(['clear',...args]);return answer.promise;}}});
 h.native.AppState={currentState:'active'};h.stubs['src/ui/calendar/CalendarControls.tsx']={CivilField:h.host('CivilField')};
 const C=h.load('src/ui/agreements/MyPeriodSheet.tsx').MyPeriodSheet,props={agreementId,account,current:saved,isCurrent:()=>current,onClose:()=>{closed++;},onSaved:p=>shown.push(p)};
 const r=await mount(C,props);
 try{
  const save=target(r,'Sačuvajte').props.onPress,clear=target(r,'Uklonite iz rasporeda').props.onPress;
  await RTR.act(async()=>{save();save();clear();});assert.equal(calls.length,1);assert.deepEqual(calls[0][4],account);
  assert.equal(nodes(r,n=>n.type==='ProductSheet')[0].props.dismissible,false);
  current=false;await RTR.act(async()=>answer.resolve({ok:true,podatak:saved}));assert.equal(shown.length,0);assert.equal(closed,0);
 }finally{await unmount(r);}
 current=true;answer=deferred();const r2=await mount(C,props);
 try{
  const save=target(r2,'Sačuvajte').props.onPress;await RTR.act(async()=>save());
  await RTR.act(async()=>answer.resolve({ok:true,podatak:{...saved,overlaps:[agreementId]}}));
  assert.equal(shown.length,1);assert.equal(closed,0);assert.ok(target(r2,'U redu'));
  await RTR.act(async()=>save());assert.equal(calls.length,2);
 }finally{await unmount(r2);}
});
