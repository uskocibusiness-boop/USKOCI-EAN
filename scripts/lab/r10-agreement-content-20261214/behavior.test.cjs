'use strict';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { prepare, MARKER, CONTRACT, next } = require('./fixture.cjs');
const { prepareWithDatabase, DESCRIPTOR_ENV } = require('./native-db.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const normalize = input => { const v=JSON.parse(JSON.stringify(input));for(const key of ['captured_at','transaction_read_only','normalized_sections'])delete v[key];return v; };
const nativeRequested = process.env[DESCRIPTOR_ENV] !== undefined;
const names = [
 'source authority, ACL and exact calendar rule',
 'private and group text photo voice content completes through existing Storage owner',
 'shared group waits for every completed Agreement and latest anniversary',
 'account-wide holds protect content while unrelated AI hold does not',
 'immutable evidence protects precise assets without first100 starvation',
 'pending Storage outcomes do not starve later enqueue or dispatch',
 'hundred closing-peer parents cannot hide an independent eligible subject',
 'Storage unknown outcome, stale attempt, absence and retired path fences',
 'active peer closure blocks, confirmed CLOSED peer does not block another owner',
 'canonical cancellation migration and writer clock do not admit a new deletion period',
];
const proof = {
 schemaVersion:1,status:'FAILED',sourceSha:process.env.GITHUB_SHA||'LOCAL_UNCOMMITTED',
 preimage:{nativeRunId:'49202158145',sourceSha:'d093c99a04555ca22a532c7984c8885554993b80',
 sqlSha256:'f754f81f4fe84d7c9daa6e57f1695fd88892a60a923e283ff6938945dc067cfe',
 provenanceSha256:'f7bc4c137883bad0dfb86f487844d08e4a3f4fcd20305d13fd924581a67f5703'},
 engine:nativeRequested?null:'PGlite PostgreSQL 18',
 seams:[nativeRequested?'Native database requested; ownership and engine remain unverified until connection succeeds':'Existing declared managed Auth/Storage/PostGIS relational fixture','Synthetic guarded parent/selection records; actual completion/cancellation/message/media/retention RPCs',
 'Historical tests change only canonical completion timestamps after actual completion','Storage object metadata deletion exercises actual SQL guards; no HTTP or binary-storage claim',
 'Explicit managed Auth metadata outcome after actual closure dispatch; no GoTrue claim','Temporary exact source seal in rollback-only fixture; production readiness restored false'],
 censusScope:{schemas:['public','private','rls_private'],relationKinds:['r','p','v','m','S','f']},
 nativeRequested,nativeExecuted:false,nativeProvenance:null,hostedCalls:0,noHostedCalls:true,cases:[],clientProjections:{},
};
let f;
before(async()=>{
 f=await prepareWithDatabase(prepare,provenance=>{
  // This callback follows the real pg.Client connection and identity query.
  // Keep that observed provenance even if the later fixture preparation fails.
  proof.engine=provenance.engine;proof.sourceSha=provenance.sourceSha;
  proof.nativeExecuted=true;proof.nativeProvenance=provenance;
  proof.seams[0]='Owned PostgreSQL 17 through one persistent pg.Client; no PGlite platform substitution';
 });
 proof.before=f.before;proof.after=f.after;
 proof.storageMetadataFixture=f.storageMetadataFixture;
 if(nativeRequested) proof.seams[3]='Rollback-only SQL metadata fixture uses the official transaction-local Storage API DELETE context; managed and application triggers remain enabled. Actual HTTP/binary Storage is qualified separately.';
});
after(async()=>{
 let restored=false,closed=false;
 try {
  if(f){
   await f.call('pg_temp.o10_restore_source');
   proof.sourceReady=await f.call('private.retention_ai_source_ready');assert.equal(proof.sourceReady,false);
   await f.actor(f.legacyEvent,f.legacyEvent.requester);
   proof.retentionStatus=await f.call('public.rpc_get_retention_execution_status');
   assert.equal(proof.retentionStatus.engineVersion,'R10_RETENTION_V4');
   assert.equal(proof.retentionStatus.executionAdmitted,false);
   assert.equal(proof.retentionStatus.datasets.length,4);
   assert.ok(proof.retentionStatus.datasets.every(x=>x.ready===false));
   await f.db.exec('ROLLBACK TO SAVEPOINT before_successor');
   assert.deepEqual(normalize(await capture(f.db)),normalize(f.baseline),'exact797 full catalog restored after successor DDL and behavior');
   proof.rollback={...await f.counts(),fullCatalogRestored:true};
   assert.equal(proof.rollback.functions,797);assert.equal(proof.rollback.relations,170);
   await f.db.exec('ROLLBACK');restored=true;
  }
 } finally {
  try {
   if(f){await f.db.close();closed=true;}
  } finally {
   // A failed close must still leave a failed proof, not skip its publication.
   proof.status=restored&&closed&&proof.cases.length===names.length&&proof.cases.every(x=>x.status==='PASS')?'PASS':'FAILED';
   if(process.env.USKOCI_AGREEMENT_CONTENT_PROOF){
    fs.mkdirSync(path.dirname(process.env.USKOCI_AGREEMENT_CONTENT_PROOF),{recursive:true});
    fs.writeFileSync(process.env.USKOCI_AGREEMENT_CONTENT_PROOF,JSON.stringify(proof,null,2)+'\n');
   }
  }
 }
});
function scenario(index,run){
 test(names[index],async()=>{
  try {
   await f.db.exec('SAVEPOINT behavior_case');
   let details;
   try {details=await run();}
   finally{await f.db.exec('ROLLBACK TO SAVEPOINT behavior_case;RELEASE SAVEPOINT behavior_case;');}
   proof.cases.push({name:names[index],status:'PASS',...details});
  }
  catch(error){proof.cases.push({name:names[index],status:'FAILED',code:error.code||error.name});throw error;}
 });
}
async function setContract(nextContract){
 await f.db.query("UPDATE private.retention_policy_sets SET retention_execution=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('agreementMessages',$1::jsonb) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id",[JSON.stringify(nextContract)]);
}
async function unlinkedPhotos(d,count,{protectedAssets=false}={}){
 const ids=Array.from({length:count},next),owner=d.workers[0];
 await f.actor(d,owner,'service_role');
 await f.db.query("INSERT INTO private.agreement_photo_uploads_v5(id,account_id,agreement_id,agreement_version,client_request_id,state,input_sha256,input_bytes,input_type,admitted_at,sanitized_sha256,storage_path,width,height,byte_size,dispatch_state,dispatch_outcome) SELECT v,$1::uuid,$2::uuid,1,v,'READY',repeat('a',64),80,'image/jpeg',clock_timestamp(),repeat('b',64),($1::uuid)::text||'/agreement-v5/'||v::text||'/'||repeat('b',64)||'.jpg',20,20,80,'SETTLED','STORED' FROM unnest($3::uuid[])v",[owner,d.agreements[0],ids]);
 await f.db.query("INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) SELECT 'profile-media',storage_path,account_id::text,'{\"size\":80,\"mimetype\":\"image/jpeg\"}' FROM private.agreement_photo_uploads_v5 WHERE id=ANY($1::uuid[])",[ids]);
 if(protectedAssets)await f.db.query("INSERT INTO private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) SELECT v,$1,'SUPPORT_CASE',$2,1 FROM unnest($3::uuid[])v",[owner,next(),ids]);
 return ids;
}
scenario(0,async()=>{
 assert.ok(await f.call('private.closure_source_digest_v5'));
 assert.equal(await f.call('private.retention_ai_source_ready'),true,'all real structural guards and local exact source seal');
 for(const signature of f.review.newSignatures){
  const allowed=await f.value("SELECT has_function_privilege('anon',$1,'EXECUTE') OR has_function_privilege('authenticated',$1,'EXECUTE') OR has_function_privilege('service_role',$1,'EXECUTE') value",[signature]);
  assert.equal(allowed,false,signature+' is internal-only');
 }
 const d=await f.domain();await f.textMessage(d);await f.complete(d);
 await f.db.exec("SET LOCAL timezone='Pacific/Auckland'");
 let c=await f.call('private.retention_agreement_candidate',[d.agreements[0],null,d.workers[0]]);
 assert.equal(new Date(c.dueAt).toISOString(),'2021-02-28T12:00:00.000Z');assert.equal(c.due,true);
 await f.db.exec("SET LOCAL timezone='UTC'");
 await setContract({...CONTRACT,calendarYears:2});assert.equal(await f.call('private.retention_agreement_binding'),null);
 assert.equal((await f.claim(d.workers[0])).code,'POLICY_NOT_READY');await setContract(CONTRACT);
 const original=await f.value("SELECT pg_get_functiondef('private.retention_agreement_held(jsonb)'::regprocedure) value");
 await f.db.exec(original.replace('AS $function$','AS $function$\n-- unreviewed source drift'));
 assert.equal(await f.call('private.retention_ai_source_ready'),false);
 assert.equal((await f.claim(d.workers[0])).code,'SOURCE_NOT_READY');await f.db.exec(original);
 assert.equal(await f.call('private.retention_ai_source_ready'),true);
 const fresh=await f.domain();await f.textMessage(fresh);await f.complete(fresh,0,null);
 c=await f.call('private.retention_agreement_candidate',[fresh.agreements[0],null,fresh.workers[0]]);
 assert.equal(c.due,false);assert.equal((await f.claim(fresh.workers[0])).kind,'NONE');
 return {leapDayCalendarUTC:true,nonDuePreserved:true,privateHelpersDenied:f.review.newSignatures.length,policyAndSourceDriftDenied:true};
});
scenario(1,async()=>{
 const d=await f.domain(2),owner=d.workers[0];
 const pt=await f.textMessage(d),pp=await f.mediaMessage(d,'PHOTO'),pv=await f.mediaMessage(d,'VOICE');
 const gt=await f.textMessage(d,true),gp=await f.mediaMessage(d,'PHOTO',true),gv=await f.mediaMessage(d,'VOICE',true);
 await f.complete(d,0,'2020-02-29T12:00:00Z');await f.complete(d,1,'2020-03-01T12:00:00Z');
 const jobs=[];
 for(let i=0;i<2;i++){
  const j=await f.claim(owner);assert.equal(j.kind,'CLAIMED');const r=await f.execute(j);
  assert.equal(r.status,'WAITING');assert.equal(r.redactedMessages,3);assert.equal(r.storagePending,true);
  const replay=await f.execute(j);assert.equal(replay.idempotentReplay,true);assert.equal(replay.redactedMessages,3);jobs.push(j);
 }
 assert.equal(await f.value("SELECT count(*)::integer value FROM private.retention_storage_actions"),4);
 const actions=await f.drainStorage();assert.equal(actions.length,4);
 for(let i=0;i<2;i++){const j=await f.claim(owner);assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'SUCCEEDED');}
 assert.equal((await f.claim(owner)).kind,'NONE');
 await f.actor(d);
 const privatePage=await f.call('public.rpc_read_agreement_messages_page_v2',[owner,d.agreements[0],50,null,null]);
 const groupPage=await f.call('public.rpc_read_group_messages_v5',[owner,d.group,null,null]);
 await f.actor(d,d.requester);
 const privatePeerPage=await f.call('public.rpc_read_agreement_messages_page_v2',[d.requester,d.agreements[0],50,null,null]);
 const groupPeerPage=await f.call('public.rpc_read_group_messages_v5',[d.requester,d.group,null,null]);
 for(const page of [privatePage,groupPage,privatePeerPage,groupPeerPage]){
  assert.equal(page.messages.length,3);assert.ok(page.messages.every(m=>m.body===MARKER));
  assert.ok(page.messages.every(m=>m.media===undefined&&m.voice==null&&(!m.photos||m.photos.length===0)));
 }
 assert.deepEqual(privatePage.messages.map(m=>m.messageId),privatePeerPage.messages.map(m=>m.messageId));
 assert.deepEqual(groupPage.messages.map(m=>m.messageId),groupPeerPage.messages.map(m=>m.messageId));
 proof.clientProjections={privatePage,groupPage,privatePeerPage,groupPeerPage};
 await f.actor(d);
 await f.reject(()=>f.call('public.rpc_send_agreement_message_v2',[owner,d.agreements[0],pt.key,pt.body]),/CONFLICT|REUSED|KEY|MESSAGE|AGREEMENT_NOT_ACTIVE/);
 await f.reject(()=>f.call('public.rpc_send_group_message_v5',[owner,d.group,gt.key,gt.body]),/CONFLICT|REUSED|KEY|GROUP/);
 assert.equal(await f.value('SELECT count(*)::integer value FROM public.agreement_messages WHERE agreement_id=$1',[d.agreements[0]]),3);
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.group_messages_v5 WHERE group_id=$1',[d.group]),3);
 assert.equal(await f.value("SELECT count(*)::integer value FROM private.agreement_photo_uploads_v5 WHERE id=$1",[pp.assetId]),0);
 assert.equal(await f.value("SELECT count(*)::integer value FROM private.agreement_voice_uploads_v1 WHERE id=$1",[pv.assetId]),0);
 assert.equal(await f.value("SELECT count(*)::integer value FROM private.group_media_uploads_v5 WHERE id=ANY($1::uuid[])",[[gp.assetId,gv.assetId]]),0);
 assert.equal(await f.value('SELECT count(*)::integer value FROM public.agreement_versions WHERE agreement_id=ANY($1::uuid[])',[d.agreements]),2);
 const ownExport=await f.exportSnapshot(d,owner),peerExport=await f.exportSnapshot(d,d.requester);
 assert.equal(ownExport.datasets.ownRetentionJobs.length,2);assert.equal(peerExport.datasets.ownRetentionJobs.length,0);
 assert.ok(ownExport.datasets.ownRetentionJobs.some(x=>x.agreementId===d.agreements[0]&&x.groupId===null));
 assert.ok(ownExport.datasets.ownRetentionJobs.some(x=>x.groupId===d.group&&x.agreementId===null));
 for(const snapshot of [ownExport,peerExport]){
  assert.equal(snapshot.datasets.agreements.find(x=>x.id===d.agreements[0]).cancelledAt,null);
  assert.ok(snapshot.datasets.ownRetentionJobs.every(x=>!('source_scope' in x)&&!('sourceScope' in x)));
 }
 return {redactedMessages:6,verifiedStorageActions:4,allFourMediaKinds:true,antiReplayIdentityRetained:true,coreTermsPreserved:true,
 actualRpcProjections:4,actualOwnExports:2,ownJobReferences:2,peerJobReferences:0};
});
scenario(2,async()=>{
 const d=await f.domain(2);await f.textMessage(d,true);await f.complete(d,0);
 assert.equal(await f.call('private.retention_agreement_candidate',[null,d.group,d.workers[0]]),null,'unfinished other Agreement preserves shared purpose');
 await f.complete(d,1,null);
 let c=await f.call('private.retention_agreement_candidate',[null,d.group,d.workers[0]]);
 assert.equal(c.due,false,'latest completed Agreement owns shared clock');
 await f.db.query("UPDATE public.agreement_execution SET completed_at='2020-03-02T08:00:00Z' WHERE agreement_id=$1",[d.agreements[1]]);
 c=await f.call('private.retention_agreement_candidate',[null,d.group,d.workers[0]]);
 assert.equal(new Date(c.completedAt).toISOString(),'2020-03-02T08:00:00.000Z');
 assert.equal(new Date(c.dueAt).toISOString(),'2021-03-02T08:00:00.000Z');
 const j=await f.claim(d.workers[0]);assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'SUCCEEDED');
 return {activeSharedPurposePreserved:true,latestCompletedCalendarClock:true};
});
scenario(3,async()=>{
 const d=await f.domain();await f.textMessage(d);await f.mediaMessage(d,'VOICE');await f.complete(d);
 await f.auth(null,'service_role');
 await f.call('public.rpc_set_retention_hold',[d.requester,null,'r53-account-hold',true,0]);
 let j=await f.claim(d.workers[0]),r=await f.execute(j);assert.equal(r.code,'HELD');
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.retention_storage_actions'),0);
 assert.equal(await f.value('SELECT bool_and(body<>$2) value FROM public.agreement_messages WHERE agreement_id=$1',[d.agreements[0],MARKER]),true);
 await f.call('public.rpc_set_retention_hold',[d.requester,null,'r53-account-hold',false,1]);
 const conversation=next();
 await f.db.query("INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version) VALUES($1,$2,'NEED_INTAKE','OPEN','NEED_FACT_V2')",[conversation,d.requester]);
 await f.call('public.rpc_set_retention_hold',[d.requester,conversation,'r53-unrelated-ai',true,0]);
 j=await f.again(j,d.workers[0]);r=await f.execute(j);assert.equal(r.status,'WAITING');assert.equal(r.redactedMessages,2);
 assert.equal((await f.drainStorage()).length,1);j=await f.claim(d.workers[0]);assert.equal((await f.execute(j)).status,'SUCCEEDED');
 return {recipientAccountHoldApplied:true,unrelatedAiConversationHoldDoesNotCoverVoice:true};
});
scenario(4,async()=>{
 const d=await f.domain(),ids=await unlinkedPhotos(d,101,{protectedAssets:true}),free=next();
 await f.db.query("INSERT INTO private.agreement_photo_uploads_v5(id,account_id,agreement_id,agreement_version,client_request_id,state,cancelled_at) VALUES($1,$2,$3,1,$1,'CANCELLED',clock_timestamp())",[free,d.workers[0],d.agreements[0]]);
 await f.complete(d);const j=await f.claim(d.workers[0]),r=await f.execute(j);
 assert.equal(r.code,'SHARED_REFERENCE');assert.equal(r.deletedMediaRecords,1);
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.agreement_photo_uploads_v5 WHERE id=ANY($1::uuid[])',[ids]),101);
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.agreement_photo_uploads_v5 WHERE id=$1',[free]),0);
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.retention_storage_actions'),0);
 return {protectedAssets:101,independentLaterAssetDeleted:true,evidenceRowsPreserved:true};
});
scenario(5,async()=>{
 const blocked=await f.domain();const ids=await unlinkedPhotos(blocked,102);await f.complete(blocked);
 let j=await f.claim(blocked.workers[0]);assert.equal((await f.execute(j)).status,'WAITING');
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.retention_storage_actions WHERE job_id=$1',[j.jobId]),100);
 j=await f.again(j,blocked.workers[0]);assert.equal((await f.execute(j)).status,'WAITING');
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.retention_storage_actions WHERE job_id=$1',[j.jobId]),102,'unknown first100 do not consume later enqueue batch');
 await f.startClosure(blocked,blocked.requester);
 const eligible=await f.domain();await f.mediaMessage(eligible,'PHOTO');await f.complete(eligible);
 const eligibleJob=await f.claim(eligible.workers[0]);assert.equal((await f.execute(eligibleJob)).status,'WAITING');
 await f.auth(null,'service_role');const action=await f.call('public.rpc_claim_retention_storage_action_service');
 assert.equal(action.jobId,eligibleJob.jobId,'102 persisted peer-closure blockers cannot hide later Storage action');
 assert.equal(await f.value('SELECT count(*)::integer value FROM private.agreement_photo_uploads_v5 WHERE id=ANY($1::uuid[])',[ids]),102);
 return {pendingEarlierActions:102,secondBatchEnqueued:true,laterIndependentStorageClaimed:true};
});
scenario(6,async()=>{
 const shared=await f.domain();await f.textMessage(shared);await f.complete(shared);
 for(let i=1;i<100;i++){const d=await f.domain(1,shared);await f.textMessage(d);await f.complete(d);}
 await f.startClosure(shared,shared.requester);
 const independent=await f.domain();await f.textMessage(independent);await f.complete(independent);
 const job=await f.claim(null);assert.equal(job.kind,'CLAIMED');
 assert.equal(await f.value('SELECT account_id value FROM private.retention_jobs WHERE id=$1',[job.jobId]),independent.workers[0]);
 assert.equal((await f.execute(job)).status,'SUCCEEDED');
 return {closingPeerParents:100,laterIndependentParentClaimed:true};
});
scenario(7,async()=>{
 const d=await f.domain(),m=await f.mediaMessage(d,'PHOTO');await f.complete(d);
 const j=await f.claim(d.workers[0]);await f.execute(j);await f.auth(null,'service_role');
 let a=await f.call('public.rpc_claim_retention_storage_action_service');
 if(f.storageMetadataFixture.nativeProviderContext) {
  await f.reject(()=>f.db.query('DELETE FROM storage.objects WHERE bucket_id=$1 AND name=$2',[a.bucket,a.objectPath]),
   {code:'42501',message:/Direct deletion from storage tables is not allowed/});
 }
 await f.reject(()=>f.deleteStorageMetadata(a.bucket,a.objectPath),
  f.storageMetadataFixture.nativeProviderContext?{code:'55000',message:/IMMUTABLE/}:/IMMUTABLE/);
 await f.reject(async()=>{await f.db.exec("SET LOCAL ROLE service_role");await f.call('private.retention_agreement_apply_row',[j.jobId,'private.agreement_photo_uploads_v5',m.assetId]);},/permission denied/);
 await f.reject(async()=>{await f.db.exec("SELECT set_config('uskoci.retention_mutation','authorized',true)");await f.db.query('DELETE FROM private.agreement_photo_uploads_v5 WHERE id=$1',[m.assetId]);},/IMMUTABLE/);
 assert.equal((await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId])).admitted,true);
 assert.equal((await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId])).admitted,false);
 await f.reject(()=>f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']),/NOT_ABSENT/);
 const oldAttempt=a.attemptId;
 await f.db.query("UPDATE private.retention_storage_actions SET dispatched_at=clock_timestamp()-interval '16 minutes' WHERE id=$1",[a.actionId]);
 a=await f.call('public.rpc_claim_retention_storage_action_service');assert.notEqual(a.attemptId,oldAttempt);assert.equal(a.state,'PENDING');
 await f.reject(()=>f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,oldAttempt]),/ATTEMPT_STALE/);
 await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId]);
 const snapshot={kind:'AGREEMENT_MESSAGE',id:m.result.messageId,revision:1,content:{media:[{assetId:m.assetId,sha256:'b'.repeat(64)}]}};
 await f.reject(()=>f.call('private.support_capture_media_v5',[next(),1,JSON.stringify(snapshot)]),/RETENTION_STORAGE_PATH_RETIRED/);
 await f.db.exec("SELECT set_config('request.jwt.claims','{}',true)");
 await f.deleteStorageMetadata(a.bucket,a.objectPath);
 await f.auth(null,'service_role');
 const verified=await f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']);
 assert.equal(verified.state,'VERIFIED');
 assert.deepEqual(await f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']),verified);
 await f.reject(()=>f.db.query("INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES($1,$2,$3,'{\"size\":80,\"mimetype\":\"image/jpeg\"}')",[a.bucket,a.objectPath,d.workers[0]]),/RETIRED|IMMUTABLE/);
 const again=await f.claim(d.workers[0]);assert.equal((await f.execute(again)).status,'SUCCEEDED');
 return {nakedStorageDeleteDenied:true,managedStorageApiGateDenied:f.storageMetadataFixture.nativeProviderContext?true:null,
 providerContextApplicationGuardDenied:true,privateMutationDenied:true,forgedGucDenied:true,lostOutcomeRetriedWithNewAttempt:true,
 presentObjectNotAbsence:true,lateReferenceDenied:true,retiredPathCannotReappear:true,verifiedReplayStable:true};
});
scenario(8,async()=>{
 const d=await f.domain(2);await f.textMessage(d,true);await f.complete(d,0);await f.complete(d,1);
 // Reproduce the failed fixture's historical missing scope key. The actual
 // closure must preserve unknown attribution. Roll this branch back before
 // the canonical empty-scope CLOSED path below; no production guard is changed.
 let historicalScopeExceptions;
 await f.db.exec('SAVEPOINT historical_scope_fixture');
 try {
  await f.actor(d,d.workers[1]);
  await f.db.query("UPDATE public.agreement_versions SET terms=terms-'scope_note',content_hash=encode(extensions.digest((terms-'scope_note')::text,'sha256'),'hex') WHERE agreement_id=$1 AND version=1",[d.agreements[1]]);
  await f.startClosure(d,d.workers[1]);
  historicalScopeExceptions=await f.call('private.closure_erasure_exceptions_v5',[d.workers[1]]);
  assert.deepEqual(historicalScopeExceptions,['HISTORY_ATTRIBUTION_REVIEW_REQUIRED']);
  assert.equal(await f.value("SELECT count(*)::int value FROM private.closure_scope_sources_v5 s JOIN public.agreement_versions v ON v.agreement_id=s.agreement_id AND v.version::text=s.source_id WHERE s.account_id=$1 AND s.source_kind='VERSION' AND s.scope_author IS NULL AND NOT(v.terms?'scope_note')",[d.workers[1]]),1);
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT historical_scope_fixture;RELEASE SAVEPOINT historical_scope_fixture;');}
 const receipt=await f.closeExisting(d,d.workers[1],async()=>{
  assert.equal((await f.claim(d.workers[0])).kind,'NONE','persisted EXECUTING peer blocks between closure steps');
 });
 assert.equal(receipt.state,'CLOSED');
 const j=await f.claim(d.workers[0]);assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'SUCCEEDED');
 return {historicalScopeExceptions,unknownHistoricalScopePreserved:true,actualPeerClosureFinalized:true,executingPeerBlocked:true,closedPeerDoesNotRetainOtherOwnerContent:true};
});
scenario(9,async()=>{
 for(const [d,expected]of [[f.legacyEvent,'MATCHED_EVENT'],[f.legacyMutual,'MATCHED_MUTUAL_RECEIPT'],[f.legacyUnknown,null]]){
  const clock=await f.value("SELECT jsonb_build_object('at',cancelled_at,'source',cancelled_at_source) value FROM public.agreement_execution WHERE agreement_id=$1",[d.agreements[0]]);
  assert.equal(clock.source,expected);assert.equal(clock.at===null,expected===null);
  assert.equal(await f.call('private.retention_agreement_candidate',[d.agreements[0],null,d.requester]),null);
 }
 const d=await f.domain();await f.actor(d,d.requester);
 await f.call('public.rpc_cancel_agreement',[d.agreements[0],'Canonical cancellation clock']);
 const clock=await f.value("SELECT jsonb_build_object('at',x.cancelled_at,'source',x.cancelled_at_source,'matchesEvent',x.cancelled_at=e.created_at) value FROM public.agreement_execution x JOIN public.user_activity_events e ON e.entity_id=x.agreement_id AND e.dedupe_key='agreement-cancelled:'||x.agreement_id::text WHERE x.agreement_id=$1",[d.agreements[0]]);
 assert.equal(clock.source,'SERVER_TRANSITION');assert.equal(clock.matchesEvent,true);
 await f.reject(()=>f.db.query("UPDATE public.agreement_execution SET cancelled_at=cancelled_at-interval '1 year' WHERE agreement_id=$1",[d.agreements[0]]),/CLOCK_IMMUTABLE/);
 const facts=await f.call('private.agreement_cancellation_facts_v1',[d.agreements[0]]);
 assert.equal(new Date(facts.cancelledAt).toISOString(),new Date(clock.at).toISOString());
 assert.equal(await f.call('private.retention_agreement_candidate',[d.agreements[0],null,d.requester]),null);
 for(const account of [d.requester,d.workers[0]]){
  const snapshot=await f.exportSnapshot(d,account);
  assert.equal(new Date(snapshot.datasets.agreements.find(x=>x.id===d.agreements[0]).cancelledAt).toISOString(),new Date(clock.at).toISOString());
 }
 for(const account of [f.legacyUnknown.requester,f.legacyUnknown.workers[0]]){
  const snapshot=await f.exportSnapshot(f.legacyUnknown,account);
  assert.equal(snapshot.datasets.agreements.find(x=>x.id===f.legacyUnknown.agreements[0]).cancelledAt,null);
 }
 return {exactEventBackfill:true,exactMutualReceiptBackfill:true,unknownClockRetainedNull:true,serverClockImmutable:true,
 cancelledPeriodicRuleNotAdmitted:true,actualCanonicalAndUnknownClockExports:4};
});
