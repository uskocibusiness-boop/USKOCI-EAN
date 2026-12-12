'use strict';
// WI-23 phase A (O-01, O-11): after a manual application the worker is offered to add the service to JA MOGU, but the
// client never calls a signature the server does not have (DEV SELECT 04.12.2026: only the 5-arg
// rpc_worker_service_from_application; no *_with_scope_v2 function).
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {React,RTR,createHarness,mount,nodes,target,press,unmount,ROOT}=require('./ux-component-harness.cjs');
const MODULE='src/ui/workerProfile/ApplicationServiceOffer.tsx';
const input={accountId:'owner',accountRevision:1,applicationId:'application',applicationVersion:1,needId:'need',profileId:'profile'};

function setup(built,scopeBuilt=false){
 const calls=[];
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(()=>fn(),[fn])},
  'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>built,applicationScopeV2Built:()=>scopeBuilt},
  'src/data/applicationServiceClientService.ts':{applicationServiceAccountCurrent:()=>true,applicationServiceClientService:{
   read:async(...a)=>{calls.push(['read',a[1]===true]);return {ok:true,podatak:{state:'NONE'}};},
   save:async()=>{calls.push(['save']);return {ok:true,podatak:null};}}},
 });
 return {h,calls,C:h.load(MODULE).ApplicationReceiptServiceOffer};
}
const text=r=>nodes(r,n=>n.type==='T').map(n=>JSON.stringify(n.props.children)).join(' ');

test('flag off: the card stays after the application, is truthful, and makes 0 server calls',async()=>{
 const {C,calls}=setup(false);const opened=[];
 const r=await mount(C,{input,receiptOnly:true,openProfile:()=>{},service:'Krečenje',openConversation:s=>opened.push(s)});
 assert.equal(nodes(r,n=>n.props.testID==='application-service-suggestion').length,1);
 assert.match(text(r),/Usluga nije dodata\. Možete je dodati u JA MOGU\./);
 assert.doesNotMatch(text(r),/Dodato/);
 await press(target(r,'Dodajte ovu uslugu u JA MOGU'));
 assert.deepEqual(opened,['Krečenje'],'component sends only the service label; the owned entry creates the editable suggestion');
 assert.deepEqual(calls,[],'no read, prepare or save');
 const route=fs.readFileSync(path.join(ROOT,'src/app/(app)/prilike/[id]/prijava.tsx'),'utf8');
 assert.match(route,/rememberApplicationServiceSuggestion\(\{accountId,accountRevision\},service,\{/);
 await unmount(r);
});
test('flag off: "Ne sada" hides the card without touching the application',async()=>{
 const {C,calls}=setup(false);let dismissed=0;
 const r=await mount(C,{input,receiptOnly:true,openProfile:()=>{},service:'Krečenje',openConversation:()=>{},onDismiss:()=>dismissed++});
 await press(target(r,'Ne sada'));
 assert.equal(nodes(r,n=>n.props.testID==='application-service-suggestion').length,0);
 assert.equal(dismissed,1);assert.deepEqual(calls,[]);
 await unmount(r);
});
test('flag off: retired suggestion callbacks cannot navigate or dismiss a new receipt, and a fresh click is single-use',async()=>{
 const {C,calls}=setup(false),opened=[];let dismissed=0;
 const props={input,receiptOnly:true,openProfile:()=>{},service:'Krečenje',openConversation:s=>opened.push(s),onDismiss:()=>dismissed++};
 const r=await mount(C,props);
 try{
  const add='Dodajte ovu uslugu u JA MOGU';
  const oldAdd=target(r,add).props.onPress,oldDismiss=target(r,'Ne sada').props.onPress;
  await RTR.act(async()=>r.update(React.createElement(C,{...props,input:{...input,applicationVersion:2},service:'Časovi engleskog'})));
  await RTR.act(async()=>{oldAdd();oldDismiss();});
  assert.deepEqual(opened,[]);assert.equal(dismissed,0);
  const freshAdd=target(r,add).props.onPress,freshDismiss=target(r,'Ne sada').props.onPress;
  await RTR.act(async()=>{freshAdd();freshAdd();freshDismiss();});
  assert.deepEqual(opened,['Časovi engleskog']);assert.equal(dismissed,0);assert.deepEqual(calls,[]);
  assert.equal(nodes(r,n=>n.props.testID==='application-service-suggestion').length,0);
 }finally{await unmount(r)}
});

test('negative control: with the flag on, the signed v2 offer reads the server (so the 0 above is the gate)',async()=>{
 const {C,calls}=setup(true);
 const r=await mount(C,{input,openProfile:()=>{},service:'Krečenje',openConversation:()=>{}});
 assert.deepEqual(calls,[['read',false]]);
 await unmount(r);
});

test('signed v2 offer also lets the person continue in JA MOGU without Prepare or Save',async()=>{
 const calls=[],opened=[];
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(()=>fn(),[fn])},
  'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>true},
  'src/data/applicationServiceClientService.ts':{applicationServiceAccountCurrent:()=>true,applicationServiceClientService:{
   read:async(...args)=>{calls.push(['read',args[1]===true]);return {ok:true,podatak:{state:'NONE',offer:{
    service:'Selidbe',categoryId:'category',modes:['ON_SITE'],providerCapacity:'PRIVATE',capacityRevision:1}}};},
   save:async()=>{calls.push(['save']);throw new Error('SAVE_NOT_AUTHORIZED');},
  }},
 });
 const C=h.load(MODULE).ApplicationReceiptServiceOffer;
 const r=await mount(C,{input,receiptOnly:true,openProfile:()=>{},service:'Selidbe',openConversation:s=>opened.push(s)});
 try {
  await press(target(r,'Dopunite u razgovoru'));
  assert.deepEqual(opened,['Selidbe']);
  assert.deepEqual(calls,[['read',false]],'conversation choice never prepares or saves the service');
  assert.equal(nodes(r,n=>n.props.testID==='application-service-offer').length,0);
 } finally { await unmount(r); }
});

test('failed passive offer read keeps the editable JA MOGU path available',async()=>{
 const calls=[],opened=[];
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(()=>fn(),[fn])},
  'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>true},
  'src/data/applicationServiceClientService.ts':{applicationServiceAccountCurrent:()=>true,applicationServiceClientService:{
   read:async(...args)=>{calls.push(['read',args[1]===true]);return {ok:false,kod:'NETWORK',poruka:'Veza nije dostupna.'};},
   save:async()=>{calls.push(['save']);throw new Error('SAVE_NOT_AUTHORIZED');},
  }},
 });
 const C=h.load(MODULE).ApplicationReceiptServiceOffer;
 const r=await mount(C,{input,receiptOnly:true,openProfile:()=>{},service:'Selidbe',openConversation:s=>opened.push(s)});
 try {
  assert.equal(nodes(r,n=>n.props.testID==='application-service-offer').length,1);
  await press(target(r,'Dopunite u razgovoru'));
  assert.deepEqual(opened,['Selidbe']);
  assert.deepEqual(calls,[['read',false]]);
 } finally { await unmount(r); }
});

function loadData(rel,flag,scopeBuilt=false){
 const rpcs=[];
 const h=createHarness({
  'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>flag,applicationScopeV2Built:()=>scopeBuilt,APPLICATION_SCOPE_V2_UNAVAILABLE:'APPLICATION_EXECUTION_SCOPE_UNAVAILABLE',
   APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE:'Izbor načina izvršenja još nije dostupan. Osvežite zadatak.'},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:name=>{rpcs.push(name);throw new Error('NETWORK_FORBIDDEN_IN_TEST');}})},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id:input.accountId},accountRevision:1})},
  'src/data/workerAiClientService.ts':{decodeWorkerAiReview:()=>null,workerAiClientService:{save:async()=>{throw new Error('NO_SAVE');}}},
  'src/contracts/serviceHandoff.ts':{decodeServiceHandoff:()=>null},
 });
 return {mod:h.load(rel),rpcs};
}
test('flag off: the service client refuses before any rpc (no 10-arg call, not even a passive read)',async()=>{
 const {mod,rpcs}=loadData('src/data/applicationServiceClientService.ts',false);
 const id='11111111-1111-4111-8111-111111111111';
 const r=await mod.applicationServiceClientService.read({accountId:id,accountRevision:1,applicationId:id,applicationVersion:1,needId:id,profileId:id});
 assert.equal(r.ok,false);assert.equal(r.kod,'APPLICATION_SERVICE_OFFER_UNAVAILABLE');assert.deepEqual(rpcs,[]);
});
test('flag off: scope_v2 submit/readback/resolve are never called; the plain paths stay',()=>{
 const sel=fs.readFileSync(path.join(ROOT,'src/data/applicationSelectionClientService.ts'),'utf8');
 const ru4=fs.readFileSync(path.join(ROOT,'src/data/ru4Production.ts'),'utf8');
 for(const [src,name] of [[sel,'rpc_read_response_submit_result_with_scope_v2'],[sel,'rpc_submit_response_with_scope_v2'],[ru4,'rpc_resolve_stale_response_with_scope_v2']]){
  const call=src.indexOf(`'${name}'`),guard=src.lastIndexOf('applicationScopeV2Built()',call);
  assert.ok(guard>0&&call-guard<700,name+' is behind the gate just before the call');
 }
 const route=fs.readFileSync(path.join(ROOT,'src/app/(app)/prilike/[id]/prijava.tsx'),'utf8');
 assert.match(route,/const mixed=data\.need\.detalji\?\.geografija\?\.acceptsRemote===true \|\| scopes!==undefined/);
 assert.match(route,/if\(mixed&&!applicationScopeV2Built\(\)\)\{setValidation\(APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE\);return;\}/);
 assert.ok(route.indexOf('if(mixed&&!applicationScopeV2Built()')<route.indexOf('const command: PodnesiPrijavuKomanda'));
 assert.match(route,/applicationScopeV2Built\(\) \? data\.capacity\?\.executionScopes \?\? \[\] : \[\]/);
 const stale=fs.readFileSync(path.join(ROOT,'src/app/(app)/moje-prijave.tsx'),'utf8');
 assert.match(stale,/if \(action!=='WITHDRAW' && capacity\?\.facts\.matchingExecutionScopes!==undefined && !applicationScopeV2Built\(\)\)/);
 assert.ok(stale.indexOf("capacity?.facts.matchingExecutionScopes!==undefined && !applicationScopeV2Built()")<stale.indexOf('const intent: Intent = stale'));
 assert.match(stale,/applicationScopeV2Built\(\)\?session\.capacityReview\.facts\.matchingExecutionScopes:\[\]/);
 assert.match(route,/<ApplicationReceiptServiceOffer/);
});
test('gate defaults to off and only "1" turns it on',()=>{
 const {applicationServiceOfferV2Built}=createHarness().load('src/data/applicationServiceOfferGate.ts');
 assert.equal(applicationServiceOfferV2Built(undefined),false);
 assert.equal(applicationServiceOfferV2Built('true'),false);
 assert.equal(applicationServiceOfferV2Built('1'),true);
});


test('scope release does not enable the older signed service offer or make a profile RPC',async()=>{
 const {C,calls}=setup(false,true);const opened=[];
 const r=await mount(C,{input,receiptOnly:true,openProfile:()=>{},service:'Krečenje',openConversation:s=>opened.push(s)});
 try{
  await press(target(r,'Dodajte ovu uslugu u JA MOGU'));
  assert.deepEqual(opened,['Krečenje']);assert.deepEqual(calls,[]);
 }finally{await unmount(r)}
 const {mod,rpcs}=loadData('src/data/applicationServiceClientService.ts',false,true);
 const id='11111111-1111-4111-8111-111111111111';
 const result=await mod.applicationServiceClientService.read({accountId:id,accountRevision:1,applicationId:id,applicationVersion:1,needId:id,profileId:id});
 assert.equal(result.ok,false);assert.deepEqual(rpcs,[]);
});
test('independent scope flag is fail-closed and does not read the older offer setting',()=>{
 const {applicationScopeV2Built,applicationServiceOfferV2Built}=createHarness().load('src/data/applicationServiceOfferGate.ts');
 assert.equal(applicationScopeV2Built(null),false);
 assert.equal(applicationScopeV2Built('true'),false);
 assert.equal(applicationScopeV2Built('1'),true);
 assert.equal(applicationServiceOfferV2Built(null),false);
});


test('disabled direct service offer also fences Save of a previously prepared receipt',async()=>{
 const id='11111111-1111-4111-8111-111111111111';
 const intent={accountId:id,accountRevision:1,applicationId:id,applicationVersion:1,needId:id,profileId:id};
 const review=typedApplicationReview(id);
 const value={state:'READY',review,categoryId:id,service:'Krečenje',mode:'ON_SITE',handoff:null,selectedModes:['ON_SITE'],declaration:{capacity:'PRIVATE',previousRevision:1}};
 // Use the actual signed review decoder; mock only transport and shared Save.
 const worker=createHarness({
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw Error('NO_TRANSPORT_IN_DECODER_TEST');}},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id},accountRevision:1})},
  'src/data/aiNeedTurnStream.ts':{requestAiTurnStream:()=>{throw Error('NO_MODEL_IN_DECODER_TEST');}},
  'src/data/aiPreparedRecovery.ts':{checkAiPreparedRecovery:()=>{},resumeAiPreparedRecovery:()=>{}},
 }).load('src/data/workerAiClientService.ts');
 for(const enabled of [false,true]){
  const saves=[];
  const h=createHarness({
   'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>enabled,applicationScopeV2Built:()=>true},
   'src/store/sesija.ts':{sesijaSada:()=>({user:{id},accountRevision:1})},
   'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw new Error('NO_DIRECT_RPC');}},
   'src/contracts/serviceHandoff.ts':{decodeServiceHandoff:()=>null},
   'src/data/workerAiClientService.ts':{decodeWorkerAiReview:worker.decodeWorkerAiReview,workerAiClientService:{save:async(...args)=>{saves.push(args);return {ok:true};}}},
  });
  const result=await h.load('src/data/applicationServiceClientService.ts').applicationServiceClientService.save(intent,value);
  assert.equal(result.ok,enabled);
  if(!enabled)assert.equal(result.kod,'APPLICATION_SERVICE_OFFER_UNAVAILABLE');
  assert.deepEqual(saves,enabled?[[review,id]]:[]);
  if(enabled){
   const other='22222222-2222-4222-8222-222222222222';
   for(const changed of [{accountId:other},{profileId:other},{expiresAt:'not-a-date'},{expiresAt:'2099-02-30T00:00:00Z'},{expiresAt:'2000-01-01T00:00:00Z'},{applicationServiceSource:{...review.applicationServiceSource,applicationVersion:2}},{applicationServiceSource:{...review.applicationServiceSource,needId:other}},{applicationServiceSource:{...review.applicationServiceSource,categoryId:other}},{classificationCatalogSchema:undefined},{applicationServiceSource:undefined},{activate:true},{canAccept:false},{classificationCandidates:[]}]){
    const rejected=await h.load('src/data/applicationServiceClientService.ts').applicationServiceClientService.save(intent,{...value,review:{...review,...changed}});
    assert.equal(rejected.ok,false,JSON.stringify(changed));
    assert.equal(rejected.kod,'APPLICATION_SERVICE_EXPIRED');
   }
   for(const changed of [{handoff:{unexpected:true}},{mode:'REMOTE'},{selectedModes:['ON_SITE','ON_SITE']},
     {selectedModes:['REMOTE']},{selectedModes:undefined},{service:'Druga usluga'},{categoryId:other},
     {declaration:{capacity:'BUSINESS',previousRevision:1}},{declaration:{capacity:'PRIVATE',previousRevision:2}}]){
    const rejected=await h.load('src/data/applicationServiceClientService.ts').applicationServiceClientService.save(intent,{...value,...changed});
    assert.equal(rejected.ok,false,JSON.stringify(changed));
    assert.equal(rejected.kod,'APPLICATION_SERVICE_EXPIRED');
   }
   assert.deepEqual(saves,[[review,id]],'no shared Save for stale, malformed, foreign or changed displayed review');
  }
 }
});


test('receipt-only offer keeps confirmed result visible after explicit Save and dismisses without another write',async()=>{
 const calls=[],offer={state:'NONE',offer:{categoryId:'category',service:'Krečenje',modes:['ON_SITE'],providerCapacity:'PRIVATE',capacityRevision:2}};
 const ready={state:'READY',categoryId:'category',service:'Krečenje',mode:'ON_SITE',selectedModes:['ON_SITE'],declaration:{capacity:'PRIVATE',previousRevision:2}};
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(()=>fn(),[fn])},
  'src/data/applicationServiceClientService.ts':{applicationServiceAccountCurrent:()=>true,applicationServiceClientService:{
   read:async(...args)=>{calls.push(['read',args[1]===true]);return {ok:true,podatak:args[1]?ready:calls.some(x=>x[0]==='save')?{...ready,state:'CONFIRMED'}:offer};},
   save:async()=>{calls.push(['save']);return {ok:true,podatak:null};}}},
 });
 const C=h.load(MODULE).ApplicationServiceOffer;
 let dismissed=0;
 const r=await mount(C,{input,receiptOnly:true,openProfile:()=>{},onDismiss:()=>dismissed++});
 try{
  assert.deepEqual(calls,[['read',false]]);
  await press(target(r,'Dodajte uslugu u radni profil'));
  assert.deepEqual(calls,[['read',false],['read',true],['save'],['read',false]]);
  assert.match(text(r),/Dodato u radni profil/);
  await press(target(r,'U redu'));
  assert.equal(dismissed,1);
  assert.equal(nodes(r,n=>n.props.testID==='application-service-offer').length,0);
  assert.equal(calls.filter(x=>x[0]==='save').length,1);
 }finally{await unmount(r)}
});

test('uncertain initial read and uncertain Save can only recover through a fresh passive read',async()=>{
 const calls=[],offer={state:'NONE',offer:{categoryId:'category',service:'Krečenje',modes:['REMOTE'],providerCapacity:'PRIVATE',capacityRevision:1}};
 const ready={state:'READY',categoryId:'category',service:'Krečenje',mode:'REMOTE',selectedModes:['REMOTE'],declaration:{capacity:'PRIVATE',previousRevision:1}};
 let count=0;
 const h=createHarness({
  'expo-router':{useFocusEffect:fn=>React.useEffect(()=>fn(),[fn])},
  'src/data/applicationServiceClientService.ts':{applicationServiceAccountCurrent:()=>true,applicationServiceClientService:{
   read:async(...args)=>{calls.push(['read',args[1]===true]);if(args[1])return {ok:true,podatak:ready};
    count++;return count===1?{ok:false,kod:'APPLICATION_SERVICE_UNCONFIRMED',poruka:'Veza je prekinuta.'}:{ok:true,podatak:count===3?{...ready,state:'CONFIRMED'}:offer};},
   save:async()=>{calls.push(['save']);return {ok:false,kod:'APPLICATION_SERVICE_UNCONFIRMED',poruka:'Potvrda nije stigla.'};}}},
 });
 const C=h.load(MODULE).ApplicationServiceOffer;
 const r=await mount(C,{input,openProfile:()=>{}});
 try{
  assert.match(text(r),/Proverite stanje dodavanja usluge/);
  await press(target(r,'Pokušajte ponovo'));
  assert.deepEqual(calls,[['read',false],['read',false]]);
  await press(target(r,'Dodajte'));
  assert.deepEqual(calls,[['read',false],['read',false],['read',true],['save']]);
  assert.doesNotMatch(text(r),/Dodato u radni profil/);
  await press(target(r,'Pokušajte ponovo'));
  assert.deepEqual(calls,[['read',false],['read',false],['read',true],['save'],['read',false]]);
  assert.match(text(r),/Dodato u radni profil/);
 }finally{await unmount(r)}
});

function typedApplicationReview(id){
 const service='Krečenje',fingerprint='a'.repeat(64),mode='ON_SITE',slots=[{service,mode}];
 return {schemaVersion:'WORKER_PROFILE_V1',reviewId:id,conversationId:id,accountId:id,profileId:id,revision:1,
  profile:{displayName:'Test',bio:'',skills:[service],workAreas:[],
   location:{operatingCountryCode:'RS',city:'Novi Sad',radiusKm:15,approximatePosition:null},
   },
  activate:false,missingRequired:[],canAccept:true,expiresAt:new Date(Date.now()+60000).toISOString(),displayedContentDigest:'b'.repeat(64),
  classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCatalogVersion:1,classificationCatalogFingerprint:fingerprint,
  classificationCandidates:slots.map(slot=>({...slot,schema:'CATALOG_PROPOSAL_V2',version:1,catalogFingerprint:fingerprint,action:'REUSE_EXISTING',categoryId:id})),
  reviewedServiceModes:slots,equipmentPolicy:'PRESERVE_LEGACY_NO_WRITE_V1',providerCapacityPolicy:'SIGNED_PROVIDER_CAPACITY_V1',reviewedProviderCapacities:[{service,categoryId:id,capacity:'PRIVATE',previousRevision:1}],
  applicationServiceSource:{schema:'APPLICATION_SERVICE_SOURCE_V2',applicationId:id,applicationVersion:1,needId:id,needRevision:3,categoryId:id,service,
   applicationScope:mode,selectedModes:[mode],capacity:'PRIVATE',previousRevision:1}};
}
test('current 10-argument SQL review shape reaches the one signed Save',async()=>{
 const sql=fs.readFileSync(path.join(ROOT,'supabase/schema/current/public.rpc_worker_service_from_application__2d69dc39d42e8fb6.sql'),'utf8');
 assert.match(sql,/'equipmentPolicy','PRESERVE_LEGACY_NO_WRITE_V1'/,'fixture includes a field emitted by the current server');
 const id='11111111-1111-4111-8111-111111111111';
 const intent={accountId:id,accountRevision:1,applicationId:id,applicationVersion:1,needId:id,profileId:id};
 const review=typedApplicationReview(id);
 const payload={accountId:id,applicationId:id,applicationVersion:1,needId:id,profileId:id,state:'READY',
  service:'Krečenje',mode:'ON_SITE',categoryId:id,handoff:null,review,selectedModes:['ON_SITE']};
 const calls=[];
 const h=createHarness({
  'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>true},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id},accountRevision:1})},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{
   calls.push({name,args});
   const data=name==='rpc_worker_service_from_application'?payload:{reviewId:review.reviewId,conversationId:review.conversationId,
    accountId:id,profileId:id,profileStatus:'ACTIVE',saved:true,authoritative:true};
   return {abortSignal:async()=>({data,error:null})};
  }})},
  'src/data/aiNeedTurnStream.ts':{requestAiTurnStream:()=>{throw Error('NO_AI_IN_DIRECT_OFFER');}},
  'src/data/aiPreparedRecovery.ts':{checkAiPreparedRecovery:()=>{},resumeAiPreparedRecovery:()=>{}},
 });
 const service=h.load('src/data/applicationServiceClientService.ts').applicationServiceClientService;
 const prepared=await service.read(intent,true,['ON_SITE'],{capacity:'PRIVATE',previousRevision:1},{categoryId:id,service:'Krečenje'});
 assert.equal(prepared.ok,true);
 assert.equal(prepared.podatak.review.equipmentPolicy,'PRESERVE_LEGACY_NO_WRITE_V1');
 const saved=await service.save(intent,prepared.podatak);
 assert.equal(saved.ok,true);
 assert.deepEqual(calls.map(c=>c.name),['rpc_worker_service_from_application','rpc_save_worker_ai_review']);
 assert.equal(calls[1].args.p_review_id,review.reviewId);
 assert.equal(calls[1].args.p_client_request_id,id);
});
test('typed application origin remains outside raw proposals and binds direct receipt to exact signed review',()=>{
 const id='11111111-1111-4111-8111-111111111111',other='22222222-2222-4222-8222-222222222222';
 const intent={accountId:id,accountRevision:1,applicationId:id,applicationVersion:1,needId:id,profileId:id};
 const h=createHarness({
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw Error('NO_TRANSPORT_IN_DECODER_TEST');}},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id},accountRevision:1})},
  'src/data/aiNeedTurnStream.ts':{requestAiTurnStream:()=>{throw Error('NO_MODEL_IN_DECODER_TEST');}},
  'src/data/aiPreparedRecovery.ts':{checkAiPreparedRecovery:()=>{},resumeAiPreparedRecovery:()=>{}},
 }),worker=h.load('src/data/workerAiClientService.ts'),direct=h.load('src/data/applicationServiceClientService.ts');
 const review=typedApplicationReview(id),source=review.applicationServiceSource;
 const receipt={accountId:id,applicationId:id,applicationVersion:1,needId:id,profileId:id,state:'READY',service:'Krečenje',mode:'ON_SITE',categoryId:id,handoff:null,review,selectedModes:['ON_SITE']};
 assert.deepEqual(worker.decodeWorkerAiReview(review,id,id).applicationServiceSource,source);
 for(const retired of ['tools','vehicles','licenses','teamCapacity','availability'])
  assert.equal(worker.decodeWorkerAiReview({...review,profile:{...review.profile,[retired]:[]}},id,id),null,retired);
 assert.equal(worker.decodeWorkerAiReview(review,id,id).equipmentPolicy,'PRESERVE_LEGACY_NO_WRITE_V1','current SQL signed review retains the exact policy marker');
 assert.equal(worker.decodeWorkerAiReview({...review,equipmentPolicy:'ALLOW_EQUIPMENT_WRITE'},id,id),null);
 assert.equal(direct.decodeApplicationServiceResult(receipt,intent).declaration.capacity,'PRIVATE');
 for(const changed of [{applicationVersion:0},{needRevision:0},{categoryId:other},{capacity:'BUSINESS'},{previousRevision:2},{selectedModes:['REMOTE']},{selectedModes:['ON_SITE','ON_SITE']},{reason:'APPLICATION_SERVICE'}]){
  const bad={...review,applicationServiceSource:{...source,...changed}};
  assert.equal(worker.decodeWorkerAiReview(bad,id,id),null,JSON.stringify(changed));
 }
 for(const changed of [{applicationId:other},{applicationVersion:2},{needId:other}]){
  const bad={...review,applicationServiceSource:{...source,...changed}};
  assert.equal(direct.decodeApplicationServiceResult({...receipt,review:bad},intent),null);
 }
 const ordinary={...review};delete ordinary.applicationServiceSource;
 assert.ok(worker.decodeWorkerAiReview(ordinary,id,id),'normal JA MOGU remains valid');
 assert.equal(direct.decodeApplicationServiceResult({...receipt,review:ordinary},intent),null,'normal review cannot impersonate an application offer');
 const smuggled={...review,classificationCandidates:review.classificationCandidates.map(p=>({...p,reason:'APPLICATION_SERVICE:'+id+':1'}))};
 assert.equal(worker.decodeWorkerAiReview(smuggled,id,id),null,'raw typed proposal remains strict');
 assert.equal(worker.decodeWorkerAiReview({...review,activate:true},id,id),null);
 assert.equal(direct.decodeApplicationServiceResult({...receipt,selectedModes:['REMOTE']},intent),null);
 const extraMode={service:source.service,mode:'REMOTE'};
 const both={...review,classificationCandidates:[...review.classificationCandidates,{...review.classificationCandidates[0],...extraMode}],reviewedServiceModes:[...review.reviewedServiceModes,extraMode]};
 assert.equal(worker.decodeWorkerAiReview(both,id,id),null,'unselected REMOTE cannot be added');
 const bothChosen={...both,applicationServiceSource:{...source,selectedModes:['ON_SITE','REMOTE']}};
 assert.ok(worker.decodeWorkerAiReview(bothChosen,id,id),'explicitly choosing both is valid');
 const kept={service:'Časovi engleskog',mode:'REMOTE'};
 const withExisting={...review,profile:{...review.profile,skills:[...review.profile.skills,kept.service]},classificationCandidates:[...review.classificationCandidates,{...review.classificationCandidates[0],...kept,categoryId:other}],reviewedServiceModes:[...review.reviewedServiceModes,kept],reviewedProviderCapacities:[...review.reviewedProviderCapacities,{service:kept.service,categoryId:other,capacity:'BUSINESS',previousRevision:1}]};
 assert.ok(worker.decodeWorkerAiReview(withExisting,id,id),'unrelated confirmed service is not restricted by the new consent');
});


// Exercise the real transport boundary and decoder; do not mock the receipt policy.
test('direct readback accepts only the signed V2 source, refusing V1 outcomes and invalid new labels',async()=>{
 const id='11111111-1111-4111-8111-111111111111';
 const intent={accountId:id,accountRevision:1,applicationId:id,applicationVersion:1,needId:id,profileId:id};
 const typed=typedApplicationReview(id),legacy={...typed};
 delete legacy.classificationCatalogSchema;delete legacy.applicationServiceSource;
 legacy.classificationCatalogFingerprint='a'.repeat(32);
 legacy.classificationCandidates=[{action:'REUSE_EXISTING',service:'Krečenje',mode:'ON_SITE',categoryId:id,
  categoryLabel:'Krečenje',categoryParentId:null,catalogVersion:1,reason:'APPLICATION_SERVICE:'+id+':1'}];
 let payload={accountId:id,applicationId:id,applicationVersion:1,needId:id,profileId:id,state:'READY',service:'Krečenje',mode:'ON_SITE',categoryId:id,handoff:null,review:legacy,selectedModes:['ON_SITE']};
 const calls=[];
 const h=createHarness({
  'src/data/applicationServiceOfferGate.ts':{applicationServiceOfferV2Built:()=>true},
  'src/store/sesija.ts':{sesijaSada:()=>({user:{id},accountRevision:1})},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:(name,args)=>{calls.push({name,args});return {abortSignal:async()=>({data:payload,error:null})};}})},
  'src/data/aiNeedTurnStream.ts':{requestAiTurnStream:()=>{throw Error('NO_MODEL_IN_DECODER_TEST');}},
  'src/data/aiPreparedRecovery.ts':{checkAiPreparedRecovery:()=>{},resumeAiPreparedRecovery:()=>{}},
 });
 const direct=h.load('src/data/applicationServiceClientService.ts'),service=direct.applicationServiceClientService;
 assert.equal(direct.decodeApplicationServiceResult(payload,intent),null,'a V1 marker is not a V2 application source');
 for(const state of ['READY','EXPIRED','SAVED','CONFIRMED','CHANGED']){
  payload={...payload,state};const result=await service.read(intent);
  assert.equal(result.ok,false);assert.equal(result.kod,'APPLICATION_SERVICE_INVALID_RECEIPT');
 }
 assert.equal(calls.length,5);
 assert.ok(calls.every(c=>c.name==='rpc_worker_service_from_application'&&c.args.p_prepare===false&&c.args.p_execution_modes.length===0&&c.args.p_expected_service_label===null));
 for(const state of ['READY','EXPIRED','SAVED','CONFIRMED','CHANGED']){
  payload={...payload,state,review:typed};assert.equal((await service.read(intent)).podatak.state,state);
 }
 const declaration={capacity:'PRIVATE',previousRevision:1};
 for(const label of ['x'.repeat(121),'Krečenje\n','Krečenje\u007f',' ']){
  const result=await service.read(intent,true,['ON_SITE'],declaration,{categoryId:id,service:label});
  assert.equal(result.kod,'APPLICATION_SERVICE_TASK_CHANGED');
 }
 assert.equal(calls.length,10,'invalid labels do not dispatch Prepare');
 assert.equal((await service.read(intent,true,['ON_SITE'],declaration,{categoryId:id,service:'Krečenje'})).ok,true);
 assert.equal(calls.length,11);assert.equal(calls[10].args.p_prepare,true);
});
