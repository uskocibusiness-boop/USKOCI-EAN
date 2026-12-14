'use strict';
// WI-20: a saved service reads ON_SITE, REMOTE and BOTH differently, and only from confirmed modes.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {React,RTR,createHarness,mount,nodes,press,unmount}=require('./ux-component-harness.cjs');
const {savedServiceScope,savedServiceScopeText,decodeWorkerSavedServices}=createHarness().load('src/contracts/workerSavedServices.ts');
const svc=(...modes)=>({service:'Moleraj',status:'CONFIRMED',modes:modes.map(([mode,status])=>({mode,status,handoff:null}))});

test('three confirmed scopes, three different spoken texts',()=>{
 assert.equal(savedServiceScope(svc(['ON_SITE','CONFIRMED'])),'ON_SITE');
 assert.equal(savedServiceScope(svc(['REMOTE','CONFIRMED'])),'REMOTE');
 assert.equal(savedServiceScope(svc(['ON_SITE','CONFIRMED'],['REMOTE','CONFIRMED'])),'BOTH');
 const texts=['ON_SITE','REMOTE','BOTH'].map(k=>savedServiceScopeText[k]);
 assert.equal(new Set(texts).size,3);
});
test('an unconfirmed or pending second mode never shows as BOTH; no confirmed mode -> no scope',()=>{
 assert.equal(savedServiceScope(svc(['ON_SITE','CONFIRMED'],['REMOTE','PENDING'])),'ON_SITE');
 assert.equal(savedServiceScope(svc(['ON_SITE','UNCONFIRMED'],['REMOTE','CONFIRMED'])),'REMOTE');
 assert.equal(savedServiceScope(svc(['REMOTE','PENDING'])),null);
 assert.equal(savedServiceScope(undefined),null);
});
test('decoded server rows feed the same mapper',()=>{
 const rows=decodeWorkerSavedServices([{service:'Lektura',status:'CONFIRMED',modes:[
  {mode:'ON_SITE',status:'CONFIRMED',handoff:null},{mode:'REMOTE',status:'CONFIRMED',handoff:null}]}]);
 assert.equal(savedServiceScope(rows[0]),'BOTH');
});
function savedHarness(){
 // Native Modal is inert here; its existing Back/outside-dismiss contract is
 // qualified separately. Render the actual service body and navigation action.
 const h=createHarness({'src/ui/product/ProductSheet.tsx':{ProductSheet:p=>React.createElement('ProductSheet',
  {title:p.title,onClose:p.onClose},p.children(p.onClose),p.footer?.(p.onClose))}});
 return h.load('src/ui/workerProfile/WorkerProfileSaved.tsx').WorkerProfileSaved;
}
const area={kind:'CITY',countryCode:'RS',label:'Novi Sad',city:'Novi Sad',sourceRef:'osm:relation:1949020',latitude:45.26,longitude:19.84,radiusKm:null};
const savedProps=services=>({draft:{ime:'Ana',biografija:'Zajednička biografija.',vestine:['Zastareli nacrt'],workAreas:[area]},
 status:null,disabled:false,openConversation:()=>{},executionModes:{kind:'confirmed',modes:['ON_SITE','REMOTE'],services}});
const serviceButton=(r,name)=>nodes(r,n=>n.type==='Press'&&n.props.accessibilityHint==='Otvara pregled sačuvanih podataka o usluzi.'
 &&n.props.accessibilityLabel.startsWith(name+','))[0];
test('V17 service rows and details show all three confirmed scopes; REMOTE never inherits the shared area',async t=>{
 const services=[['Lokalno',[['ON_SITE','CONFIRMED']]],['Udaljeno',[['REMOTE','CONFIRMED']]],['Oba',[['ON_SITE','CONFIRMED'],['REMOTE','CONFIRMED']]]]
  .map(([name,modes])=>({...svc(...modes),service:name,providerCapacity:{capacity:'PRIVATE',revision:1}}));
 const r=await mount(savedHarness(),savedProps(services));t.after(()=>unmount(r));
 const visible=nodes(r,n=>n.props.testID==='worker-saved-service-scope')
  .map(n=>[n.props.children].flat(Infinity).filter(value=>typeof value==='string').join(''));
 assert.deepEqual(visible,['na lokaciji','na daljinu','na lokaciji i na daljinu']);
 for(const service of services){
  const scope=savedServiceScope(service);const button=serviceButton(r,service.service);
  assert.ok(button.props.accessibilityLabel.includes(savedServiceScopeText[scope]));await press(button);
  const sheet=nodes(r,n=>n.type==='ProductSheet')[0];
  const facts=sheet.findAll(n=>n.type==='ListRow');
  assert.equal(facts.find(n=>n.props.title==='Način rada').props.subtitle,savedServiceScopeText[scope]);
  assert.equal(facts.some(n=>n.props.title==='Područje dolaska'),scope!=='REMOTE');
  assert.equal(facts.find(n=>n.props.title==='Svojstvo pružaoca usluge').props.subtitle,'Privatno lice');
  await RTR.act(async()=>sheet.props.onClose());
 }
 assert.equal(nodes(r,n=>n.props.children==='Zastareli nacrt').length,0,'owned service read replaces stale draft names');
});
test('service disclosure uses the same AI topic, respects read-only state and disappears when the owned service is removed',async t=>{
 const service={...svc(['ON_SITE','CONFIRMED'],['REMOTE','PENDING']),service:'Popravke',status:'PENDING',providerCapacity:{capacity:'UNKNOWN',revision:0}};
 const edits=[],C=savedHarness(),props={...savedProps([service]),openConversation:part=>edits.push(part)};
 const r=await mount(C,props);t.after(()=>unmount(r));
 await press(serviceButton(r,'Popravke'));
 assert.equal(nodes(r,n=>n.type==='ProductSheet')[0].findAll(n=>n.type==='ListRow'&&n.props.title==='Način rada')[0].props.subtitle,'na lokaciji');
 await press(nodes(r,n=>n.type==='V2Action'&&n.props.label==='Uredite kroz razgovor')[0]);
 assert.deepEqual(edits,['skills']);assert.equal(nodes(r,n=>n.type==='ProductSheet').length,0);
 await RTR.act(async()=>r.update(React.createElement(C,{...props,readOnly:true})));
 await press(serviceButton(r,'Popravke'));
 assert.equal(nodes(r,n=>n.type==='V2Action'&&n.props.label==='Uredite kroz razgovor').length,0);
 await RTR.act(async()=>r.update(React.createElement(C,{...props,executionModes:{kind:'confirmed',modes:['REMOTE'],services:[]}})));
 assert.equal(nodes(r,n=>n.type==='ProductSheet').length,0,'removed fact cannot remain in an open local snapshot');
 assert.deepEqual(edits,['skills'],'opening/refreshing facts performs no command');
});
