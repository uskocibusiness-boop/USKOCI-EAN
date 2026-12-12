'use strict';
const test=require('node:test'), assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
const ROOT=path.resolve(__dirname,'..');
const id=n=>`abcdefab-0000-4000-8000-${String(n).padStart(12,'0')}`;
const accountId=id(1),agreementId=id(2),groupId=id(3),other=id(4),assetId=id(5),requestId=id(6);
const stamp='2026-12-08T12:00:00Z';
function harness(reviewComments=false){
 const session={user:{id:accountId},accountRevision:1},calls=[],cache=new Map();let result;
 const transport=async(name,args)=>{calls.push({name,args});return typeof result==='function'?result(name,args):result;};
 const stubs={'src/data/reviewCommentGate.ts':{reviewCommentBuilt:()=>reviewComments},'src/store/sesija.ts':{sesijaSada:()=>session},'src/data/supabaseClient.ts':{supabaseKlijent:()=>({rpc:transport,functions:{invoke:transport}})},
  'src/data/aiNeedTurnStream.ts':{requestAiTurnStream:()=>{throw Error('NO_PROVIDER_CALL');}},
  'src/data/aiPreparedRecovery.ts':{checkAiPreparedRecovery:()=>{throw Error('NO_PROVIDER_CALL');},resumeAiPreparedRecovery:()=>{throw Error('NO_PROVIDER_CALL');}}};
 function load(input){
  const rel=input.replaceAll('\\','/');
  if(stubs[rel])return stubs[rel];if(cache.has(rel))return cache.get(rel).exports;
  const file=path.join(ROOT,rel),m={exports:{}};cache.set(rel,m);
  const out=ts.transpileModule(fs.readFileSync(file,'utf8'),{fileName:file.endsWith('.mjs')?file+'.ts':file,reportDiagnostics:true,compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}});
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
 requiredSkills:[],requiredTools:[],requiredVehicles:[],requiredLicenses:[],minimumExperienceYears:null,priceMode:'MY_PRICE',requesterPriceRsd:1200,priceBasis:'HOURLY',requesterProfileId:id(31),responseDeadline:null,acceptsApplications:true,publicTopology:null,criticalConditions:[],...patch});
const pageResult=(items,patch={})=>({version:'DISCOVERY_V1',mode:'PAGE',asOf:precise,filterKey:key,anchor,items,hasMore:false,nextCursor:null,counts:{kind:'exact_live',observedAt:precise,mapped:1,listed:1,inArea:1,withoutPoint:0,undated:1},availability:{hasKnownWorkMode:true,hasKnownSchedule:false,priceModes:['MY_PRICE']},...patch});
test('task discovery compares actual PostgreSQL microseconds for interval, sort and anchor; the retired deadline key is only a transition null',()=>{
 const h=harness(),{decodeDiscoveryV1Page:decode}=h.load('src/data/discoveryV1Contract.ts');
 assert.equal(decode(pageResult([discoveryItem()])).items[0].acceptsApplications,true);
 assert.equal(decode(pageResult([discoveryItem({startsAt:precise,endsAt:nextMicro})])).items.length,1);
 const {responseDeadline:_retired,...withoutDeadline}=discoveryItem();
 assert.equal(decode(pageResult([withoutDeadline])).items.length,1);
 assert.equal(Object.hasOwn(decode(pageResult([discoveryItem()])).items[0],'responseDeadline'),false);
 for(const [patch,code] of [[{publishedAt:nextMicro},'SORT_MISMATCH'],[{acceptsApplications:false},'ACCEPTS_MISMATCH'],[{coveredSlots:2},'ACCEPTS_MISMATCH'],[{startsAt:nextMicro,endsAt:precise},'INTERVAL'],[{responseDeadline:precise},'DEADLINE']])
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
 const settings={in_app_enabled:true,push_enabled:false,opportunities_enabled:true,responses_enabled:true,dogovor_enabled:true,execution_enabled:true,recovery_enabled:true,account_enabled:true,quiet_hours_enabled:false,quiet_start:null,quiet_end:null,quiet_timezone:'Europe/Belgrade'};
 const row={userId:accountId,roleContext:'WORKER',exists:true,revision:2,updatedAt:precise,settings};
 assert.equal((await make(async()=>response(row)).save(accountId,'WORKER',settings,1)).revision,2);
 for(const result of [{data:row},{data:row,error:undefined},{data:row,error:false},response({...row,updatedAt:'2026-02-30T12:00:00Z'})])
  await assert.rejects(make(async()=>result).save(accountId,'WORKER',settings,1));
});

const taskReview=(patch={})=>({reviewId:id(40),accountId,conversationId,draftId:id(41),draftRevision:5,schemaVersion:'NEED_FACT_V2',
 displayedContentDigest:'a'.repeat(64),factsRevision:'b'.repeat(64),sourceTurnRevision:8,geographyRevision:'c'.repeat(64),expiresAt:'2026-12-08T12:30:00Z',
 responseDeadline:null,publicProjection:[],ownerPrivateProjection:[],location:{taskCountryCode:'RS',geography:{mode:'REMOTE'},exactAddress:null,accessNotes:null,resolvedLocation:null},missingRequired:[],canAccept:true,safety:'ALLOW',...patch});
const reviewFact=(key,value,patch={})=>({id:null,key,value,displayValue:'Potvrđeno',privacyClass:'PUBLIC',source:'EXPLICIT_USER_ANSWER',status:'CONFIRMED',...patch});
test('task review carries no application deadline and rejects non-string structured enums',()=>{
 const h=harness(),{decodeAiTaskReview:decode}=h.load('src/data/aiTaskReviewClientService.ts');
 // WI-62: the retired key is read for shape only (null now, an instant in stored history) and never carried.
 const {responseDeadline:_retired,...withoutDeadline}=taskReview();
 assert.ok(decode(withoutDeadline,accountId));
 assert.equal(Object.hasOwn(decode(taskReview({responseDeadline:precise}),accountId),'responseDeadline'),false);
 assert.equal(decode(taskReview({responseDeadline:'2026-02-30T12:00:00Z'}),accountId),null);
 assert.equal(decode(taskReview({publicProjection:[reviewFact('need.response_deadline',{kind:'AT',at:precise})]}),accountId),null);
 for(const [key,value] of [['need.price_mode','MY_PRICE'],['need.price_basis','HOURLY'],['need.schedule_kind','FLEXIBLE']]){
  const normal=reviewFact(key,value);assert.ok(decode(taskReview({publicProjection:[normal]}),accountId));
  for(const patch of [{value:[value]},{source:['EXPLICIT_USER_ANSWER']},{status:['CONFIRMED']}])
   assert.equal(decode(taskReview({publicProjection:[{...normal,...patch}]}),accountId),null);
 }
 assert.equal(decode(taskReview({safety:['ALLOW']}),accountId),null);
});
test('task prepare and replacement acceptance cannot be retargeted by changing reviewed metadata during the RPC',async()=>{
 const h=harness(),svc=h.load('src/data/aiTaskReviewClientService.ts').aiTaskReviewClientService;let finish;
 const review=taskReview(),req={conversationId};h.set(()=>new Promise(resolve=>{finish=resolve;}));
 const pending=svc.prepare(req);req.conversationId=other;finish(response(review));assert.equal((await pending).ok,true);
 const replace=taskReview({replacement:{version:'TASK_REPLACEMENT_V1',sourceNeedId:review.draftId,sourceRevision:5,sourceFingerprint:'d'.repeat(64),targetNeedId:id(42),targetBaseRevision:0}});
 const command={reviewId:replace.reviewId,clientRequestId:requestId,needId:id(42),needRevision:1,state:'ACCEPTED',evaluation:null,published:null,authoritative:true};
 h.set(()=>new Promise(resolve=>{finish=resolve;}));const acceptance=svc.acceptAsDraft({review:replace,clientRequestId:requestId});replace.replacement.targetNeedId=other;
 finish(response(command));assert.equal((await acceptance).podatak.needId,id(42));assert.equal(h.calls.length,2);
 h.set(response({...command,state:['ACCEPTED']}));assert.equal((await svc.acceptAsDraft({review:taskReview({replacement:{...replace.replacement,targetNeedId:id(42)}}),clientRequestId:requestId})).ok,false);
});
const workerReview=(patch={})=>({schemaVersion:'WORKER_PROFILE_V1',reviewId:id(50),conversationId,accountId,profileId,revision:1,
 profile:{displayName:'Test',bio:'',skills:['Krečenje'],workAreas:[],location:{operatingCountryCode:'RS',city:'Novi Sad',radiusKm:15,approximatePosition:null}},
 classificationCatalogSchema:'CATALOG_TREE_V2',classificationState:'READY',classificationCatalogVersion:1,classificationCatalogFingerprint:'a'.repeat(64),
 reviewedServiceModes:[{service:'Krečenje',mode:'ON_SITE'}],classificationCandidates:[{schema:'CATALOG_PROPOSAL_V2',version:1,catalogFingerprint:'a'.repeat(64),action:'REUSE_EXISTING',service:'Krečenje',mode:'ON_SITE',categoryId:id(51)}],
 activate:false,missingRequired:[],canAccept:true,expiresAt:'2026-12-08T12:30:00Z',displayedContentDigest:'b'.repeat(64),...patch});
test('worker prepare returns only the exact revision and activation intent',async()=>{
 const h=harness(),svc=h.load('src/data/workerAiClientService.ts').workerAiClientService;
 h.set(response(workerReview()));assert.equal((await svc.prepare(conversationId,1,false)).ok,true);
 const current=workerReview();
 h.set(response({...current,profile:{...current.profile,tools:[]}}));
 assert.equal((await svc.prepare(conversationId,1,false)).ok,false,'retired Worker facts cannot re-enter a signed V2 review');
 for(const patch of [{activate:true},{revision:2},{conversationId:other}]){
  h.set(response(workerReview(patch)));assert.equal((await svc.prepare(conversationId,1,false)).ok,false);
 }
});
test('V2 worker review decodes a typed classification and keeps an honest incomplete one (only signed path)',async()=>{
 const h=harness(),svc=h.load('src/data/workerAiClientService.ts').workerAiClientService;
 const slot={service:'Krečenje',mode:'ON_SITE'},fp='a'.repeat(64);
 const review=workerReview({classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCatalogVersion:1,classificationCatalogFingerprint:fp,
  classificationCandidates:[{...slot,schema:'CATALOG_PROPOSAL_V2',version:1,catalogFingerprint:fp,action:'REUSE_EXISTING',categoryId:id(51)}],reviewedServiceModes:[slot]});
 h.set(response(review));const ready=await svc.prepare(conversationId,1,false);assert.equal(ready.ok,true);assert.equal(ready.podatak.classificationState,'READY');
 assert.equal(h.calls.at(-1).name,'rpc_prepare_worker_ai_review_taxonomy');
 assert.equal(Object.hasOwn(svc,'prepareConfirmed'),false,'the retired explicit-modes prepare is gone');
 h.set(response({...review,classificationState:'PENDING_CLASSIFICATION',classificationCatalogVersion:null,classificationCatalogFingerprint:null,classificationCandidates:[],reviewedServiceModes:[],canAccept:false,missingRequired:['Veštine']}));
 assert.equal((await svc.prepare(conversationId,1,false)).podatak.classificationState,'PENDING_CLASSIFICATION');
});

test('push readiness preserves exact five-minute freshness and rejects a future tick',async()=>{
 const h=harness(),svc=h.load('src/data/pushReadinessClientService.ts').pushReadinessClientService;
 const observedAt='2026-12-08T12:00:00.123456Z';
 const row={state:'OPERATIONAL',reason:'HEALTHY_TRANSPORT_TICK',checkedAt:'2026-12-08T12:05:00.123455Z',observedAt,lastSuccessAt:observedAt,
 freshnessSeconds:300,overdueWindowSeconds:900,fresh:true,senderVersion:'PRE_V3_PUSH_READINESS_V1',senderDeployment:'RUNTIME_OBSERVED',senderConfiguration:'ENABLED',expiredLease:false,overdueBacklog:false,evidenceScope:'TRANSPORT_ONLY',authoritative:true};
 h.set(response(row));assert.equal((await svc.read()).podatak.state,'OPERATIONAL');
 h.set(response({...row,checkedAt:'2026-12-08T13:05:00.123455+01:00',lastSuccessAt:'2026-12-08T13:00:00.123456+01:00'}));assert.equal((await svc.read()).ok,true);
 for(const patch of [{checkedAt:'2026-12-08T12:05:00.123456Z'},{checkedAt:'2026-12-08T12:00:00.123455Z'},{lastSuccessAt:'2026-12-08T12:00:00.123457Z'}]){
  h.set(response({...row,...patch}));assert.equal((await svc.read()).ok,false);
 }
 const stale={...row,checkedAt:'2026-12-08T12:05:00.123456Z',fresh:false,senderDeployment:'UNKNOWN',senderConfiguration:'UNKNOWN',state:'UNKNOWN',reason:'STALE_RUNTIME_OBSERVATION'};
 h.set(response(stale));assert.equal((await svc.read()).podatak.state,'UNKNOWN');
});
test('push registration and rotation preserve original identity and reject non-string platform and same logical device',async()=>{
 const h=harness(),svc=h.load('src/data/pushDeviceClientService.ts').pushDeviceClientService;
 const previous={kind:'DEVICE',id:assetId,revision:2,token:'ExpoPushToken[old]',platform:'ANDROID'};
 const row={id:other,revision:1,active:true,platform:'ANDROID',lastSeenAt:stamp,sessionBound:true};
 h.set(response({...row,exists:true,platform:['ANDROID']}));assert.equal((await svc.read(h.scope,'ExpoPushToken[new]')).ok,false);
 h.set(response({kind:'DEVICE',id:assetId,revision:2,expoPushToken:previous.token,platform:['ANDROID']}));assert.equal((await svc.sessionDevice(h.scope)).ok,false);
 h.set(response({...row,id:assetId.toUpperCase(),previousDeviceId:assetId,previousRevision:3}));assert.equal((await svc.rotate(h.scope,previous,'ExpoPushToken[new]','ANDROID')).ok,false);
 let finish;h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=svc.rotate(h.scope,previous,'ExpoPushToken[new]','ANDROID');previous.id=other;previous.revision=5;
 finish(response({...row,previousDeviceId:assetId,previousRevision:3}));assert.equal((await pending).podatak.id,other);
});
test('logout push revocation accepts only explicit transport success and the original account',async()=>{
 const h=harness(),{revokePushBeforeLogout:revoke}=h.load('src/data/pushDeviceClientService.ts');
 h.set({data:{userId:accountId,revoked:true}});assert.equal(await revoke(h.scope),false);
 let finish;const scope={...h.scope};h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=revoke(scope);scope.accountId=other;scope.accountRevision=2;
 finish(response({userId:accountId,revoked:true}));assert.equal(await pending,true);
 h.set(()=>{h.session.accountRevision++;return response({userId:accountId,revoked:true});});assert.equal(await revoke(h.scope),false);
});

const pagingFilter={text:'',price:'all',where:'onsite',places:1,when:'any',dates:null,place:null};
function pagingAnswer(request){
 const continuation=!!request.after,common={version:'DISCOVERY_V1',asOf:precise,filterKey:key,anchor};
 if(request.mode==='PLACES'){
  const row={key:continuation?'novi sad':'beograd',text:continuation?'Novi Sad':'Beograd',count:1};
  return {...common,mode:'PLACES',items:[row],hasMore:!continuation,nextCursor:continuation?null:row,counts:{kind:'exact_live',observedAt:precise,everywhere:2,inArea:null}};
 }
 const row=discoveryItem({id:id(continuation?60:61)});
 return pageResult([row],{hasMore:!continuation,nextCursor:continuation?null:{scopeKey:key,section:0,sortAt:precise,id:row.id},counts:{kind:'exact_live',observedAt:precise,mapped:2,listed:2,inArea:2,withoutPoint:0,undated:2}});
}
for(const domain of ['PAGE','MEMBERS','PLACES'])test(`discovery ${domain} continuation cannot cancel pending first read`,async()=>{
 const h=harness(),make=h.load('src/data/discoveryV1Owner.ts').createDiscoveryV1Owner,calls=[];let pause=false,finish;
 const owner=make((request,signal)=>{calls.push({request,signal});return pause?new Promise(resolve=>{finish=resolve;}):Promise.resolve(pagingAnswer(request));});
 owner.begin(pagingFilter,{kind:'ALL'},1);await owner.firstPage();
 const first=domain==='PAGE'?()=>owner.firstPage():domain==='MEMBERS'?()=>owner.firstMembers({lat:45.25,lng:19.84},1):()=>owner.firstPlaces('Novi',null,1);
 const next=domain==='PAGE'?()=>owner.nextPage():domain==='MEMBERS'?()=>owner.nextMembers():()=>owner.nextPlaces();
 if(domain!=='PAGE')await first();
 pause=true;const refreshing=first(),call=calls.at(-1),count=calls.length;
 assert.deepEqual(await next(),{kind:'noop',reason:'FIRST_PAGE_PENDING'});assert.equal(calls.length,count);assert.equal(call.signal.aborted,false);
 pause=false;finish(pagingAnswer(call.request));assert.equal((await refreshing).kind,'applied');
 assert.equal((await next()).kind,'applied');assert.equal(calls.length,count+1);owner.retire();
});
test('discovery search repeated load-more does not restart a pending request',async()=>{
 const h=harness(),make=h.load('src/data/discoveryV1SearchOwner.ts').createDiscoveryV1SearchOwner,calls=[];let finish;
 const search=make((request,signal)=>{calls.push({request,signal});return request.after?new Promise(resolve=>{finish=resolve;}):Promise.resolve(pagingAnswer(request));});
 const view=h.load('src/data/marketplaceView.ts').initialMarketplaceView();await search.preview({...view,where:'onsite'},null,1);
 const pending=search.nextPlaces(),call=calls.at(-1),count=calls.length;
 assert.equal((await search.nextPlaces()).kind,'noop');assert.equal(calls.length,count);assert.equal(call.signal.aborted,false);
 finish(pagingAnswer(call.request));assert.equal((await pending).kind,'applied');assert.equal(search.snapshot().places.length,2);search.retire();
});


test('worker saved modes read uses one owned RPC, exact V2 facts and the shared cancellation/account fence',async()=>{
 const h=harness(),svc=h.load('src/data/workerExecutionModeClientService.ts').workerExecutionModeClientService;
 const saved={workerProfileId:profileId,confirmed:true,modes:['ON_SITE'],confirmedAt:'2026-12-08T12:00:00.000001Z',
  matchingAuthority:'NONE',notificationAuthority:'NONE',servicesVersion:'WORKER_SAVED_SERVICES_V2',services:[{
   service:'Krečenje',status:'CONFIRMED',modes:[{mode:'ON_SITE',status:'CONFIRMED',handoff:null}],providerCapacity:{capacity:'PRIVATE',revision:1}}]};
 const read=(signal)=>svc.read(accountId,1,profileId,signal);
 h.set(response(saved));const receipt=await read();assert.equal(receipt.confirmedAt,saved.confirmedAt);assert.deepEqual(receipt.services,saved.services);
 assert.deepEqual(h.calls,[{name:'rpc_get_worker_execution_modes',args:{p_worker_profile_id:profileId,p_include_provider_capacity:true}}]);
 for(const bad of [{data:saved},{data:saved,error:false},response({...saved,workerProfileId:other}),response({...saved,confirmedAt:'2026-02-30T12:00:00Z'}),response({...saved,servicesVersion:'WORKER_SAVED_SERVICES_V1',services:[]})]){
  h.set(bad);await assert.rejects(read());
 }
 const before=h.calls.length;const already=new AbortController();already.abort();await assert.rejects(read(already.signal));assert.equal(h.calls.length,before);
 let finish;const controller=new AbortController();h.set(()=>new Promise(resolve=>{finish=resolve;}));
 const pending=read(controller.signal);controller.abort();await assert.rejects(pending);finish(response(saved));
 h.set(()=>{h.session.accountRevision++;return response(saved);});await assert.rejects(read(),/AUTH_ACCOUNT_CHANGED/);
 const after=h.calls.length;await assert.rejects(read(),/AUTH_ACCOUNT_CHANGED/);assert.equal(h.calls.length,after);
});

test('mutual cancellation binds each terminal receipt to the dispatched proposal, agreement and original terms',async()=>{
 const h=harness(),svc=h.load('src/data/mutualCancelClientService.ts').mutualCancelService;
 const identity={proposalId:requestId,agreementId,agreementVersion:3};
 const receipt={schema:'MUTUAL_CANCEL_V1',...identity,status:'DECLINED',proposedByMe:false,createdAt:stamp,expiresAt:'2026-12-10T12:00:00Z',respondedAt:stamp,note:null};
 for(const withdraw of [false,true]){
  const command={...identity}, run=()=>withdraw?svc.withdraw(command,h.scope):svc.respond(command,true,h.scope);
  const base={...receipt,proposedByMe:withdraw,status:withdraw?'WITHDRAWN':'ACCEPTED'};
  h.set(response(base));assert.equal((await run()).podatak.status,base.status);
  assert.deepEqual(h.calls.at(-1),{name:withdraw?'rpc_withdraw_mutual_cancel_v1':'rpc_respond_mutual_cancel_v1',args:{p_proposal_id:requestId,...(withdraw?{}:{p_accept:true})}});
  // The historical receipt remains readable, but a different terminal outcome
  // cannot be reported as success for this attempted action.
  h.set(response({...base,status:'DECLINED'}));assert.equal((await run()).kod,'MUTUAL_CANCEL_OUTCOME_CHANGED');
  for(const patch of [{agreementId:other},{agreementVersion:4},{proposalId:other},{proposedByMe:!withdraw},{status:'PENDING',respondedAt:null}]){
   h.set(response({...base,...patch}));assert.equal((await run()).ok,false);
  }
  let finish;h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=run();command.agreementId=other;command.agreementVersion=9;command.proposalId=other;
  finish(response(base));assert.equal((await pending).podatak.agreementVersion,3);
 }
 const input={agreementId,termsVersion:3,note:'',clientRequestId:requestId};let finish;
 h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=svc.propose(input,h.scope);input.agreementId=other;input.termsVersion=4;
 finish(response({...receipt,proposedByMe:true,status:'PENDING',respondedAt:null}));assert.equal((await pending).ok,true);
});

test('AI history metadata cursor is the dispatched snapshot; both owned readers forward cancellation',async()=>{
 const h=harness(),history=h.load('src/data/aiHistoryClientService.ts'),messages=h.load('src/data/aiHistoryMessagesClientService.ts');
 const before={conversationId:id(31),createdAt:'2026-12-08T11:59:59.000002Z'};
 const row={conversationId:id(32),createdAt:'2026-12-08T11:59:59.000001Z',closedAt:stamp,status:'COMPLETED',title:'Razgovor o radnom profilu',titleSource:'GENERIC',hasSavedProfile:true,visibility:'VISIBLE',canContinue:false,canRead:true};
 const page={schemaVersion:'AI_HISTORY_V1',accountId,purpose:'PROFILE',observedAt:stamp,rows:[row],nextCursor:null,authoritative:true};
 let finish;h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=history.listAiHistory('PROFILE',before);
 before.createdAt=row.createdAt;before.conversationId=row.conversationId;finish(response(page));assert.equal((await pending).ok,true);
 assert.deepEqual(h.calls[0],{name:'rpc_list_owned_ai_history_v1',args:{p_purpose:'PROFILE',p_before_created_at:'2026-12-08T11:59:59.000002Z',p_before_id:id(31),p_limit:20}});
 const transcript={schemaVersion:'AI_HISTORY_MESSAGES_V1',accountId,purpose:'PROFILE',conversationId:row.conversationId,status:'COMPLETED',observedAt:stamp,rows:[{id:id(33),role:'USER',body:'Moj opis.',createdAt:stamp}],hasMore:false,nextBeforeMessageId:null,authoritative:true};
 h.set(response(transcript));assert.equal((await messages.listAiHistoryMessages('PROFILE',row.conversationId)).ok,true);
 for(const run of [(s)=>history.listAiHistory('PROFILE',null,20,s),(s)=>messages.listAiHistoryMessages('PROFILE',row.conversationId,null,50,s)]){
  const already=new AbortController();already.abort();const count=h.calls.length;assert.equal((await run(already.signal)).ok,false);assert.equal(h.calls.length,count);
  const active=new AbortController();h.set(()=>new Promise(resolve=>{finish=resolve;}));const flight=run(active.signal);active.abort();assert.equal((await flight).ok,false);finish(response(transcript));assert.equal(h.calls.length,count+1);
 }
});

test('task workspace walks owned groups, keeps every sibling and never reads another page after the match',async()=>{
 const h=harness(),{readOwnAgreementTask}=h.load('src/data/ownAgreementGroupsPage.ts');
 const wanted=id(60),role='narucilac',signal=new AbortController().signal,calls=[];
 const sibling=[{id:id(61),stanje:'CONFIRMED'},{id:id(62),stanje:'CANCELLED'}];
 const read=async req=>{calls.push(req);const cursor={rank:1,at:stamp,id:id(63),role,viewAt:stamp,view:req.view};
  return req.cursor?{items:[{needId:wanted,role,items:sibling}],hasMore:true,cursor}:{items:[{needId:id(63),role,items:[]}],hasMore:true,cursor};};
 assert.deepEqual(await readOwnAgreementTask(read,wanted,role,'Selidba',signal,true),sibling);
 assert.equal(calls.length,2);assert.equal(calls[1].cursor.id,id(63));assert.ok(calls.every(c=>c.signal===signal&&c.view.section==='active'));
});

test('known task link survives a renamed title; new owner task avoids a needless unfiltered scan',async()=>{
 const h=harness(),{readOwnAgreementTask}=h.load('src/data/ownAgreementGroupsPage.ts');
 const wanted=id(64),role='uskocer',signal=new AbortController().signal,calls=[],items=[{id:id(65)}];
 const read=async req=>{calls.push([req.view.section,req.view.query]);return {items:!req.view.query&&req.view.section==='history'?[{needId:wanted,role,items}]:[],hasMore:false,cursor:null};};
 assert.deepEqual(await readOwnAgreementTask(read,wanted,role,'Stari naziv',signal,true),items);
 assert.deepEqual(calls,[['active','stari naziv'],['history','stari naziv'],['active',''],['history','']]);
 calls.length=0;assert.deepEqual(await readOwnAgreementTask(read,wanted,role,'Nov zadatak',signal,false),[]);assert.equal(calls.length,2);
});

test('task group traversal fails closed on nonprogress and cancellation, never returns false absence',async()=>{
 const h=harness(),{readOwnAgreementTask}=h.load('src/data/ownAgreementGroupsPage.ts');
 const wanted=id(66),role='narucilac',controller=new AbortController();let calls=0;
 const cursor={rank:0,at:stamp,id:id(67),role,viewAt:stamp};
 await assert.rejects(readOwnAgreementTask(async req=>{calls++;return {items:[],hasMore:true,cursor:{...cursor,view:req.view}};},wanted,role,'',controller.signal,false),/INVALID_CURSOR/);assert.equal(calls,2);
 calls=0;await assert.rejects(readOwnAgreementTask(async req=>{calls++;controller.abort();return {items:[{needId:wanted,role,items:[{id:id(68)}]}],hasMore:false,cursor:null};},wanted,role,'',controller.signal,false),/ABORTED/);assert.equal(calls,1);
});

test('calendar and private period reads are cancellable, and private writes reject a retired account before dispatch',async()=>{
 const h=harness(),p=h.load('src/data/agreementPeriodClientService.ts'),c=h.load('src/data/workerCalendarClientService.ts').workerCalendarClientService;
 const start='2026-12-10T10:00:00Z',end='2026-12-10T12:00:00Z',a=new Date(start),b=new Date(end);
 const owned={authoritative:true,from:start,to:end,periods:[{agreementId,startsAt:start,endsAt:end}]};
 h.set(response(owned));assert.equal((await p.readMyAgreementPeriods(a,b,undefined,h.scope)).ok,true);
 h.set(response({authoritative:true,from:start,to:end,events:[]}));assert.equal((await c.readRange(start,end)).ok,true);
 for(const run of [(s)=>p.readMyAgreementPeriods(a,b,s,h.scope),(s)=>c.readRange(start,end,s)]){
  let finish;const already=new AbortController();already.abort();const count=h.calls.length;
  assert.equal((await run(already.signal)).ok,false);assert.equal(h.calls.length,count);
  const active=new AbortController();h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=run(active.signal);active.abort();
  assert.equal((await pending).ok,false);finish(response(owned));assert.equal(h.calls.length,count+1);
 }
 h.session.accountRevision++;const count=h.calls.length;
 assert.equal((await p.setMyAgreementPeriod(agreementId,a,b,h.scope)).kod,'AUTH_ACCOUNT_CHANGED');
 assert.equal((await p.clearMyAgreementPeriod(agreementId,h.scope)).kod,'AUTH_ACCOUNT_CHANGED');
 assert.equal((await p.readMyAgreementPeriods(a,b,undefined,h.scope)).kod,'AUTH_ACCOUNT_CHANGED');assert.equal(h.calls.length,count);
});


test('application decline receipt and RPC are bound to the dispatched immutable command and explicit account',async()=>{
 const h=harness(),{declineApplication}=h.load('src/data/applicationDeclineClientService.ts');
 const command={prijavaId:id(71),potrebaRevizija:2,verzija:3,clientRequestId:'decline-12345678'},original={...command};
 let finish;h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=declineApplication(command,h.scope);
 command.prijavaId=other;command.potrebaRevizija=9;command.verzija=10;command.clientRequestId='changed-12345678';
 finish(response({authoritative:true,status:'NOT_SELECTED',responseId:original.prijavaId}));assert.equal((await pending).ok,true);
 assert.deepEqual(h.calls[0],{name:'rpc_decline_response',args:{p_response_id:original.prijavaId,p_need_revision:2,p_response_version:3,p_client_request_id:original.clientRequestId}});
 h.set(response({authoritative:true,status:'NOT_SELECTED',responseId:other}));assert.equal((await declineApplication(original,h.scope)).ok,false);
 h.session.accountRevision++;const count=h.calls.length;assert.equal((await declineApplication(original,h.scope)).kod,'AUTH_ACCOUNT_CHANGED');assert.equal(h.calls.length,count);
});

const reviewMissing=()=>({data:null,error:{code:'PGRST202',message:'missing function'}});
const reviewCommand=()=>({agreementId,targetAccountId:other,rating:5,tags:['AS_AGREED'],clientRequestId:requestId});
const reviewReceipt=()=>({...reviewCommand(),reviewId:id(70),reviewerAccountId:accountId,createdAt:stamp,idempotentReplay:false,authoritative:true});
test('D12 fallback preserves the original rating command and owner when the v2 function is absent',async()=>{
 const h=harness(true),svc=h.load('src/data/reviewCommentsClientService.ts').reviewCommentsClientService;
 const command=reviewCommand(),scope={...h.scope};let finish;
 h.set((name,args)=>name.endsWith('_v2')?new Promise(resolve=>{finish=resolve;}):response(reviewReceipt()));
 const pending=svc.submit(command,scope);
 command.agreementId=id(71);command.targetAccountId=id(72);command.clientRequestId=id(73);command.rating=1;command.tags.push('ON_TIME');
 scope.accountId=other;scope.accountRevision=2;
 finish(reviewMissing());const result=await pending;
 assert.equal(result.ok,true,result.kod);assert.equal(h.calls.length,2);
 assert.deepEqual(h.calls[1],{name:'rpc_submit_agreement_review',args:{p_agreement_id:agreementId,p_target_account_id:other,p_rating:5,p_tags:['AS_AGREED'],p_client_request_id:requestId}});
});
test('D12 missing-function responses never restart a command or read under a replacement account',async()=>{
 for(const operation of ['submit','context','list'])for(const sameAccount of [false,true]){
  const h=harness(true),mod=h.load('src/data/reviewCommentsClientService.ts'),svc=mod.reviewCommentsClientService;let finish;
  h.set(()=>new Promise(resolve=>{finish=resolve;}));
  const pending=operation==='submit'?svc.submit(reviewCommand()):operation==='context'?svc.context(agreementId):svc.list(id(74));
  h.session.accountRevision++;if(!sameAccount)h.session.user.id=other;
  finish(reviewMissing());const result=await pending;
  assert.equal(result.kod,'AUTH_ACCOUNT_CHANGED',operation);assert.equal(h.calls.length,1);assert.equal(mod.reviewCommentCapability(),'unknown');
 }
});
test('D12 absence cannot silently drop a comment or replay an ambiguous response',async()=>{
 const h=harness(true),svc=h.load('src/data/reviewCommentsClientService.ts').reviewCommentsClientService;
 h.set(reviewMissing());assert.equal((await svc.submit({...reviewCommand(),comment:'Одлично!'})).kod,'REVIEW_COMMENT_UNAVAILABLE');assert.equal(h.calls.length,1);
 const ambiguous=harness(true),client=ambiguous.load('src/data/reviewCommentsClientService.ts').reviewCommentsClientService;
 ambiguous.set({data:null,error:{code:'57014',message:'timeout'}});assert.equal((await client.submit(reviewCommand())).kod,'REVIEW_OUTCOME_UNKNOWN');assert.equal(ambiguous.calls.length,1);
});
test('D12 public comment pagination snapshots the cursor and rejects duplicate logical review ids',async()=>{
 const h=harness(true),svc=h.load('src/data/reviewCommentsClientService.ts').reviewCommentsClientService;
 const profileId=id(74),after={createdAt:stamp,reviewId:id(75)};let finish;
 h.set(()=>new Promise(resolve=>{finish=resolve;}));const pending=svc.list(profileId,{after});
 after.reviewId=id(76);after.createdAt='2026-12-09T12:00:00Z';
 const item={reviewId:id(77),rating:5,comment:'Hvala',createdAt:'2026-12-07T12:00:00Z',agreementId:null,author:{profileId:id(78),role:'WORKER',displayName:null,avatarPath:null}};
 const page=items=>response({profileId,items,hasMore:false,nextAfter:null,authoritative:true});
 finish(page([item]));assert.equal((await pending).ok,true);assert.deepEqual(h.calls[0].args.p_after,{createdAt:stamp,reviewId:id(75)});
 h.set(page([item,{...item,reviewId:item.reviewId.toUpperCase()}]));assert.equal((await svc.list(profileId)).ok,false);
});

test('given ratings replace a successful retry, remove authoritative absence and retain only failed old rows',()=>{
 const {afterRetryGiven}=harness().load('src/ui/reviews/givenRatings.ts');
 const old=[1,2,3,4].map(n=>({agreementId:id(80+n),rating:5,createdAt:stamp,title:'Staro',comment:'Staro',person:null,givenAs:'WORKER'}));
 const state={finished:[],asked:4,rows:old,failed:old.slice(0,3).map(row=>row.agreementId)};
 const fresh={...old[0],comment:'Novo'};
 const result=afterRetryGiven(state,{rows:[fresh],failed:[old[2].agreementId]},state.failed);
 assert.deepEqual(result.rows.map(row=>[row.agreementId,row.comment]),[[old[2].agreementId,'Staro'],[old[3].agreementId,'Staro'],[old[0].agreementId,'Novo']]);
 assert.deepEqual(result.failed,[old[2].agreementId]);assert.equal(result.asked,4);
});
test('given ratings preserve exact timestamp order and original Agreement order for equal instants',async()=>{
 const {readGivenStep}=harness().load('src/ui/reviews/givenRatings.ts');
 const agreements=[1,2,3].map(n=>({id:id(90+n),naslov:`Dogovor ${n}`,stanje:'COMPLETED',ucesnici:[]}));
 const resolvers=new Map();const pending=readGivenStep(agreements,agreementId=>new Promise(resolve=>resolvers.set(agreementId,resolve)),()=>true);
 const answer=(createdAt)=>({ok:true,podatak:{review:{rating:5,createdAt,comment:null},targetAccountId:other}});
 resolvers.get(agreements[2].id)(answer('2026-12-08T12:00:00.000002Z'));
 resolvers.get(agreements[1].id)(answer('2026-12-08T12:00:00.000001Z'));
 resolvers.get(agreements[0].id)(answer('2026-12-08T13:00:00.000001+01:00'));
 const result=await pending;assert.deepEqual(result.rows.map(row=>row.agreementId),[agreements[2].id,agreements[0].id,agreements[1].id]);
});

const receivedRow=(n,createdAt=stamp)=>({reviewId:id(n),rating:5,tags:[],createdAt,agreementId:id(n+100),taskTitle:'Pomoć',receivedAs:'WORKER',reviewer:{profileId:null,role:'REQUESTER',displayName:null,avatarPath:null,masked:true},comment:'Hvala'});
const receivedCursor=(row)=>`${row.createdAt.replace(/Z$/,'.000000Z')}|${row.reviewId.toLowerCase()}`;
const receivedPage=(items,patch={})=>response({schema:'RECEIVED_REVIEWS_V1',mode:'COMMENTED_ONLY',items,hasMore:false,nextAfter:null,limit:2,totalCount:4,notListedCount:1,asOf:stamp,authoritative:true,...patch});
test('received reviews enforce exact descending keyset and the cursor of the last row',async()=>{
 const h=harness(),svc=h.load('src/data/workTrustClientService.ts').workTrustClientService;
 const newer=receivedRow(123),older=receivedRow(122),last=receivedRow(121,'2026-12-07T12:00:00Z');
 const after=receivedCursor(older);
 h.set(receivedPage([newer,older],{hasMore:true,nextAfter:after}));assert.equal((await svc.receivedReviews({limit:2},h.scope)).ok,true);
 h.set(receivedPage([last]));assert.equal((await svc.receivedReviews({limit:2,after},h.scope)).ok,true);
 for(const bad of [receivedPage([older,newer]),receivedPage([newer,{...newer,reviewId:newer.reviewId.toUpperCase()}]),receivedPage([newer,older],{hasMore:true,nextAfter:receivedCursor(newer)}),receivedPage([newer],{hasMore:true,nextAfter:receivedCursor(newer)}),receivedPage([older])]){
  h.set(bad);assert.equal((await svc.receivedReviews({limit:2,after:bad.data.items[0]===older&&bad.data.items.length===1?after:null},h.scope)).ok,false);
 }
 const count=h.calls.length;assert.equal((await svc.receivedReviews({limit:2,after:`2026-02-30T12:00:00.000000Z|${older.reviewId}`},h.scope)).ok,false);assert.equal(h.calls.length,count);
});
test('received reviews compare microseconds, preserve equivalent offsets and accept the server visibility mode',async()=>{
 const h=harness(),svc=h.load('src/data/workTrustClientService.ts').workTrustClientService;
 const newer=receivedRow(121,'2026-12-08T13:00:00.000002+01:00'),older=receivedRow(122,'2026-12-08T12:00:00.000001Z');
 h.set(receivedPage([newer,older],{hasMore:true,nextAfter:`2026-12-08T12:00:00.000001Z|${older.reviewId}`}));assert.equal((await svc.receivedReviews({limit:2},h.scope)).ok,true);
 h.set(receivedPage([older,newer]));assert.equal((await svc.receivedReviews({limit:2},h.scope)).ok,false);
 h.set(receivedPage([{...newer,comment:null}]));assert.equal((await svc.receivedReviews({limit:2},h.scope)).ok,false);
 h.set(receivedPage([{...newer,comment:null}],{mode:'ALL',notListedCount:0}));assert.equal((await svc.receivedReviews({limit:2},h.scope)).ok,true);
});
