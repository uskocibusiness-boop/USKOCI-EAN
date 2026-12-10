'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {React,RTR,createHarness,deferred,mount,nodes,target,press,unmount}=require('./ux-component-harness.cjs');
const MODULE='src/ui/workerProfile/ApplicationServiceOffer.tsx';
const input={accountId:'owner',accountRevision:1,applicationId:'application',applicationVersion:1,needId:'need',profileId:'profile'};
const result=state=>({ok:true,podatak:state==='NONE'?{state,offer:{service:'Krečenje',categoryId:'category',modes:['ON_SITE'],providerCapacity:'PRIVATE',capacityRevision:2}}:{state,service:'Krečenje',categoryId:'category',mode:'ON_SITE',selectedModes:['ON_SITE'],declaration:{capacity:'PRIVATE',previousRevision:2}}});
const alreadyPresent={ok:false,kod:'APPLICATION_SERVICE_ALREADY_PRESENT',poruka:'Ova usluga i način rada već su u Vašem profilu.'};
async function setup(reads=[result('SAVED')],props={}){
 const calls=[],timers=new Map(),focus={};let i=0,tid=0;const control={valid:true,read:()=>reads[Math.min(i++,reads.length-1)],save:()=>result('SAVED')};
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(()=>{focus.callback=fn;focus.cleanup=fn();return()=>{focus.cleanup?.();focus.cleanup=null;};},[fn])},
  'src/data/applicationServiceClientService.ts':{applicationServiceAccountCurrent:()=>control.valid,applicationServiceClientService:{
   read:async (value,prepare=false,modes,declaration,identity)=>{calls.push({kind:'read',prepare,input:{...value},...(modes?{modes:[...modes]}:{}),...(declaration?{declaration}:{}),...(identity?{identity}:{})});return await control.read(value,prepare,modes,declaration,identity);},
   save:async (value,review)=>{calls.push({kind:'save',input:{...value}});return await control.save(value,review);},
  }},
 },{[MODULE]:{setTimeout:fn=>{timers.set(++tid,fn);return tid;},clearTimeout:id=>timers.delete(id)}});
 const C=h.load(MODULE).ApplicationServiceOffer;const r=await mount(C,{input,openProfile:()=>calls.push({kind:'profile'}),...props});
 return {r,C,calls,timers,control,focus,
  blur:()=>{focus.cleanup?.();focus.cleanup=null;},refocus:()=>{focus.cleanup=focus.callback();},
  tick:async()=>{const next=timers.entries().next().value;assert.ok(next,'Queued timer');timers.delete(next[0]);await RTR.act(async()=>{next[1]();});},
  stop:()=>unmount(r),
 };
}
const count=(h,kind)=>h.calls.filter(x=>x.kind===kind).length;
const button=h=>nodes(h.r,n=>n.type==='V2Action')[0];
const alreadyNotice=h=>nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Ova usluga je već u Vašem profilu.'));

test('UX01 passive already-present service has no redundant offer or write',async()=>{
 const h=await setup([alreadyPresent]);
 assert.equal(nodes(h.r,n=>n.props.testID==='application-service-offer').length,0);
 assert.deepEqual(h.calls.map(x=>[x.kind,x.prepare]),[['read',false]]);await h.stop();
});
test('UX01 explicit add keeps already-present confirmation without a duplicate Save',async()=>{
 const h=await setup([result('NONE'),alreadyPresent]);await press(target(h.r,'Dodajte'));
 assert.equal(alreadyNotice(h).length,1);assert.equal(count(h,'save'),0);
 assert.deepEqual(h.calls.filter(x=>x.kind==='read').map(x=>x.prepare),[false,true]);
 await RTR.act(async()=>{h.blur();h.refocus();});assert.equal(alreadyNotice(h).length,1);
 assert.equal(h.calls.at(-1).prepare,false);assert.equal(count(h,'save'),0);await h.stop();
});
test('UX01 uncertain explicit add can confirm already-present through a read-only retry',async()=>{
 const h=await setup([result('NONE'),{ok:false,kod:'APPLICATION_SERVICE_UNCONFIRMED',poruka:'Nepoznat ishod.'},alreadyPresent]);
 await press(target(h.r,'Dodajte'));assert.equal(button(h).props.error,'Nepoznat ishod.');
 await press(target(h.r,'Pokušajte ponovo'));assert.equal(alreadyNotice(h).length,1);
 assert.deepEqual(h.calls.filter(x=>x.kind==='read').map(x=>x.prepare),[false,true,false]);assert.equal(count(h,'save'),0);await h.stop();
});
test('UX01 hidden passive service does not hide a later check failure',async()=>{
 const h=await setup([alreadyPresent,{ok:false,kod:'APPLICATION_SERVICE_UNCONFIRMED',poruka:'Nepoznat ishod.'}]);
 await RTR.act(async()=>{h.blur();h.refocus();});
 assert.equal(button(h).props.error,'Nepoznat ishod.');assert.equal(button(h).props.label,'Pokušajte ponovo');
 assert.equal(alreadyNotice(h).length,0);assert.equal(count(h,'save'),0);await h.stop();
});
test('UX01 explicit confirmation does not carry over to a new account owner',async()=>{
 const h=await setup([result('NONE'),alreadyPresent]);await press(target(h.r,'Dodajte'));
 assert.equal(alreadyNotice(h).length,1);
 await RTR.act(async()=>h.r.update(React.createElement(h.C,{input:{...input,accountId:'new-owner',accountRevision:2},openProfile:()=>{}})));
 assert.equal(nodes(h.r,n=>n.props.testID==='application-service-offer').length,0);
 assert.equal(h.calls.at(-1).input.accountId,'new-owner');assert.equal(h.calls.at(-1).prepare,false);
 assert.equal(count(h,'save'),0);await h.stop();
});

test('UX01 blur while polling settles local wait; return reads once without Save',async()=>{
 const h=await setup([result('SAVED'),result('CONFIRMED')]);assert.equal(h.timers.size,1);
 await RTR.act(async()=>h.blur());assert.equal(h.timers.size,0);assert.equal(count(h,'read'),1);
 await RTR.act(async()=>h.refocus());assert.equal(count(h,'read'),2);assert.equal(count(h,'save'),0);
 assert.ok(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Dodato u radni profil.')).length);await h.stop();
});
test('UX01 same-tick blur/refocus queues one fresh read after old finally',async()=>{
 const h=await setup([result('SAVED'),result('NONE')]);
 await RTR.act(async()=>{h.blur();h.refocus();});assert.equal(count(h,'read'),2);assert.equal(button(h).props.loading,false);
 assert.ok(h.calls.every(x=>x.kind!=='read'||x.prepare===false));await h.stop();
});
test('UX01 pending read serializes fast refocus and ignores obsolete result',async()=>{
 const old=deferred();const h=await setup([old.promise,result('NONE')]);
 await RTR.act(async()=>{h.blur();h.refocus();h.blur();h.refocus();});assert.equal(count(h,'read'),1);
 await RTR.act(async()=>old.resolve(result('CONFIRMED')));assert.equal(count(h,'read'),2);assert.equal(button(h).props.loading,false);
 assert.equal(count(h,'save'),0);await h.stop();
});
test('UX01 unmount cancels local wait without further network reads',async()=>{
 const h=await setup();await h.stop();assert.equal(h.timers.size,0);assert.equal(count(h,'read'),1);assert.equal(count(h,'save'),0);
});
test('UX01 normal explicit addition saves once and observes confirmation',async()=>{
 const h=await setup([result('NONE'),result('READY'),result('CONFIRMED')]);
 await press(target(h.r,'Dodajte'));assert.equal(count(h,'save'),1);assert.deepEqual(h.calls.filter(x=>x.kind==='read').map(x=>x.prepare),[false,true,false]);await h.stop();
});
test('UX01 leaving before preparation resolves cannot turn stale consent into Save',async()=>{
 const h=await setup([result('NONE')]);const pending=deferred();h.control.read=()=>pending.promise;
 await press(target(h.r,'Dodajte'));await RTR.act(async()=>{h.blur();h.refocus();});
 h.control.read=()=>result('NONE');await RTR.act(async()=>pending.resolve(result('READY')));
 assert.equal(count(h,'save'),0);assert.equal(count(h,'read'),3);assert.equal(h.calls.at(-1).prepare,false);await h.stop();
});
test('UX01 pending Save is not duplicated or unlocked by blur/refocus',async()=>{
 const h=await setup([result('NONE'),result('READY'),result('CONFIRMED')]);const pending=deferred();h.control.save=()=>pending.promise;
 await press(target(h.r,'Dodajte'));assert.equal(count(h,'save'),1);
 await RTR.act(async()=>{h.blur();h.refocus();button(h).props.onPress();});assert.equal(count(h,'save'),1);assert.equal(count(h,'read'),2);
 await RTR.act(async()=>pending.resolve(result('SAVED')));assert.equal(count(h,'read'),3);assert.equal(count(h,'save'),1);assert.equal(h.calls.at(-1).prepare,false);await h.stop();
});
test('UX01 changed account cannot accept late result or start a recovery read',async()=>{
 const old=deferred();const h=await setup([old.promise]);h.control.valid=false;
 await RTR.act(async()=>{h.blur();h.refocus();});await RTR.act(async()=>old.resolve(result('CONFIRMED')));
 assert.equal(count(h,'read'),1);assert.equal(count(h,'save'),0);
 assert.equal(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Dodato u radni profil.')).length,0);await h.stop();
});
test('UX01 changed owner does not let prior result replace new profile state',async()=>{
 const old=deferred();const h=await setup([old.promise,result('NONE')]);
 await RTR.act(async()=>h.r.update(React.createElement(h.C,{input:{...input,accountId:'new-owner',accountRevision:2},openProfile:()=>{}})));
 await RTR.act(async()=>old.resolve(result('CONFIRMED')));assert.equal(count(h,'read'),2);assert.equal(button(h).props.loading,false);
 assert.equal(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Dodato u radni profil.')).length,0);await h.stop();
});
test('UX01 uncertain retry remains read-only',async()=>{
 const h=await setup([{ok:false,kod:'APPLICATION_SERVICE_UNCONFIRMED',poruka:'Nepoznat ishod.'},result('NONE')]);
 await press(target(h.r,'Pokušajte ponovo'));assert.deepEqual(h.calls.map(x=>[x.kind,x.prepare]),[['read',false],['read',false]]);await h.stop();
});
test('UX01 observation stays bounded to four polling waits',async()=>{
 const h=await setup();for(let i=0;i<4;i++)await h.tick();assert.equal(h.timers.size,0);assert.equal(count(h,'read'),5);assert.equal(button(h).props.label,'Osvežite');assert.equal(button(h).props.loading,false);await h.stop();
});

test('UX01 changed application version cannot carry an earlier click into Save',async()=>{
 const old=deferred();const h=await setup([result('NONE')]);h.control.read=(value)=>value.applicationVersion===1?old.promise:result('NONE');
 await press(target(h.r,'Dodajte'));
 await RTR.act(async()=>h.r.update(React.createElement(h.C,{input:{...input,applicationVersion:2},openProfile:()=>{}})));
 await RTR.act(async()=>old.resolve(result('READY')));
 assert.equal(count(h,'save'),0);assert.equal(h.calls.at(-1).input.applicationVersion,2);assert.equal(h.calls.at(-1).prepare,false);await h.stop();
});

test('UX01 optional service choice is explicit and distinct from the application mode',async()=>{
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'category',modes:['ON_SITE','REMOTE'],providerCapacity:'PRIVATE',capacityRevision:7}};
 const h=await setup([{ok:true,podatak:offer},result('READY'),result('CONFIRMED')]);
 assert.equal(target(h.r,'Dodajte').props.disabled,true);
 await press(target(h.r,'Na oba načina'));
 assert.equal(target(h.r,'Dodajte').props.disabled,false);
 await press(target(h.r,'Dodajte'));
 assert.deepEqual(h.calls.find(c=>c.kind==='read'&&c.prepare).modes,['ON_SITE','REMOTE']);
 assert.equal(h.calls.find(c=>c.kind==='read'&&c.prepare).identity.categoryId,'category');
 assert.equal(h.calls.find(c=>c.kind==='read'&&c.prepare).identity.service,'Časovi francuskog');
 assert.equal(count(h,'save'),1);
 await h.stop();
});

test('UX01 missing service declaration is selected on existing card before one Save',async()=>{
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'category',modes:['ON_SITE','REMOTE'],providerCapacity:null,capacityRevision:0}};
 const h=await setup([{ok:true,podatak:offer},result('READY'),result('CONFIRMED')],{receiptOnly:true});
 const add='Dodajte uslugu u radni profil';
 assert.equal(target(h.r,add).props.disabled,true);
 await press(target(h.r,'Na oba načina'));
 assert.equal(target(h.r,add).props.disabled,true);
 await press(target(h.r,'Kao privatno lice'));
 assert.equal(target(h.r,add).props.disabled,false);
 await press(target(h.r,add));
 assert.deepEqual(h.calls.find(c=>c.kind==='read'&&c.prepare).declaration,{capacity:'PRIVATE',previousRevision:0});
 assert.equal(count(h,'save'),1);assert.equal(count(h,'profile'),0);await h.stop();
});
test('UX01 declining an unknown service offer performs no write',async()=>{
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'category',modes:['REMOTE'],providerCapacity:null,capacityRevision:0}};
 const h=await setup([{ok:true,podatak:offer}],{receiptOnly:true});
 await press(target(h.r,'Ne sada'));assert.equal(nodes(h.r,n=>n.props.testID==='application-service-offer').length,0);
 assert.deepEqual(h.calls.map(x=>[x.kind,x.prepare]),[['read',false]]);await h.stop();
});
test('UX01 passive optional service still hides transport failure and already-present service',async()=>{
 for(const response of [alreadyPresent,{ok:false,kod:'APPLICATION_SERVICE_UNCONFIRMED',poruka:'Veza nije dostupna.'}]){
  const h=await setup([response],{receiptOnly:true});
  assert.equal(nodes(h.r,n=>n.props.testID==='application-service-offer').length,0);
  assert.deepEqual(h.calls.map(x=>[x.kind,x.prepare]),[['read',false]]);
  await h.stop();
 }
});
test('UX01 optional profile-review fallback does not carry to another account',async()=>{
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'category',modes:['REMOTE'],providerCapacity:null,capacityRevision:0}};
 const h=await setup([{ok:true,podatak:offer},alreadyPresent],{receiptOnly:true});
 assert.equal(nodes(h.r,n=>n.props.testID==='application-service-offer').length,1);
 await RTR.act(async()=>h.r.update(React.createElement(h.C,{input:{...input,accountId:'new-owner',accountRevision:2},receiptOnly:true,openProfile:()=>{}})));
 assert.equal(nodes(h.r,n=>n.props.testID==='application-service-offer').length,0);
 assert.equal(count(h,'save'),0);await h.stop();
});


test('UX01 changed canonical offer resets previously selected modes and capacity',async()=>{
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'category',modes:['ON_SITE','REMOTE'],providerCapacity:null,capacityRevision:0}};
 const changed={...offer,offer:{...offer.offer,service:'Časovi engleskog',categoryId:'other'}};
 const h=await setup([{ok:true,podatak:offer},{ok:true,podatak:changed}],{receiptOnly:true});
 const add='Dodajte uslugu u radni profil';
 await press(target(h.r,'Na oba načina'));await press(target(h.r,'Kao privatno lice'));
 assert.equal(target(h.r,add).props.disabled,false);
 await RTR.act(async()=>{h.blur();h.refocus();});
 assert.equal(target(h.r,add).props.disabled,true);
 assert.equal(count(h,'save'),0);assert.ok(h.calls.every(x=>x.kind!=='read'||!x.prepare));await h.stop();
});

 test('UX01 pending new owner read never renders the old service or consent',async()=>{
 const pending=deferred();
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'old-category',modes:['ON_SITE','REMOTE'],providerCapacity:null,capacityRevision:0}};
 const h=await setup([{ok:true,podatak:offer},pending.promise]);
 await press(target(h.r,'Na oba načina'));await press(target(h.r,'Kao privatno lice'));
 assert.equal(target(h.r,'Dodajte').props.disabled,false);
 const priorClick=target(h.r,'Dodajte').props.onPress;
 await RTR.act(async()=>h.r.update(React.createElement(h.C,{input:{...input,accountId:'new-owner',accountRevision:2},openProfile:()=>{}})));
 assert.equal(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Časovi francuskog')).length,0);
 assert.equal(nodes(h.r,n=>n.type==='V2Action'&&n.props.label==='Na oba načina').length,0);
 await RTR.act(async()=>priorClick());
 assert.equal(count(h,'save'),0);assert.ok(h.calls.every(c=>c.kind!=='read'||!c.prepare));
 await RTR.act(async()=>pending.resolve({ok:true,podatak:{...offer,offer:{...offer.offer,service:'Časovi engleskog',categoryId:'new-category'}}}));
 assert.equal(target(h.r,'Dodajte').props.disabled,true);
 assert.equal(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Časovi engleskog')).length,1);
 await h.stop();
 });


test('UX01 callbacks from an earlier same-application offer cannot replay selection or consent after refetch',async()=>{
 const offer={state:'NONE',offer:{service:'Časovi francuskog',categoryId:'category',modes:['ON_SITE','REMOTE'],providerCapacity:null,capacityRevision:0}};
 const changed={...offer,offer:{...offer.offer,service:'Časovi engleskog',categoryId:'other',capacityRevision:1}};
 const h=await setup([{ok:true,podatak:offer},{ok:true,podatak:changed}],{receiptOnly:true});
 try {
  const add='Dodajte uslugu u radni profil';
  await press(target(h.r,'Na oba načina'));await press(target(h.r,'Kao privatno lice'));
  const oldAdd=target(h.r,add).props.onPress,oldMode=target(h.r,'Na oba načina').props.onPress;
  const oldCapacity=target(h.r,'Kao privatno lice').props.onPress;
  await RTR.act(async()=>{h.blur();h.refocus();});
  assert.equal(target(h.r,add).props.disabled,true);
  await RTR.act(async()=>{oldMode();oldCapacity();oldAdd();});
  assert.equal(target(h.r,add).props.disabled,true);
  assert.deepEqual(h.calls.map(c=>[c.kind,c.prepare]),[['read',false],['read',false]]);
  await press(target(h.r,'Na oba načina'));await press(target(h.r,'Kao privatno lice'));
  assert.equal(target(h.r,add).props.disabled,false,'fresh explicit choices remain available');
 } finally { await h.stop(); }
});


test('UX01 recovered signed review overrides an earlier unsigned mode and displays its declaration before explicit Save',async()=>{
 const offer={state:'NONE',offer:{service:'Krečenje',categoryId:'category',modes:['ON_SITE','REMOTE'],providerCapacity:null,capacityRevision:2}};
 const signed={...result('READY').podatak,selectedModes:['ON_SITE','REMOTE'],declaration:{capacity:'BUSINESS',previousRevision:2}};
 const h=await setup([{ok:true,podatak:offer},{ok:true,podatak:signed},{ok:true,podatak:signed},result('CONFIRMED')],{receiptOnly:true});
 try {
  const add='Dodajte uslugu u radni profil';
  await press(target(h.r,'Na licu mesta'));await press(target(h.r,'Kao privatno lice'));
  assert.equal(target(h.r,add).props.disabled,false);
  await RTR.act(async()=>{h.blur();h.refocus();});
  assert.equal(count(h,'save'),0,'passive recovery never restores consent');
  assert.ok(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Na oba načina')).length);
  assert.ok(nodes(h.r,n=>n.type==='T'&&JSON.stringify(n.props.children).includes('Trgovac')).length);
  await press(target(h.r,add));
  const prepare=h.calls.find(c=>c.kind==='read'&&c.prepare);
  assert.deepEqual(prepare.modes,['ON_SITE','REMOTE']);
  assert.deepEqual(prepare.declaration,{capacity:'BUSINESS',previousRevision:2});
  assert.equal(count(h,'save'),1);
 } finally { await h.stop(); }
});
