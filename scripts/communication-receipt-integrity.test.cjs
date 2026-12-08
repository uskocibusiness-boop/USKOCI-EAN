'use strict';
const test=require('node:test'), assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
const ROOT=path.resolve(__dirname,'..');
const id=n=>`abcdefab-0000-4000-8000-${String(n).padStart(12,'0')}`;
const accountId=id(1),agreementId=id(2),groupId=id(3),other=id(4),assetId=id(5),requestId=id(6);
const stamp='2026-12-08T12:00:00Z';
function harness(){
 const session={user:{id:accountId},accountRevision:1},calls=[],cache=new Map();let result;
 const transport=async(name,args)=>{calls.push({name,args});return typeof result==='function'?result(name,args):result;};
 const stubs={'src/store/sesija.ts':{sesijaSada:()=>session},'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:transport,functions:{invoke:transport}})}};
 function load(rel){
  if(stubs[rel])return stubs[rel];if(cache.has(rel))return cache.get(rel).exports;
  const file=path.join(ROOT,rel),m={exports:{}};cache.set(rel,m);
  const out=ts.transpileModule(fs.readFileSync(file,'utf8'),{fileName:file,reportDiagnostics:true,compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}});
  assert.equal(out.diagnostics.filter(d=>d.category===1).length,0);
  new Function('require','module','exports',out.outputText)(spec=>{
   assert.ok(spec.startsWith('.'),spec);const base=path.resolve(path.dirname(file),spec);
   const resolved=['','.ts','.tsx'].map(ext=>base+ext).find(f=>fs.existsSync(f)&&fs.statSync(f).isFile());assert.ok(resolved,spec);
   return load(path.relative(ROOT,resolved));
  },m,m.exports);return m.exports;
 }
 return {load,session,calls,scope:{accountId,accountRevision:1},set:r=>{result=r;}};
}
const ref=()=>({agreementId,agreementVersion:1,clientRequestId:requestId});
const upload=(kind,patch={})=>({accountId,...ref(),assetId,state:'PROCESSING',attachedMessageId:null,[kind]:null,authoritative:true,...patch});
const response=data=>({data,error:null});
for(const kind of ['photo','voice']){
 const cap=kind[0].toUpperCase()+kind.slice(1),modulePath=`src/data/agreement${cap}ClientService.ts`,serviceName=`agreement${cap}ClientService`;
 test(`${kind}: reject coerced upload states and case-variant duplicate request/asset IDs`,async()=>{
  const h=harness(),svc=h.load(modulePath)[serviceName];
  for(const state of [['PROCESSING'],['READY'],['FAILED'],{state:'PROCESSING'},null]){
   h.set(response(upload(kind,{state})));assert.equal((await svc.read(ref(),h.scope)).ok,false);
  }
  h.set(response(upload(kind)));assert.equal((await svc.read(ref(),h.scope)).ok,true);
  for(const patch of [{clientRequestId:requestId.toUpperCase(),assetId:id(8)},{clientRequestId:id(8),assetId:assetId.toUpperCase()}]){
   h.set(response({accountId,agreementId,authoritative:true,uploads:[upload(kind),upload(kind,patch)]}));
   assert.equal((await svc.list(agreementId,h.scope)).ok,false);
  }
  h.set(response({accountId,agreementId,authoritative:true,uploads:[upload(kind),upload(kind,{clientRequestId:id(8),assetId:id(9)})]}));
  assert.equal((await svc.list(agreementId,h.scope)).podatak.length,2);
 });
 test(`${kind}: each pending media command is bound to the dispatched ref and account`,async()=>{
  for(const operation of ['read','cancel','upload']){
   const h=harness(),svc=h.load(modulePath)[serviceName],command=ref(),scope={...h.scope};let finish;
   h.set(()=>new Promise(resolve=>{finish=resolve;}));
   const pending=operation==='upload'?svc.upload(command,new ArrayBuffer(32),scope):svc[operation](command,scope);
   command.agreementId=id(9);command.clientRequestId=id(10);scope.accountId=other;scope.accountRevision=2;
   finish(response(upload(kind)));const result=await pending;
   assert.equal(result.ok,true,operation);assert.equal(result.podatak.agreementId,agreementId);assert.equal(h.calls.length,1);
   const second=harness(),client=second.load(modulePath)[serviceName];second.set(()=>{second.session.accountRevision++;return response(upload(kind));});
   const changed=operation==='upload'?await client.upload(ref(),new ArrayBuffer(32),second.scope):await client[operation](ref(),second.scope);
   assert.equal(changed.kod,'AUTH_ACCOUNT_CHANGED');assert.equal(second.calls.length,1);
  }
 });
}
test('group pages and read marks reject duplicate logical message identities',async()=>{
 const h=harness(),svc=h.load('src/data/groupConversationService.ts').groupConversationService;
 const row={messageId:id(12),sequence:'1',senderAccountId:other,body:'Poruka',createdAt:stamp,mine:false};
 const page=messages=>response({accountId,groupId,messages,nextBeforeSequence:null,nextAfterSequence:null,authoritative:true});
 h.set(page([row,{...row,messageId:row.messageId.toUpperCase(),sequence:'2'}]));assert.equal((await svc.messages(groupId,h.scope)).ok,false);
 h.set(page([row,{...row,messageId:id(13),sequence:'2'}]));assert.equal((await svc.messages(groupId,h.scope)).podatak.messages.length,2);
 const count=h.calls.length;assert.equal((await svc.markRead(groupId,[row.messageId,row.messageId.toUpperCase()],h.scope)).ok,false);assert.equal(h.calls.length,count);
 h.set(response({accountId,groupId,markedCount:2,authoritative:true}));assert.equal((await svc.markRead(groupId,[row.messageId,id(13)],h.scope)).ok,true);
});
test('requester group management cursor must match the last sorted row and advance without self-pairing',async()=>{
 const h=harness(),svc=h.load('src/data/groupConversationService.ts').groupConversationService;
 const rows=Array.from({length:50},(_,i)=>({agreementId:id(100+i),accountId:other,status:'CONFIRMED',executionState:'CONFIRMED',problemOpened:false}));
 const envelope=(management,managementNextId)=>response({accountId,agreementId,needId:id(7),available:true,authoritative:true,group:{groupId,title:'Zadatak',role:'REQUESTER',canSend:true,terminal:false,members:[],management,managementNextId,unreadCount:0}});
 h.set(envelope(rows,rows.at(-1).agreementId));assert.equal((await svc.context(agreementId,h.scope)).ok,true);
 for(const [items,next,after] of [[rows,rows[0].agreementId,null],[[...rows].reverse(),null,null],[rows,null,rows[0].agreementId],[[{...rows[0],accountId}],null,null],[[rows[0],{...rows[0],agreementId:rows[0].agreementId.toUpperCase()}],null,null]]){
  h.set(envelope(items,next));assert.equal((await svc.context(agreementId,h.scope,after)).ok,false);
 }
 h.set(envelope([{...rows[0],agreementId:id(151),status:'SUPERSEDED',executionState:null}],null));
 const history=await svc.context(agreementId,h.scope,rows.at(-1).agreementId);assert.equal(history.ok,true);assert.equal(history.podatak.group.management[0].status,'SUPERSEDED');
});
test('group send hashes and writes the exact same normalized Serbian text',async()=>{
 const h=harness(),{groupConversationService:svc,groupBodyHash}=h.load('src/data/groupConversationService.ts');
 const body='C\u030cuvamo tekst',normalized=body.normalize('NFC'),journal={version:1,groupId,clientRequestId:requestId,bodySha256:groupBodyHash(body)};
 h.set((name,args)=>{assert.equal(name,'rpc_send_group_message_v5');assert.equal(args.p_body,normalized);return response({accountId,groupId,clientRequestId:requestId,messageId:id(12),sequence:'1',bodySha256:groupBodyHash(args.p_body),createdAt:stamp,idempotentReplay:false,authoritative:true});});
 assert.equal((await svc.send(journal,body,h.scope)).ok,true);assert.equal(h.calls.length,1);
});
test('private send requires an explicit successful transport envelope for text, photos and voice',async()=>{
 const h=harness(),{createAgreementMessageService}=h.load('src/data/agreementMessageClientService.ts');
 for(const attachment of [{},{photos:{agreementVersion:1,assetIds:[assetId]}},{voice:{agreementVersion:1,assetId}}]){
  const command={accountId,agreementId,clientMessageId:'message-001',body:attachment.voice?'':'Poruka',...attachment};
  const receipt=attachment.voice?{messageId:id(12),agreementId,agreementVersion:1,clientMessageId:command.clientMessageId,voiceAssetId:assetId}:attachment.photos?{messageId:id(12),agreementId,agreementVersion:1,clientMessageId:command.clientMessageId,body:command.body,assetIds:[assetId]}:id(12);
  const good=createAgreementMessageService(async()=>response(receipt));assert.equal((await good.send(command)).messageId,id(12));
  for(const malformed of [{data:receipt},{data:receipt,error:undefined},{data:receipt,error:false}]){
   const bad=createAgreementMessageService(async()=>malformed);await assert.rejects(bad.send(command));
  }
 }
});

const digest='a'.repeat(64),conversationId=id(20),profileId=id(21);
const readyPath=(asset=assetId)=>`${accountId}/v5/${asset}/${digest}.jpg`;
const taskAsset=(patch={})=>({assetId,accountId,scope:'TASK',conversationId,profileId:null,clientRequestId:requestId,
 state:'PROCESSING',selected:true,ref:null,sha256:null,width:null,height:null,byteSize:null,contentType:'image/jpeg',authoritative:true,...patch});
const readyAsset=(patch={})=>taskAsset({state:'READY',ref:readyPath(),sha256:digest,width:100,height:100,byteSize:32,...patch});
const taskPhotos=(photos,ready=false)=>({accountId,conversationId,photos,ready,authoritative:true});
test('task media preserves authoritative READY reuse but refuses foreign unfinished uploads and duplicate identities',async()=>{
 const h=harness(),{mediaClientService:svc,decodeMediaAsset}=h.load('src/data/mediaClientService.ts');
 assert.equal(decodeMediaAsset(taskAsset({state:['PROCESSING']}),accountId),null);
 for(const photos of [[taskAsset({conversationId:other})],[taskAsset({state:'FAILED'})],
  [taskAsset(),taskAsset({assetId:assetId.toUpperCase(),clientRequestId:id(8)})],
  [taskAsset(),taskAsset({assetId:id(8),clientRequestId:requestId.toUpperCase()})]]){
  h.set(response(taskPhotos(photos)));assert.equal((await svc.readTaskPhotos(conversationId)).ok,false);
 }
 h.set(response(taskPhotos([taskAsset()])));assert.equal((await svc.readTaskPhotos(conversationId)).ok,true);
 h.set(response(taskPhotos([readyAsset({conversationId:other})],true)));assert.equal((await svc.readTaskPhotos(conversationId)).ok,true);
});
test('task remove and avatar clear require the actual removed state, not a superficially successful ACK',async()=>{
 const h=harness(),svc=h.load('src/data/mediaClientService.ts').mediaClientService;
 h.set(response(taskPhotos([readyAsset()],true)));assert.equal((await svc.removeTaskPhoto({conversationId,assetId})).ok,false);
 h.set(response(taskPhotos([],true)));assert.equal((await svc.removeTaskPhoto({conversationId,assetId})).ok,true);
 const clear={profileId,expectedAvatarPath:readyPath()};
 h.set(response({profileId,accountId,avatarPath:readyPath(),authoritative:true}));assert.equal((await svc.clearAvatar(clear)).ok,false);
 h.set(response({profileId,accountId,avatarPath:null,authoritative:true}));assert.equal((await svc.clearAvatar(clear)).ok,true);
});
test('avatar apply validates the complete stored asset path and captures the original reviewed profile',async()=>{
 const h=harness(),svc=h.load('src/data/mediaClientService.ts').mediaClientService;
 const input={assetId,profileId,expectedAvatarPath:null};const ack={profileId,accountId,assetId,avatarPath:readyPath(),saved:true,authoritative:true};
 for(const avatarPath of [`${accountId}/v5/${assetId}/wrong.jpg`,`${accountId}/v5/${assetId}/../${digest}.jpg`,readyPath(other)]){
  h.set(response({...ack,avatarPath}));assert.equal((await svc.applyAvatar(input)).ok,false);
 }
 let finish;h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=svc.applyAvatar(input);input.profileId=other;input.assetId=other;
 finish(response(ack));assert.equal((await pending).podatak.avatarPath,readyPath());
});
test('task/avatar upload and task cancel retain immutable command identity through uncertain transport',async()=>{
 const h=harness(),svc=h.load('src/data/mediaClientService.ts').mediaClientService;
 let finish;h.set(()=>new Promise(resolve=>{finish=resolve;}));
 const cmd={conversationId,clientRequestId:requestId,bytes:new ArrayBuffer(32),contentType:'image/jpeg'};
 const sending=svc.uploadTaskPhoto(cmd);cmd.clientRequestId=other;cmd.conversationId=other;finish(response(taskAsset()));
 assert.equal((await sending).podatak.clientRequestId,requestId);
 const cancel={conversationId,clientRequestId:requestId};const ack={accountId,conversationId,clientRequestId:requestId,previousState:null,assetId:null,selected:false,cancelled:true,authoritative:true};
 h.set(response({...ack,previousState:['READY'],assetId}));assert.equal((await svc.cancelUploadCommand(cancel)).ok,false);
 h.set(()=>new Promise(resolve=>{finish=resolve;}));const cancelling=svc.cancelUploadCommand(cancel);cancel.clientRequestId=other;cancel.conversationId=other;
 finish(response(ack));assert.equal((await cancelling).podatak.clientRequestId,requestId);assert.equal(h.calls.length,3);
});
test('public task gallery rejects duplicate logical asset IDs and forwards the existing bounded signal',async()=>{
 const h=harness(),svc=h.load('src/data/mediaClientService.ts').mediaClientService,needId=id(22);
 const photo={assetId,width:100,height:100,contentType:'image/jpeg'};
 h.set(response({needId,photos:[photo,{...photo,assetId:assetId.toUpperCase()}],authoritative:true}));assert.equal((await svc.readNeedPhotos(needId)).ok,false);
 assert.ok(h.calls[0].args.signal instanceof AbortSignal);
 h.set(response({needId,photos:[photo],authoritative:true}));assert.equal((await svc.readNeedPhotos(needId)).podatak.photos.length,1);
});

// The same receipt invariants extend to task discovery and notification links.
const precise='2026-12-08T12:00:00.123456Z', nextMicro='2026-12-08T12:00:00.123457Z';
const key='a'.repeat(32), anchor={version:'DISCOVERY_V1',filterKey:key,timeAt:precise,publishedThrough:precise,expiresAt:'2026-12-08T12:30:00.123456Z'};
const discoveryItem=(patch={})=>({id:id(30),revision:1,sortAt:precise,publishedAt:precise,title:'Zadatak',category:'Prevod',status:'PUBLISHED',scheduleKind:'FLEXIBLE',startsAt:null,endsAt:null,
 executionLocationMode:'STATIONARY',executionScopes:['ON_SITE','REMOTE'],taskCountryCode:'RS',taskTimezone:'Europe/Belgrade',verifiedIdentityRequired:false,approximateCity:'Novi Sad',approximateArea:'Liman',pin:{lat:45.25,lng:19.84,precision:'COARSE_1KM'},requiredSlots:2,coveredSlots:0,
 requiredSkills:[],requiredTools:[],requiredVehicles:[],requiredLicenses:[],minimumExperienceYears:null,priceMode:'MY_PRICE',requesterPriceRsd:1200,priceBasis:'HOURLY',requesterProfileId:id(31),responseDeadline:nextMicro,acceptsApplications:true,publicTopology:null,criticalConditions:[],...patch});
const pageResult=(items,patch={})=>({version:'DISCOVERY_V1',mode:'PAGE',asOf:precise,filterKey:key,anchor,items,hasMore:false,nextCursor:null,counts:{kind:'exact_live',observedAt:precise,mapped:1,listed:1,inArea:1,withoutPoint:0,undated:1},availability:{hasKnownWorkMode:true,hasKnownSchedule:false,priceModes:['MY_PRICE']},...patch});
test('task discovery compares actual PostgreSQL microseconds for deadline, interval, sort and anchor',()=>{
 const h=harness(),{decodeDiscoveryV1Page:decode}=h.load('src/data/discoveryV1Contract.ts');
 assert.equal(decode(pageResult([discoveryItem()])).items[0].acceptsApplications,true);
 assert.equal(decode(pageResult([discoveryItem({startsAt:precise,endsAt:nextMicro})])).items.length,1);
 for(const [patch,code] of [[{publishedAt:nextMicro},'SORT_MISMATCH'],[{responseDeadline:precise},'ACCEPTS_MISMATCH'],[{startsAt:nextMicro,endsAt:precise},'INTERVAL'],[{responseDeadline:'2026-02-30T12:00:00Z'},'DEADLINE']])
  assert.throws(()=>decode(pageResult([discoveryItem(patch)])),new RegExp(code));
 assert.throws(()=>decode(pageResult([discoveryItem()],{anchor:{...anchor,publishedThrough:nextMicro}})),/ANCHOR_WINDOW/);
 const original=discoveryItem(), decoded=decode(pageResult([original]));original.executionScopes.pop();assert.deepEqual(decoded.items[0].executionScopes,['ON_SITE','REMOTE']);
});
test('map and place list share exact anchor expiry and civil time with task list',()=>{
 const h=harness(),{decodeDiscoveryV1Map:map,decodeDiscoveryV1Places:places}=h.load('src/data/discoveryV1SpatialContract.ts');
 const common={version:'DISCOVERY_V1',asOf:precise,filterKey:key,anchor};
 const mapRow={...common,mode:'MAP',coverageBounds:[19,45,20,46],effectiveGrid:8,wholeBounds:null,buckets:[],counts:{kind:'exact_live',observedAt:precise,mapped:0,withoutPoint:0}};
 const placesRow={...common,mode:'PLACES',items:[],hasMore:false,nextCursor:null,counts:{kind:'exact_live',observedAt:precise,everywhere:0,inArea:null}};
 for(const [decoder,row] of [[map,mapRow],[places,placesRow]]){
  assert.equal(decoder(row).anchor.timeAt,precise);
  assert.throws(()=>decoder({...row,anchor:{...anchor,expiresAt:'2026-12-08T12:30:00.123457Z'}}),/ANCHOR_WINDOW/);
  assert.throws(()=>decoder({...row,asOf:'2026-02-30T12:00:00Z'}),/ASOF/);
 }
});
test('discovery transport refuses malformed successful envelopes but retains named profile refusal',async()=>{
 const h=harness(),{createDiscoveryV1SupabaseTransport:make}=h.load('src/data/discoveryV1ClientTransport.ts');
 const signal=new AbortController().signal,request={mode:'EXACT_PUBLIC',needId:id(30)};
 for(const bad of [null,{data:1},{data:1,error:undefined},{data:1,error:false}])
  await assert.rejects(make({rpc:async()=>bad})(request,signal),/DISCOVERY_V1_READ_FAILED/);
 assert.equal(await make({rpc:async()=>response(1)})(request,signal),1);
 await assert.rejects(make({rpc:async()=>({data:null,error:{message:'P6_FOR_ME_PROFILE_REQUIRED'}})})(request,signal),/DISCOVERY_V1_FOR_ME_PROFILE_REQUIRED/);
});
test('notification application target captures scope, cancels the actual request, and rejects late account changes',async()=>{
 const h=harness(),{createActivityApplicationPushTargetService:make}=h.load('src/data/activityApplicationPushTargetService.ts');
 const value={schema:'ACTIVITY_APPLICATION_TARGET_V1',accountId,authoritative:true,kind:'APPLICATION',eventId:requestId,eventType:'RESPONSE_RECEIVED',needId:id(30),responseId:id(31),role:'REQUESTER'};
 let finish,sentSignal;const svc=make((_name,_args,signal)=>{sentSignal=signal;return new Promise(resolve=>{finish=resolve;});});
 const scope={...h.scope},options={signal:new AbortController().signal};const pending=svc.resolve(requestId,'RESPONSE_RECEIVED',options,scope);scope.accountId=other;options.signal=new AbortController().signal;finish(response(value));assert.equal((await pending).ok,true);
 const cancel=new AbortController();const cancelled=svc.resolve(requestId,'RESPONSE_RECEIVED',{signal:cancel.signal},h.scope);cancel.abort();assert.equal((await cancelled).kod,'ACTIVITY_APPLICATION_CANCELLED');assert.equal(sentSignal.aborted,true);finish(response(value));
 const late=svc.resolve(requestId,'RESPONSE_RECEIVED',{},h.scope);h.session.accountRevision++;finish(response(value));assert.equal((await late).kod,'AUTH_ACCOUNT_CHANGED');
});
test('notification preference receipt requires explicit success and a real timestamp',async()=>{
 const h=harness(),{createNotificationPreferencesService:make}=h.load('src/data/notificationPreferencesClientService.ts');
 const settings={in_app_enabled:true,push_enabled:false,opportunities_enabled:true,responses_enabled:true,dogovor_enabled:true,execution_enabled:true,recovery_enabled:true,account_enabled:true,quiet_hours_enabled:false,quiet_start:null,quiet_end:null,quiet_timezone:'Europe/Belgrade',urgent_overrides_quiet_hours:false};
 const row={userId:accountId,roleContext:'WORKER',exists:true,revision:2,updatedAt:precise,settings};
 assert.equal((await make(async()=>response(row)).save(accountId,'WORKER',settings,1)).revision,2);
 for(const result of [{data:row},{data:row,error:undefined},{data:row,error:false},response({...row,updatedAt:'2026-02-30T12:00:00Z'})])
  await assert.rejects(make(async()=>result).save(accountId,'WORKER',settings,1));
});
