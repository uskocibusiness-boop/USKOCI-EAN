'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {React,RTR,createHarness,mount,nodes,target,press,unmount}=require('./ux-component-harness.cjs');
const h=createHarness();
const {agreementMatchesSearch:match,agreementSearchQuery:query,agreementGroupMatchesSearch:groupMatch}=h.load('src/ui/agreements/agreementSearch.ts');
const {groupAgreementTasks}=h.load('src/ui/agreements/agreementListModel.ts');
const row=(id,patch={})=>({id,naslov:'Selidba stana',stanje:'CONFIRMED',rezim:'FIZICKI',izvor:{zadatakId:'task-'+id},verzija:1,
 ucesnici:[{viSte:true,ime:'Vlasnik',uloga:'narucilac'},{viSte:false,ime:'Marko Živković',uloga:'uskocer'}],
 putanjaTekst:'Liman · Novi Sad',cena:{prikaz:'1.200 RSD'},ocenaMoguca:false,izmenaCeka:null,prihvacenPocetak:'2026-11-09T08:00:00Z',tacanTermin:null,...patch});
test('UX06 searches task title, other person and rendered coarse place',()=>{const r=row('a');for(const q of ['Selidba','marko','liman','Novi Sad','marko selidba'])assert.equal(match(r,q),true,q);});
test('UX06 Serbian Latin/Cyrillic and accents normalize consistently',()=>{const r=row('a');for(const q of ['МАРКО','Живковић','zivkovic','НОВИ САД',' selidba   STANA '])assert.equal(match(r,q),true,q);});
test('UX06 own name, IDs, phone, messages, exact address and coordinates are never indexed',()=>{
 const r=row('a',{id:'hiddenidentity',telefon:'hiddenphone',tacnaAdresa:'hiddensecretstreet',tacnaLokacija:{latitude:45.123456,longitude:19.765432},poruke:'hiddenmessage'});
 for(const q of ['Vlasnik','hiddenidentity','hiddenphone','hiddensecretstreet','45.123456','19.765432','hiddenmessage','task-a'])assert.equal(match(r,q),false,q);
});
test('UX06 REMOTE matches its displayed mode, not obsolete physical label',()=>{const r=row('a',{rezim:'DALJINSKI'});assert.equal(match(r,'na daljinu'),true);assert.equal(match(r,'Liman'),false);});
test('UX06 empty query is identity and terms must all match the same authorized record',()=>{assert.equal(match(row('a'),''),true);assert.equal(match(row('a'),'marko nepostojeci'),false);assert.equal(query('x'.repeat(200)).length,120);});
test('UX06 group search retains siblings and cannot move a cancelled sibling into history',()=>{
 const a=row('a',{izvor:{zadatakId:'same'}}),b=row('b',{izvor:{zadatakId:'same'},stanje:'CANCELLED',ucesnici:[a.ucesnici[0],{viSte:false,ime:'Ana',uloga:'uskocer'}]});
 const group=groupAgreementTasks([a,b])[0];assert.deepEqual(group.items,[a,b]);assert.equal(groupMatch(group,'Ana'),true);
 assert.equal(groupMatch(group,'Ana','completed'),false);
});
test('UX06 completed-only history does not match a cancelled sibling name',()=>{
 const a=row('a',{stanje:'COMPLETED',izvor:{zadatakId:'same'}}),b=row('b',{stanje:'CANCELLED',izvor:{zadatakId:'same'},ucesnici:[a.ucesnici[0],{viSte:false,ime:'Ana',uloga:'uskocer'}]});
 assert.equal(groupMatch(groupAgreementTasks([a,b])[0],'Ana','completed'),false);assert.equal(groupMatch(groupAgreementTasks([a,b])[0],'Ana','cancelled'),true);
});
async function setup(patch={}){
 const mocks=createHarness();mocks.native.Keyboard={dismiss:()=>{}};
 mocks.native.Modal=mocks.host('Modal');mocks.native.Pressable=mocks.host('Pressable');
 mocks.native.FlatList=p=>React.createElement('FlatList',p,p.data.length?p.data.map((item,index)=>React.createElement(React.Fragment,{key:item.id},p.renderItem({item,index}))):p.ListEmptyComponent,p.ListFooterComponent);
 for(const [file,exportName]of [['src/ui/system/ScreenChrome.tsx','ChromeIconButton'],['src/ui/system/StateView.tsx','StateView'],['src/ui/agreements/AgreementTaskCard.tsx','AgreementTaskCard'],['src/ui/v2/discovery/DiscoveryChipRow.tsx','DiscoveryChipRow'],['src/ui/v2/discovery/DateRangeGrid.tsx','DateRangeGrid'],['src/ui/agreements/GroupHeader.tsx','GroupHeader'],['src/ui/v2/QuietReadState.tsx','QuietReadState'],['src/ui/v2/discovery/SearchParts.tsx','SearchField'],['src/ui/system/Skeleton.tsx','SkeletonList']])mocks.stubs[file]={[exportName]:mocks.host(exportName)};
 mocks.stubs['src/ui/system/ScreenChrome.tsx'].ScreenChrome=mocks.host('ScreenChrome');
 mocks.stubs['src/ui/product/ProductSheet.tsx']={ProductSheet:p=>React.createElement('ProductSheet',p,p.children(()=>{}),p.footer?.(()=>{}))};
 mocks.stubs['src/ui/system/Disclosure.tsx']={Disclosure:p=>React.createElement('Disclosure',p,p.expanded?p.children:null)};
 mocks.stubs['src/ui/settings/SettingsPresentation.tsx']={SettingsSwitchRow:mocks.host('SettingsSwitchRow')};
 mocks.stubs['react-native-safe-area-context']={SafeAreaView:mocks.host('SafeAreaView')};
 const C=mocks.load('src/ui/v2/AgreementCollectionPresentation.tsx').AgreementCollectionPresentation;
 const calls=[];const props={items:[row('a'),row('b',{naslov:'Montaža',ucesnici:[row('a').ucesnici[0],{ime:'Ana',viSte:false,uloga:'uskocer'}]})],section:'active',confirmationOnly:false,loading:false,error:false,now:new Date('2026-11-07T18:00:00Z'),
  onSection:x=>calls.push(['section',x]),onConfirmationOnly:x=>calls.push(['confirmation',x]),onRefresh:()=>calls.push(['refresh']),onOpenTask:x=>calls.push(['open',x.items[0].id]),onCalendar:()=>calls.push(['calendar']),onProfile:()=>{},onHome:()=>{},...patch};
 const r=await mount(C,props);return{r,C,props,calls,update:async p=>{Object.assign(props,p);await RTR.act(async()=>r.update(React.createElement(C,props)));},stop:()=>unmount(r)};
}
const data=r=>nodes(r,n=>n.type==='FlatList')[0].props.data.filter(x=>x.kind==='item');
const input=r=>nodes(r,n=>n.type==='SearchField')[0];
const enter=async(r,q)=>RTR.act(async()=>input(r).props.onChangeText(q));
const lifecycle=r=>nodes(r,n=>n.type==='Segmented'&&n.props.options.some(o=>o.key==='active'))[0];
const panel=r=>nodes(r,n=>n.type==='ProductSheet')[0];
const applied=r=>nodes(r,n=>n.type==='DiscoveryChipRow').flatMap(n=>n.props.chips);
const openFilters=async r=>press(nodes(r,n=>n.type==='ChromeIconButton'&&n.props.label.startsWith('Filteri'))[0]);
const openPeriod=async r=>RTR.act(async()=>nodes(r,n=>n.type==='Disclosure'&&n.props.label==='Period')[0].props.onToggle(true));
test('V17 Agreement filter choices stay local until Apply; dismissal restores the applied choices',async()=>{
 const changes=[];const h=await setup({onRoleFilter:value=>changes.push(['role',value]),onHistoryFilter:value=>changes.push(['outcome',value])});
 try{
  await enter(h.r,'Ana');await openFilters(h.r);
  await press(target(h.r,'Uskačem'));
  await RTR.act(async()=>nodes(h.r,n=>n.type==='SettingsSwitchRow')[0].props.onChange(true));
  await openPeriod(h.r);
  const grid=()=>nodes(h.r,n=>n.type==='DateRangeGrid')[0];
  assert.equal(grid().props.allowPast,true,'history uses the same picker without forbidding past dates');
  await RTR.act(async()=>grid().props.onDay('2026-10-01'));
  assert.deepEqual(changes,[]);assert.deepEqual(h.calls,[]);
  assert.deepEqual(data(h.r).map(x=>x.task.items[0].id),['b'],'draft choices do not narrow the live list');
  await RTR.act(async()=>panel(h.r).props.onClose());
  assert.deepEqual(applied(h.r),[]);assert.equal(input(h.r).props.value,'Ana');
  await openFilters(h.r);assert.equal(target(h.r,'Sve uloge').props.accessibilityState.checked,true);
  assert.equal(nodes(h.r,n=>n.type==='SettingsSwitchRow')[0].props.value,false);
  assert.equal(nodes(h.r,n=>n.type==='Disclosure')[0].props.hint,'Bilo kada');
  await press(target(h.r,'Moji zadaci'));
  await RTR.act(async()=>nodes(h.r,n=>n.type==='SettingsSwitchRow')[0].props.onChange(true));
  await openPeriod(h.r);await RTR.act(async()=>grid().props.onDay('2026-11-09'));
  await press(target(h.r,'Primenite'));
  assert.deepEqual(changes,[['role','narucilac']]);assert.deepEqual(h.calls,[['confirmation',true]]);
  assert.equal(panel(h.r),undefined);assert.equal(input(h.r).props.value,'Ana');
  assert.equal(applied(h.r).some(x=>x.key==='period'),true);
  await h.update({roleFilter:'narucilac',confirmationOnly:true});await openFilters(h.r);
  await press(target(h.r,'Obrišite izbor'));
  assert.deepEqual(changes,[['role','narucilac']],'clear changes only the local draft');
  assert.deepEqual(h.calls,[['confirmation',true]]);
  await RTR.act(async()=>panel(h.r).props.onClose());await openFilters(h.r);
  assert.equal(target(h.r,'Moji zadaci').props.accessibilityState.checked,true);
  assert.equal(nodes(h.r,n=>n.type==='SettingsSwitchRow')[0].props.value,true);
  assert.equal(nodes(h.r,n=>n.type==='Disclosure')[0].props.hint,'9. 11. 2026.');
  await press(target(h.r,'Obrišite izbor'));await press(target(h.r,'Primenite'));
  assert.deepEqual(changes,[['role','narucilac'],['role','all']]);
  assert.deepEqual(h.calls,[['confirmation',true],['confirmation',false]]);
 }finally{await h.stop();}
});
test('V17 history outcome applies explicitly and a date filter does not claim all pages were searched',async()=>{
 const changes=[];const h=await setup({section:'history',items:[row('b',{stanje:'COMPLETED'})],onHistoryFilter:value=>changes.push(value),
  pagination:{hasMore:true,loadingMore:false,moreError:false,loadedGroups:1,counts:null,onMore:()=>changes.push('more')}});
 try{
  await openFilters(h.r);assert.equal(nodes(h.r,n=>n.type==='SettingsSwitchRow').length,0,'waiting is an active-only server filter');
  const outcome=()=>nodes(h.r,n=>n.type==='Segmented'&&n.props.options.some(x=>x.key==='cancelled'))[0];
  await RTR.act(async()=>outcome().props.onChange('cancelled'));assert.deepEqual(changes,[]);
  await RTR.act(async()=>panel(h.r).props.onClose());await openFilters(h.r);assert.equal(outcome().props.value,'all');
  await RTR.act(async()=>outcome().props.onChange('completed'));await openPeriod(h.r);
  await RTR.act(async()=>nodes(h.r,n=>n.type==='DateRangeGrid')[0].props.onDay('2026-10-01'));
  await press(target(h.r,'Primenite'));assert.deepEqual(changes,['completed']);
  assert.ok(target(h.r,'Nema Dogovora u ovom periodu među učitanim saradnjama'));
  await press(target(h.r,'Učitajte još saradnji'));assert.deepEqual(changes,['completed','more']);
  await h.update({refreshError:true});assert.ok(target(h.r,'Rezultati za ovaj period nisu potvrđeni'));
  assert.equal(nodes(h.r,n=>n.props.title==='Nema Dogovora u ovom periodu među učitanim saradnjama').length,0);
 }finally{await h.stop();}
});
test('V17 Agreement date selection allows past months while Discovery keeps its existing future-only boundary',async()=>{
 const h=createHarness(),chosen=[];
 h.stubs['phosphor-react-native']={CaretLeft:h.host('CaretLeft'),CaretRight:h.host('CaretRight')};
 h.stubs['src/ui/system/ScreenChrome.tsx']={ChromeIconButton:h.host('ChromeIconButton')};
 const C=h.load('src/ui/v2/discovery/DateRangeGrid.tsx').DateRangeGrid;
 const props={today:'2026-12-14',from:'2026-11-09',to:null,now:new Date('2026-12-14T12:00:00Z'),onDay:day=>chosen.push(day)};
 const discovery=await mount(C,props);
 try{
  assert.equal(target(discovery,'Prethodni mesec').props.disabled,true);
  const past=nodes(discovery,n=>n.type==='Press'&&n.props.accessibilityLabel.includes('prošao dan'));
  assert.equal(past.length,13);assert.ok(past.every(n=>n.props.disabled));
 }finally{await unmount(discovery);}
 const history=await mount(C,{...props,allowPast:true});
 try{
  assert.equal(target(history,'Prethodni mesec').props.disabled,false);
  const selected=nodes(history,n=>n.type==='Press'&&n.props.accessibilityState.selected)[0];
  assert.equal(selected.props.disabled,false);await press(selected);assert.deepEqual(chosen,['2026-11-09']);
  await press(target(history,'Prethodni mesec'));
  assert.ok(nodes(history,n=>n.type==='T').some(n=>n.children.includes('Oktobar 2026')));
 }finally{await unmount(history);}
});
test('UX06 the always-visible search narrows groups and the exact original record opens',async()=>{
 const h=await setup();assert.ok(input(h.r));await enter(h.r,'Ana');assert.equal(data(h.r).length,1);assert.equal(data(h.r)[0].task.items[0].id,'b');
 const card=nodes(h.r,n=>n.type==='AgreementTaskCard')[0];await RTR.act(async()=>card.props.onOpen(card.props.group));assert.deepEqual(h.calls,[['open','b']]);await h.stop();
});
test('UX06 clear preserves role and outcome choices while restoring groups',async()=>{
 const h=await setup({roleFilter:'narucilac',historyFilter:'completed'});await enter(h.r,'Ana');await enter(h.r,'');assert.equal(data(h.r).length,2);assert.deepEqual(h.calls,[]);await h.stop();
});
test('UX06 no match offers clear, not a claim of no collaborations',async()=>{
 const h=await setup();await enter(h.r,'nepostojeci');
 const empty=target(h.r,'Nema rezultata u ovom pregledu');await RTR.act(async()=>empty.props.primary.onPress());assert.equal(data(h.r).length,2);await h.stop();
});
for(const flag of ['refreshError','refreshing'])test('UX06 '+flag+' does not declare complete no-results',async()=>{
 const h=await setup({[flag]:true});await enter(h.r,'nepostojeci');assert.ok(target(h.r,'Rezultati pretrage nisu potvrđeni'));assert.equal(nodes(h.r,n=>n.props.title==='Nema rezultata u ovom pregledu').length,0);await h.stop();
});
test('UX06 error/loading hide search results and preserve recovery',async()=>{
 const h=await setup();await enter(h.r,'Ana');await h.update({error:true});assert.equal(data(h.r).length,0);assert.ok(target(h.r,'Ne možemo da učitamo Dogovore'));
 await h.update({error:false,loading:true});assert.equal(data(h.r).length,0);assert.equal(nodes(h.r,n=>n.type==='SkeletonList'&&n.props.label==='Učitavamo Dogovore').length,1,'cards of the same shape stand in while loading');await h.stop();
});
test('UX06 history uses separate query and does not leak active results',async()=>{
 const h=await setup({items:[row('a'),row('b',{stanje:'COMPLETED',naslov:'Montaža'})]});await enter(h.r,'Selidba');
 await h.update({section:'history'});assert.equal(input(h.r).props.value,'');await enter(h.r,'Montaža');assert.equal(data(h.r)[0].task.items[0].id,'b');
 await h.update({section:'active'});assert.equal(input(h.r).props.value,'Selidba');assert.equal(data(h.r)[0].task.items[0].id,'a');await h.stop();
});
test('UX06 clearing the search restores the list and normal scroll survives search',async()=>{
 const h=await setup();await RTR.act(async()=>nodes(h.r,n=>n.type==='FlatList')[0].props.onScroll({nativeEvent:{contentOffset:{y:420}}}));
 await enter(h.r,'Ana');assert.equal(nodes(h.r,n=>n.type==='FlatList')[0].props.contentOffset.y,0);
 await enter(h.r,'');assert.equal(data(h.r).length,2);assert.equal(nodes(h.r,n=>n.type==='FlatList')[0].props.contentOffset.y,420);await h.stop();
});
test('V17 Dogovori separates lifecycle from applied filters and changing lifecycle clears the active-only waiting filter',async()=>{
 const h=await setup({confirmationOnly:true});
 assert.deepEqual(lifecycle(h.r).props.options.map(c=>c.label),['Aktivni','Prethodni']);
 assert.deepEqual(applied(h.r).map(c=>c.label),['Čeka Vas']);
 await RTR.act(async()=>lifecycle(h.r).props.onChange('history'));assert.deepEqual(h.calls,[['section','history'],['confirmation',false]]);await h.stop();
});
test('Dogovori history: back and lifecycle remain reachable in every read state',async()=>{
 const h=await setup({items:[],section:'history'});assert.equal(lifecycle(h.r).props.value,'history');
 const back=nodes(h.r,n=>n.type==='ChromeIconButton'&&n.props.label==='Nazad na aktivne Dogovore')[0];await RTR.act(async()=>back.props.onPress());
 assert.deepEqual(h.calls.at(-1),['section','active']);
 for(const state of [{loading:true,error:false},{loading:false,error:true},{refreshError:true}]){await h.update(state);assert.equal(lifecycle(h.r).props.value,'history');}
 await h.stop();
});

test('V17 Dogovori render the authorized root header, reveal its search on demand and retain filters/history back',async()=>{
 const calls=[];
 const header=React.createElement('ScreenHeader',{title:'Dogovori'},
  React.createElement('HeaderCalendar',{onPress:()=>calls.push('calendar')}),
  React.createElement('AccountEntry',{accountId:'current-account'}));
 const search={open:false,query:'',onChange:value=>calls.push(['query',value]),onToggle:()=>calls.push('toggle')};
 const h=await setup({header,search});
 try{
  assert.equal(nodes(h.r,n=>n.type==='ScreenHeader').length,1,'the injected live header is mounted once');
  assert.equal(nodes(h.r,n=>n.type==='AccountEntry')[0].props.accountId,'current-account');
  assert.equal(input(h.r),undefined,'root search stays closed until its authorized control opens it');
  assert.equal(nodes(h.r,n=>n.props.label==='Nazad na Početnu').length,0,'a root tab has no duplicate detail Back');
  await RTR.act(async()=>nodes(h.r,n=>n.type==='HeaderCalendar')[0].props.onPress());
  assert.deepEqual(calls,['calendar']);
  await h.update({search:{...search,open:true}});
  assert.ok(input(h.r));await enter(h.r,'Ana');assert.deepEqual(calls.at(-1),['query','Ana']);
  await h.update({search:{...search,open:true,query:'Ana'}});
  assert.deepEqual(data(h.r).map(item=>item.task.items[0].id),['b']);
  await press(target(h.r,'Filteri'));
  assert.ok(panel(h.r));await openPeriod(h.r);
  assert.equal(nodes(h.r,n=>n.type==='DateRangeGrid').length,1,'period is reachable in the shared filter panel');
  await RTR.act(async()=>panel(h.r).props.onClose());
  assert.equal(nodes(h.r,n=>n.type==='DateRangeGrid').length,0);
  assert.equal(input(h.r).props.value,'Ana','closing filters preserves the current search');
  await h.update({section:'history',search});
  assert.equal(input(h.r),undefined);
  await press(target(h.r,'Nazad na aktivne Dogovore'));
  assert.deepEqual(h.calls.at(-1),['section','active']);
  for(const patch of [{loading:true,error:false},{loading:false,error:true},{error:false,refreshError:true}]){
   await h.update(patch);
   assert.equal(nodes(h.r,n=>n.type==='ScreenHeader').length,1);
   assert.ok(target(h.r,'Filteri'));
   assert.ok(target(h.r,'Nazad na aktivne Dogovore'));
  }
 }finally{await h.stop();}
});

const {agreementMenuActions, MENU_WAIT_REASON}=h.load('src/ui/agreements/agreementMenu.ts');
const menuInput={party:true,hasOther:true,active:true,requester:true,canChange:true,hasLocation:true,problemFree:true,enabled:true};
const menuLabels={task:'Otvorite izvorni zadatak',change:'Promenite termin ili uslove',location:'Tačna adresa i lokacija',problem:'Prijavite problem u Dogovoru',cancel:'Otkažite Dogovor',safety:'Prijavite ili blokirajte osobu'};
const menuCommandNames={task:'onOpenTask',change:'onChange',location:'onLocation',problem:'onProblem',cancel:'onCancel',safety:'onSafety'};
test('Agreement menu uses professional actions for both roles and preserves each original command',()=>{
 const calls=[];const commands=Object.fromEntries(Object.entries(menuCommandNames).map(([key,name])=>[name,()=>calls.push(key)]));
 for(const requester of [true,false]){
  const actions=agreementMenuActions({...menuInput,requester},commands);
  const keys=requester?['task','location','problem','cancel','safety']:['task','problem','cancel','safety']; // no 'change' row: terms are not renegotiated (owner, 25.11.2026)
  assert.deepEqual(actions.map(x=>x.key),keys);assert.deepEqual(calls,[]);
  for(const action of actions){assert.equal(action.label,menuLabels[action.key]);assert.equal(action.disabled,false);assert.equal(action.onPress,commands[menuCommandNames[action.key]]);action.onPress();}
  assert.deepEqual(calls.splice(0),keys);assert.deepEqual(actions.filter(x=>x.destructive).map(x=>x.key),['cancel','safety']);
 }
});
test('Agreement menu keeps unauthorized, terminal, problem and pending-command boundaries',()=>{
 const noop=()=>{};const commands=Object.fromEntries(Object.values(menuCommandNames).map(name=>[name,noop]));
 assert.deepEqual(agreementMenuActions({...menuInput,party:false},commands),[]);
 assert.deepEqual(agreementMenuActions({...menuInput,active:false},commands).map(x=>x.key),['task','safety']);
 assert.deepEqual(agreementMenuActions({...menuInput,canChange:false,problemFree:false},commands).map(x=>x.key),['task','location','safety']);
 for(const action of agreementMenuActions({...menuInput,enabled:false},commands)){assert.equal(action.disabled,true);assert.equal(action.reason,MENU_WAIT_REASON);}
});

async function completionSetup(worker,patch={}){
 const mocks=createHarness();
 mocks.stubs['src/ui/product/ProductSheet.tsx']={ProductSheet:p=>React.createElement('ProductSheet',p,p.children(),p.footer())};
 mocks.stubs['src/ui/product/ProductDetails.tsx']={ProductFacts:mocks.host('ProductFacts'),ProductFact:mocks.host('ProductFact')};
 const Component=mocks.load('src/ui/agreements/AgreementCompletionReview.tsx').AgreementCompletionReview;
 const calls=[];const agreement=row('accepted',{vremeTekst:'10. novembar u 14:00',pokrivenost:{popunjeno:2},osnovaCene:'HOURLY',problemOtvoren:true,...patch});
 const r=await mount(Component,{agreement,worker,confirm:()=>calls.push('confirm'),back:()=>calls.push('back')});
 return{r,calls,agreement,stop:()=>unmount(r)};
}
for(const worker of [true,false])test('Agreement completion '+(worker?'worker':'owner')+' preserves accepted facts and confirms only after explicit action',async()=>{
 const h=await completionSetup(worker);
 const facts=nodes(h.r,n=>n.type==='ProductFact');
 assert.deepEqual(facts.map(n=>[n.props.label,n.props.value]),[
  ['Dogovoreni termin','10. novembar u 14:00'],['Dogovoreni broj ljudi','2 osobe'],['Dogovorena cena','1.200 RSD/sat po osobi']]);
 const copy=nodes(h.r,n=>n.type==='T').flatMap(n=>n.children).filter(x=>typeof x==='string');
 assert.ok(copy.includes(worker?'Prijavljeni problem ostaje sačuvan. Automatski završetak je zaustavljen.':'Prijavljeni problem ostaje sačuvan. Ovom potvrdom ipak završavate Dogovor. Prijava problema ne znači da je neko kriv.'));
 assert.deepEqual(h.calls,[]);
 await press(target(h.r,worker?'Da, zadatak je gotov':'Da, potvrdite završetak'));assert.deepEqual(h.calls,['confirm']);
 await RTR.act(async()=>nodes(h.r,n=>n.type==='ProductSheet')[0].props.onClose());assert.deepEqual(h.calls,['confirm','back']);await h.stop();
});
test('Agreement completion never invents a price or basis when accepted metadata is absent',async()=>{
 const h=await completionSetup(false,{cena:{prikaz:''},osnovaCene:null,problemOtvoren:false});
 const price=nodes(h.r,n=>n.type==='ProductFact'&&n.props.art==='money')[0];
 assert.equal(price.props.value,'Iznos nije sačuvan');assert.equal(price.props.label,'Dogovorena cena');assert.equal(price.props.prominentAs,'label');assert.deepEqual(h.calls,[]);await h.stop();
});
