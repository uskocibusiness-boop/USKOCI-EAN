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

async function scheduleHarness(patch={}){
 const {React,RTR,mount,unmount}=require('./ux-component-harness.cjs');
 const h=createHarness(),calls=[];h.native.useWindowDimensions=()=>({width:320,height:568,fontScale:1.5});
 h.stubs['src/ui/system/textScale.ts']={useLayoutClass:()=>({stacked:true,cls:'large'})};
 h.stubs['src/ui/calendar/weekSwipe.ts']={useWeekSwipe:()=>({})};
 h.stubs['src/ui/calendar/roleTone.ts']={ROLE_TONES:{requester:{front:'coral'},worker:{front:'green'}}};
 for(const [file,names] of [
  ['src/ui/system/DetailTopBar.tsx',['DetailTopBar']],['src/ui/calendar/AgendaRow.tsx',['AgendaRow']],
  ['src/ui/calendar/MonthView.tsx',['MonthView']],['src/ui/calendar/WeekStrip.tsx',['WeekStrip']],
  ['src/ui/calendar/PeriodControls.tsx',['LegendButton','PeriodHeader','TodayButton']],
  ['src/ui/calendar/LooseTerms.tsx',['LooseBar','LooseSheet']],['src/ui/system/StateView.tsx',['StateView']],
  ['src/ui/v2/QuietReadState.tsx',['QuietReadState']]])h.stubs[file]=Object.fromEntries(names.map(name=>[name,h.host(name)]));
 const C=h.load('src/ui/calendar/AgendaScreen.tsx').AgendaScreen;
 const props={selected:'2026-12-10',today:'2026-12-10',phoneZone:'Europe/Belgrade',now:new Date('2026-12-10T08:00:00Z'),refreshing:false,
  schedule:{state:'ready',events:[]},list:{state:'ready',agreements:[]},onSelect:day=>calls.push(['select',day]),
  onBack:()=>calls.push(['back']),onRefresh:()=>calls.push(['refresh']),onRetry:()=>calls.push(['retry']),onRetryList:()=>calls.push(['retry-list']),
  onOpen:id=>calls.push(['open',id]),onPreviousAgreements:()=>calls.push(['previous']),...patch};
 const r=await mount(C,props);
 return {r,calls,props,update:async patch=>{Object.assign(props,patch);await RTR.act(async()=>r.update(React.createElement(C,props)));},stop:()=>unmount(r)};
}

test('V17 schedule opens on the week and reads only the selected day; Month and Day preserve the same date/navigation',async()=>{
 const {RTR,nodes,target,press}=require('./ux-component-harness.cjs');
 const dates=['2026-12-10','2026-12-10','2026-12-11'];
 const events=dates.map((day,i)=>({...ev('a'+i,false),startsAt:day+'T10:00:00Z',endsAt:day+'T12:00:00Z'}));
 const agreements=events.map(e=>({...dogovor(e.agreementId,'uskocer','CONFIRMED'),tacanTermin:{pocetak:e.startsAt,kraj:e.endsAt},prihvacenPocetak:e.startsAt}));
 const h=await scheduleHarness({schedule:{state:'ready',events},list:{state:'ready',agreements}});
 const rows=()=>nodes(h.r,n=>n.type==='AgendaRow');const segment=()=>nodes(h.r,n=>n.type==='Segmented')[0];
 try{
  assert.equal(nodes(h.r,n=>n.type==='DetailTopBar')[0].props.title,'Moj raspored');
  assert.equal(segment().props.value,'week');assert.deepEqual(segment().props.options.map(x=>x.key),['week','month','day']);
  const strip=nodes(h.r,n=>n.type==='WeekStrip')[0];assert.equal(strip.props.days.length,7);assert.equal(strip.props.selected,'2026-12-10');
  assert.deepEqual(rows().map(n=>n.props.entry.id),['a0','a1']);
  assert.ok(rows().every(n=>n.props.overlap),'simultaneous actual times are readable as separate rows with existing overlap information');
  assert.equal(nodes(h.r,n=>n.type==='DayView'||n.type==='WeekDays').length,0,'there is one selected-day agenda, not overlapping time blocks');
  await RTR.act(async()=>rows()[1].props.onOpen(rows()[1].props.entry));assert.deepEqual(h.calls.at(-1),['open','a1']);
  await RTR.act(async()=>strip.props.onSelect('2026-12-11'));assert.deepEqual(h.calls.at(-1),['select','2026-12-11']);
  await h.update({selected:'2026-12-11'});assert.deepEqual(rows().map(n=>n.props.entry.id),['a2']);
  await RTR.act(async()=>nodes(h.r,n=>n.type==='PeriodHeader')[0].props.onNext());assert.deepEqual(h.calls.at(-1),['select','2026-12-18']);
  await RTR.act(async()=>segment().props.onChange('month'));
  const month=nodes(h.r,n=>n.type==='MonthView')[0];assert.equal(month.props.month,'2026-12');assert.equal(month.props.selected,'2026-12-11');
  await RTR.act(async()=>month.props.onSelect('2026-12-10'));assert.deepEqual(h.calls.at(-1),['select','2026-12-10']);
  await RTR.act(async()=>nodes(h.r,n=>n.type==='PeriodHeader')[0].props.onNext());assert.deepEqual(h.calls.at(-1),['select','2027-01-11']);
  await RTR.act(async()=>segment().props.onChange('day'));assert.equal(nodes(h.r,n=>n.type==='MonthView'||n.type==='WeekStrip').length,0);
  assert.deepEqual(rows().map(n=>n.props.entry.id),['a2']);
  await RTR.act(async()=>nodes(h.r,n=>n.type==='PeriodHeader')[0].props.onPrevious());assert.deepEqual(h.calls.at(-1),['select','2026-12-10']);
  // At a narrow/large-font layout Today belongs under the period, not alongside the title.
  const below=nodes(h.r,n=>n.type==='PeriodHeader')[0].props.below;
  assert.ok(below);await RTR.act(async()=>below.props.children.props.onPress());assert.deepEqual(h.calls.at(-1),['select','2026-12-10']);
  await press(target(h.r,'Prethodne saradnje'));assert.deepEqual(h.calls.at(-1),['previous']);
 }finally{await h.stop();}
});

test('V17 selected-day agenda never declares unknown, failed or incomplete reads empty',async()=>{
 const {RTR,nodes,target}=require('./ux-component-harness.cjs');
 const h=await scheduleHarness({list:{state:'loading'}});
 const empty=()=>nodes(h.r,n=>n.type==='T').some(n=>n.children.includes('Ništa nije zakazano za ovaj dan.'));
 try{
  assert.equal(nodes(h.r,n=>n.type==='QuietReadState').length,1);assert.equal(empty(),false);
  await h.update({list:{state:'error'}});assert.equal(empty(),false);
  await RTR.act(async()=>target(h.r,'Pokušajte ponovo').props.onPress());assert.deepEqual(h.calls.at(-1),['retry-list']);
  await h.update({list:{state:'ready',agreements:[]},periodsFailed:true});assert.equal(empty(),false);
  assert.ok(nodes(h.r,n=>n.type==='T').some(n=>n.children.includes('Vaša označena vremena trenutno nisu učitana.')));
  await h.update({periodsFailed:false,schedule:{state:'error',message:'Prekinuta veza'}});
  assert.equal(empty(),false);await RTR.act(async()=>target(h.r,'Raspored nije učitan.').props.primary.onPress());assert.deepEqual(h.calls.at(-1),['retry']);
  await h.update({schedule:{state:'ready',events:[]}});assert.equal(empty(),true,'only a complete known day may say it is empty');
  await h.update({schedule:{state:'ready',events:[]},selected:'2027-01-11',readWindow:{from:'2026-11-29T23:00:00Z',to:'2027-01-03T23:00:00Z'}});
  assert.equal(nodes(h.r,n=>n.type==='QuietReadState').length,1);assert.equal(empty(),false);
 }finally{await h.stop();}
});
test('V17 agenda row retains accepted price, start-only time and exact open action in normal and large-text layouts',async()=>{
 const {RTR,mount,nodes,press,unmount}=require('./ux-component-harness.cjs');
 for(const [width,stacked] of [[390,false],[320,true]]){
  const h=createHarness(),opened=[];h.native.useWindowDimensions=()=>({width,height:568,fontScale:stacked?1.5:1});
  h.stubs['react-native-reanimated'].__esModule=true;
  h.stubs['src/ui/system/textScale.ts']={useLayoutClass:()=>({stacked,cls:stacked?'large':'standard'})};
  h.stubs['src/ui/calendar/roleTone.ts']={ROLE_TONES:{requester:{front:'coral',edge:'coral'},worker:{front:'green',edge:'green'}}};
  h.stubs['src/ui/calendar/PlannerChip.tsx']={PlannerChip:h.host('PlannerChip')};
  const C=h.load('src/ui/calendar/AgendaRow.tsx').AgendaRow;
  const agreement={...dogovor('a','uskocer','CONFIRMED'),tacanTermin:null,prihvacenPocetak:'2026-12-10T10:00:00Z',cena:{prikaz:'3.500 RSD'}};
  const entry=h.load('src/ui/calendar/planner.ts').startOnlyDogovorEntry(agreement,new Date('2026-12-10T09:00:00Z'));
  const r=await mount(C,{entry,day:'2026-12-10',onOpen:item=>opened.push(item)});
  try{
   const text=nodes(r,n=>n.type==='T').flatMap(n=>n.children.filter(x=>typeof x==='string'));
   assert.ok(text.some(x=>x.includes('3.500 RSD')));assert.ok(text.some(x=>x.includes('od 11:00')));
   assert.equal(entry.endsAt,null);assert.equal(nodes(r,n=>n.type==='Avatar')[0].props.size,32);
   assert.equal(nodes(r,n=>n.type==='Glyph'&&n.props.name==='caret-right').length,stacked?0:1);
   await press(nodes(r,n=>n.props.testID==='agenda-card')[0]);assert.deepEqual(opened,[entry]);
  }finally{await unmount(r);}
 }
});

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
