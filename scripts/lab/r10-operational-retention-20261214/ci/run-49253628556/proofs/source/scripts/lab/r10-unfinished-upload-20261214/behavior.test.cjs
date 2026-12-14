'use strict';
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {prepare,CONTRACT,SHAPES,next}=require('./fixture.cjs');
const {prepareWithDatabase}=require('../r10-agreement-content-20261214/native-db.cjs');
const review=JSON.parse(fs.readFileSync(path.join(__dirname,'review-input.json'),'utf8'));
const names=[
 'exact24h authority, private ACL, closed source and actual V5 status projections',
 'six PROCESSING forms become terminal receipts and fresh keys remain usable',
 'six STAGED forms require positive Storage absence and reject every late producer',
 'finite canonical admission clock preserves younger uploads and every READY form',
 'scoped holds, immutable evidence and shared facts protect only their own upload',
 'blocked policy and unknown Storage outcomes retry without reviving an original command',
 'one hundred protected uploads cannot hide an independent due receipt',
 'pending unfinished Storage work blocks closure until verified minimization',
 'actual active peer closure blocks while a CLOSED peer cannot strand another owner',
 'Need and Agreement cleanup owners cannot steal an unfinished retirement in either order',
];
const proof={
 schemaVersion:1,status:'FAILED_OR_INCOMPLETE',sourceSha:process.env.GITHUB_SHA||'LOCAL_UNCOMMITTED',
 preimage:review.preimage,engine:'PGlite PostgreSQL 18',nativeExecuted:false,hostedCalls:0,noHostedCalls:true,
 censusScope:{schemas:['public','private','rls_private'],relationKinds:['r','p','v','m','S','f'],
  routineKind:'APPLICATION_ROUTINES_INCLUDING_ONE_PROCEDURE'},
 seams:[
  'Qualified native797 source plus exact frozen812 six-SQL replay; no claimed812 native capture until independently supplied',
  'Synthetic initial historical upload rows obey original constraints and triggers; no immutable clock UPDATE or trigger disable',
  'Real producer READ/CLAIM/STAGE/DISPATCH/SETTLE, retirement, Storage receipt, closure and own-export RPCs',
  'Storage metadata uses the existing declared managed API database context only; no HTTP or physical-byte deletion claim',
  'Exact temporary source admission and synthetic policy exist only inside the rolled-back fixture',
 ],
 cases:[],clientProjections:{},finalSourceReady:null,
};
let f;
before(async()=>{
 try{
  f=await prepareWithDatabase(prepare,actual=>{
   proof.engine=actual.engine;proof.nativeExecuted=true;proof.nativeDatabase=actual;
  });
  proof.before=f.before;proof.after=f.after;proof.clientProjections=f.projections;
 }catch(error){proof.setupError={code:error.code||error.name,message:String(error.message).slice(0,600)};throw error;}
});
after(async()=>{
 let restored=false;
 try{
  if(f){
   Object.assign(proof,await f.restore());restored=true;
   if(f.nativeStorageMetadataContext)proof.nativeStorageMetadataContext={...f.nativeStorageMetadataContext};
  }
 }finally{
  if(f)await f.db.close();
  proof.status=restored&&proof.cases.length===names.length&&proof.cases.every(c=>c.status==='PASS')?'PASS':'FAILED_OR_INCOMPLETE';
  if(process.env.USKOCI_UNFINISHED_UPLOAD_PROOF){
   fs.mkdirSync(path.dirname(process.env.USKOCI_UNFINISHED_UPLOAD_PROOF),{recursive:true});
   fs.writeFileSync(process.env.USKOCI_UNFINISHED_UPLOAD_PROOF,JSON.stringify(proof,null,2)+'\n');
  }
 }
});
function scenario(index,run){
 test(names[index],async()=>{
  await f.db.exec('SAVEPOINT unfinished_behavior_case');
  try{const details=await run();proof.cases.push({name:names[index],status:'PASS',...details});}
  catch(error){proof.cases.push({name:names[index],status:'FAILED',code:error.code||error.name,message:String(error.message).slice(0,600)});throw error;}
  finally{await f.db.exec('ROLLBACK TO SAVEPOINT unfinished_behavior_case;RELEASE SAVEPOINT unfinished_behavior_case;');}
 });
}
function receipt(item,response){return item.owned?(response.asset||response):response.receipt;}
function assertFailed(item,response){
 const r=receipt(item,response);assert.equal(r.state,'FAILED');assert.equal(r.assetId,item.assetId);
 assert.equal(r.accountId,item.owner);assert.equal(r.clientRequestId,item.key);
 if(item.owned){assert.equal(r.selected,false);for(const k of ['ref','sha256','width','height','byteSize'])assert.equal(r[k],null);}
 else {
  assert.equal(r[item.grouped?'media':item.kind==='PHOTO'?'photo':'voice'],null);
  for(const k of ['path','sha256','byteSize','dispatchOutcome'])assert.equal(response[k],null,'required terminal transfer '+k);
  assert.equal(response.dispatchState,'NOT_DISPATCHED');assert.equal(response.acquired,false);
  assert.equal(response.attemptId,item.attemptId,'original attempt identity is retained without producer authority');
 }
 for(const k of ['path','sha256','byteSize','dispatchOutcome','staged'])if(Object.hasOwn(response,k))assert.equal(response[k],null,k+' absent in terminal response');
 if(Object.hasOwn(response,'dispatchState'))assert.equal(response.dispatchState,'NOT_DISPATCHED');
 if(Object.hasOwn(response,'acquired'))assert.equal(response.acquired,false);
}
async function jobCount(){return f.value("SELECT count(*)::int value FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'");}
async function hold(owner,cid,key,active,revision){await f.auth(null,'service_role');return f.call('public.rpc_set_retention_hold',[owner,cid,key,active,revision]);}
async function addFact(item){
 const id=next();
 await f.auth(item.owner,'service_role');
 await f.db.query("INSERT INTO public.ai_structured_facts(id,account_id,conversation_id,fact_key,fact_value,status,source,scope,confidence,fact_schema_version,value_type,display_value) VALUES($1,$2,$3,'need.public_photo_paths',$4,'NEEDS_CONFIRMATION','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,'NEED_FACT_V2','TEXT_ARRAY','1 fotografija')",
  [id,item.owner,item.parent,JSON.stringify([item.objectPath])]);
 return id;
}
scenario(0,async()=>{
 assert.equal(f.before.functions,812);assert.equal(f.after.functions,827);assert.equal(f.after.relations,170);
 const acl=await f.value("SELECT jsonb_build_object('count',count(*),'owner',bool_and(pg_get_userbyid(p.proowner)='postgres'),'definer',bool_and(p.prosecdef),'closed',bool_and(NOT has_function_privilege('anon',p.oid,'EXECUTE') AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE') AND NOT has_function_privilege('service_role',p.oid,'EXECUTE'))) value FROM pg_proc p WHERE p.oid IN(SELECT to_regprocedure(x) FROM unnest($1::text[])x)",[review.newRoutines]);
 assert.deepEqual(acl,{count:15,owner:true,definer:true,closed:true});
 assert.match(await f.call('private.closure_source_digest_v5'),/^[a-f0-9]{64}$/);
 assert.equal(await f.call('private.retention_ai_source_ready'),true,'only exact temporary local admission');
 assert.equal(await f.value("SELECT count(*)::int value FROM pg_trigger WHERE NOT tgisinternal AND tgfoid='private.retention_upload_row_fence()'::regprocedure AND tgenabled='O'"),4);
 assert.equal(await f.value("SELECT count(*)::int value FROM pg_class WHERE relname IN('owned_media_unfinished_retention_idx','agreement_photo_unfinished_retention_idx','agreement_voice_unfinished_retention_idx','group_media_unfinished_retention_idx','retention_upload_retired_path_idx')"),5);
 await f.setContract({...CONTRACT,retentionSeconds:86399});assert.equal(await f.call('private.retention_upload_binding'),null);
 await f.setContract({...CONTRACT,scope:'READY_UNATTACHED'});assert.equal(await f.call('private.retention_upload_binding'),null);
 await f.setContract({...CONTRACT,extraPermission:true});assert.equal(await f.call('private.retention_upload_binding'),null);
 await f.setContract(CONTRACT);assert.ok(await f.call('private.retention_upload_binding'));
 const p=f.projections;
 assert.equal(p.retentionStatusDisabled.executionAdmitted,false);assert.equal(p.retentionStatusEnabled.executionAdmitted,true);
 assert.equal(p.retentionStatusEnabled.datasets.at(-1).retentionSeconds,86400);
 assert.equal(p.retentionStatusEnabled.datasets.at(-1).scope,'PROCESSING_STAGED_ONLY');
 assert.equal(p.retentionStatusEnabled.unsupportedDataClasses.includes('MEDIA_OBJECTS'),false);
 return {newPrivateFunctions:15,exactRowFences:4,indexes:5,negativeContracts:3,
  originalStatusRpc:true,permanentSourceAdmissionClaimed:false};
});
scenario(1,async()=>{
 const d=await f.domain(2),owner=d.workers[0],assets=[];
 for(const shape of SHAPES){
  const item=await f.upload(d,shape);assets.push(item);
  const before=await f.row(item),{job,result}=await f.retire(item);assert.equal(result.status,'SUCCEEDED');
  assert.equal(result.mediaRecordMinimized,true);assert.equal(result.storagePending,false);
  const after=await f.row(item);
  assert.equal(after.state,'FAILED');assert.equal(after.input_sha256,before.input_sha256);
  assert.equal(after.input_bytes,before.input_bytes);assert.equal(after.input_type,before.input_type);
  assert.equal(after.client_request_id,before.client_request_id);assert.equal(after.attempt_id,before.attempt_id);
  assert.equal(after[item.owned?'created_at':'admitted_at'],before[item.owned?'created_at':'admitted_at']);
  assert.equal(after.storage_path,null);assert.equal(after.dispatch_state,'NOT_DISPATCHED');
  const original=await f.projectionsFor(item,'MINIMIZED');assertFailed(item,original.read);assertFailed(item,original.claim);
  await f.reject(()=>f.producer(item,'CLAIM',{sha256:'e'.repeat(64)}),/IDEMPOTENCY_KEY_REUSED|MEDIA_COMMAND_CONFLICT/);
  const fresh=await f.producer(item,'CLAIM',{},next());assert.equal(fresh.acquired,true,'new key can start a new upload');
  assert.equal(receipt(item,fresh).state,'PROCESSING');
  assert.equal(await f.value("SELECT source_scope?'document' value FROM private.retention_jobs WHERE id=$1",[job.jobId]),false,'full upload copy removed from completed job');
 }
 assert.equal(await jobCount(),6);assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_storage_actions'),0);
 const own=await f.exportSnapshot(d,owner),peer=await f.exportSnapshot(d,d.requester);
 const ownJobs=own.datasets.ownRetentionJobs.filter(j=>j.dataset==='MEDIA_UPLOAD_UNFINISHED');
 assert.deepEqual(ownJobs.map(j=>j.mediaAssetId).sort(),assets.map(x=>x.assetId).sort());
 assert.equal(peer.datasets.ownRetentionJobs.some(j=>j.dataset==='MEDIA_UPLOAD_UNFINISHED'),false);
 for(const row of ownJobs){assert.equal(Object.hasOwn(row,'media_relation'),false);assert.equal(Object.hasOwn(row,'source_scope'),false);}
 f.projections.ownExports.push({accountId:owner,snapshot:own},{accountId:d.requester,snapshot:peer});
 return {minimizedForms:SHAPES,originalReadAndClaimPairs:6,freshKeysAccepted:6,actualOwnExportSnapshots:2,foreignJobsExcluded:true};
});
scenario(2,async()=>{
 const d=await f.domain(2);let actions=0;
 for(const shape of SHAPES){
  const item=await f.upload(d,shape,{state:'STAGED',objectPresent:true});
  const before=await f.row(item),{job,result}=await f.retire(item);assert.equal(result.status,'WAITING');assert.equal(result.code,'STORAGE_PENDING');
  assert.deepEqual(await f.row(item),before,'physical record preserved until positive absence');
  const raw=await f.projectionsFor(item,'STORAGE_PENDING');assertFailed(item,raw.read);assertFailed(item,raw.claim);
  for(const op of ['STAGE','DISPATCH','SETTLE'])await f.reject(()=>f.producer(item,op),/MEDIA_NOT_EDITABLE/);
  await f.auth(null,'service_role');
  const a=await f.storageAction(item);
  const dispatched=await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId]);
  assert.equal(dispatched.admitted,true);
  await f.reject(()=>f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']),/RETENTION_STORAGE_NOT_ABSENT/);
  await f.deleteStorageMetadata(a.bucket,a.objectPath);
  const verified=await f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']);
  assert.equal(verified.state,'VERIFIED');
  const retry=await f.claimFor(item);assert.notEqual(retry.attemptId,job.attemptId);
  const completed=await f.execute(retry);assert.equal(completed.status,'SUCCEEDED');assert.equal((await f.row(item)).state,'FAILED');
  assert.deepEqual(await f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']),verified,'verified receipt replay survives physical minimization');
  assert.equal((await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId])).admitted,false);
  await f.reject(()=>f.insertObject(item),/RETENTION_STORAGE_PATH_RETIRED|MEDIA_ASSET_IMMUTABLE/);
  await f.reject(()=>f.db.query('UPDATE '+item.relation+" SET state='PROCESSING' WHERE id=$1",[item.assetId]),/MEDIA_NOT_EDITABLE|MEDIA_ASSET_IMMUTABLE/);
  actions++;
 }
 return {storageForms:SHAPES,verifiedActions:actions,lateProducerRejections:18,unknownNeverAbsence:true,
  verifiedReplayStable:true,lateMetadataAndPhysicalRowResurrectionDenied:true};
});
scenario(3,async()=>{
 const d=await f.domain(2);const preserved=[];
 for(const shape of SHAPES){
  const younger=await f.upload(d,shape,{ageSeconds:86300}),ready=await f.upload(d,shape,{state:'READY',ageSeconds:200000});
  assert.equal((await f.candidate(younger)).due,false);assert.equal(await f.candidate(ready),null);
  preserved.push({item:younger,row:await f.row(younger)},{item:ready,row:await f.row(ready)});
 }
 for(const clock of ['infinity','-infinity']){
  const invalid=await f.upload(d,'PRIVATE_PHOTO',{admittedAt:clock});
  assert.equal(await f.candidate(invalid),null);preserved.push({item:invalid,row:await f.row(invalid)});
 }
 assert.equal((await f.claim(d.workers[0])).kind,'NONE');assert.equal(await jobCount(),0);
 const due=await f.upload(d,'TASK',{ageSeconds:86405}),candidate=await f.candidate(due);
 assert.equal(candidate.due,true);
 assert.equal(new Date(candidate.dueAt)-new Date(candidate.admittedAt),86400000);
 assert.equal((await f.retire(due)).result.status,'SUCCEEDED');
 for(const saved of preserved)assert.deepEqual(await f.row(saved.item),saved.row);
 return {youngerPreserved:6,readyFormsPreserved:6,nonfiniteClocksRetained:2,canonicalPeriodSeconds:86400};
});
scenario(4,async()=>{
 const d=await f.solo(),owner=d.workers[0],task=await f.upload(d,'TASK'),avatar=await f.upload(d,'AVATAR');
 const originalTask=await f.row(task);
 const scopedHold=await hold(owner,task.parent,'upload-task-hold',true,0);
 assert.equal(scopedHold.active,true);assert.equal(scopedHold.revision,1);
 assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(task)]),'HELD');
 assert.equal((await f.retire(avatar)).result.status,'SUCCEEDED','unrelated TASK hold does not retain AVATAR');
 const accountHold=await hold(owner,null,'upload-account-hold',true,0);
 assert.equal(accountHold.active,true);assert.equal(accountHold.revision,1);assert.equal((await f.claim(owner)).kind,'NONE');
 const accountReleased=await hold(owner,null,'upload-account-hold',false,1);
 const scopedReleased=await hold(owner,task.parent,'upload-task-hold',false,1);
 for(const released of [accountReleased,scopedReleased]){assert.equal(released.active,false);assert.equal(released.revision,2);}
 // The actual hold trigger captured two independently immutable evidence refs.
 // Releasing a hold does not erase those source receipts or authorize their asset.
 const captured=await f.value("SELECT coalesce(jsonb_agg(jsonb_build_object('sourceId',source_id,'sourceVersion',source_version) ORDER BY source_id),'[]'::jsonb) value FROM private.media_evidence_refs_v5 WHERE account_id=$1 AND asset_id=$2 AND source_kind='RETENTION_HOLD'",[owner,task.assetId]);
 assert.deepEqual(captured,[scopedHold.holdId,accountHold.holdId].sort().map(sourceId=>({sourceId,sourceVersion:1})));
 assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_holds WHERE account_id=$1 AND active',[owner]),0);
 assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(task)]),'HELD');
 assert.equal((await f.claim(owner)).kind,'NONE');assert.deepEqual(await f.row(task),originalTask);
 // A new admitted upload in the same released conversation has no captured
 // evidence; the exact old row remains protected while its scope works again.
 const releasedTask=await f.upload(d,'TASK',{conversationId:task.parent});
 assert.equal(await f.value('SELECT count(*)::int value FROM private.media_evidence_refs_v5 WHERE asset_id=$1',[releasedTask.assetId]),0);
 assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(releasedTask)]),null);
 assert.equal((await f.retire(releasedTask)).result.status,'SUCCEEDED');
 assert.deepEqual(await f.row(task),originalTask);
 const evidence=await f.upload(d,'TASK',{state:'STAGED'});
 await f.db.query("INSERT INTO private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) VALUES($1,$2,'SUPPORT_CASE',$3,1)",[evidence.assetId,owner,next()]);
 assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(evidence)]),'HELD');
 assert.equal((await f.claim(owner)).kind,'NONE');
 const shared=await f.upload(d,'TASK',{state:'STAGED'}),fact=await addFact(shared);
 assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(shared)]),'SHARED_REFERENCE');
 assert.equal((await f.claim(owner)).kind,'NONE');
 await f.db.query('DELETE FROM public.ai_structured_facts WHERE id=$1',[fact]);
 const j=await f.retire(shared);assert.equal(j.result.status,'WAITING');
 await f.reject(()=>addFact(shared),/RETENTION_STORAGE_PATH_RETIRED/);
 await f.verifyStorage(shared);const retry=await f.claimFor(shared);assert.equal((await f.execute(retry)).status,'SUCCEEDED');
 assert.equal((await f.row(evidence)).state,'STAGED');
 return {accountHold:true,preciseConversationHold:true,unrelatedUploadContinued:true,
  releasedHoldEvidenceRefs:captured.length,originalHeldTaskPreserved:true,releasedConversationAcceptsIndependentUpload:true,
  evidencePreserved:true,sharedFactPreserved:true,lateSharedReferenceDenied:true,alreadyAbsentPathStillVerified:true};
});
scenario(5,async()=>{
 const d=await f.solo(),item=await f.upload(d,'AVATAR',{state:'STAGED',objectPresent:true});
 assert.equal(await f.producer(item,'SETTLE'),true,'real earlier SETTLED/STORED state');
 const job=await f.claimFor(item);
 await f.setContract({...CONTRACT,retentionSeconds:86399});
 const blocked=await f.execute(job);assert.equal(blocked.status,'BLOCKED');assert.equal(blocked.code,'POLICY_CHANGED');
 assertFailed(item,await f.producer(item,'READ'));
 await f.reject(()=>f.producer(item,'SETTLE'),/MEDIA_NOT_EDITABLE/,'same settled outcome cannot bypass retired admission');
 await f.setContract(CONTRACT);
 const retry=await f.again(job,item.owner);assert.notEqual(retry.attemptId,job.attemptId);
 assert.equal(await f.value('SELECT result IS NULL value FROM private.retention_jobs WHERE id=$1',[retry.jobId]),true);
 const waiting=await f.execute(retry);assert.equal(waiting.status,'WAITING');
 await f.reject(()=>f.execute(job),/RETENTION_ATTEMPT_STALE/);
 await f.auth(null,'service_role');
 const a=await f.storageAction(item);
 assert.equal((await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId])).admitted,true);
 await f.reject(()=>f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'UNKNOWN']),/RETENTION_EVIDENCE_INVALID/);
 await f.reject(()=>f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']),/RETENTION_STORAGE_NOT_ABSENT/);
 await f.db.query("UPDATE private.retention_storage_actions SET dispatched_at=clock_timestamp()-interval '16 minutes' WHERE id=$1",[a.actionId]);
 const recovered=await f.call('public.rpc_claim_retention_storage_action_service');
 assert.equal(recovered.actionId,a.actionId);assert.notEqual(recovered.attemptId,a.attemptId);assert.equal(recovered.state,'PENDING');
 await f.reject(()=>f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,a.attemptId,'STORAGE_OBJECT_ABSENT']),/RETENTION_ATTEMPT_STALE/);
 assert.equal((await f.call('public.rpc_dispatch_retention_storage_action_service',[a.jobId,a.actionId,recovered.attemptId])).admitted,true);
 await f.deleteStorageMetadata(a.bucket,a.objectPath);
 assert.equal((await f.call('public.rpc_complete_retention_storage_action_service',[a.jobId,a.actionId,recovered.attemptId,'STORAGE_OBJECT_ABSENT'])).state,'VERIFIED');
 const final=await f.claimFor(item);assert.equal((await f.execute(final)).status,'SUCCEEDED');
 assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_storage_actions WHERE job_id=$1',[job.jobId]),1);
 return {policyBlockRetried:true,retiredViewSurvivesPolicyChange:true,alreadySettledLateProducerDenied:true,
  staleJobAndStorageAttemptsDenied:true,unknownOutcomeRecoveredWithNewAttempt:true,oneExactStorageAction:true};
});
scenario(6,async()=>{
 const d=await f.solo(),first=await f.upload(d,'TASK'),ids=Array.from({length:100},next);
 await f.db.query("INSERT INTO private.owned_media_assets SELECT (jsonb_populate_record(NULL::private.owned_media_assets,to_jsonb(t)||jsonb_build_object('id',v,'client_request_id',v,'attempt_id',v,'created_at',t.created_at-interval '1 second'))).* FROM private.owned_media_assets t CROSS JOIN unnest($2::uuid[])v WHERE t.id=$1::uuid",[first.assetId,ids]);
 const protectedIds=[first.assetId,...ids];
 await f.db.query("INSERT INTO private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) SELECT v,$1::uuid,'SUPPORT_CASE',$2::uuid,1 FROM unnest($3::uuid[])v",[first.owner,next(),protectedIds]);
 const free=await f.upload(d,'TASK',{conversationId:first.parent});
 const j=await f.claimFor(free);assert.equal((await f.execute(j)).status,'SUCCEEDED');
 assert.equal(await f.value("SELECT count(*)::int value FROM private.owned_media_assets WHERE id=ANY($1::uuid[]) AND state='PROCESSING'",[protectedIds]),101);
 assert.equal(await jobCount(),1);
 return {protectedPrefix:101,independentLaterUploadMinimized:true,noPreLockBatchStarvation:true};
});
scenario(7,async()=>{
 const d=await f.solo(),item=await f.upload(d,'AVATAR',{state:'STAGED',objectPresent:true});
 await f.producer(item,'SETTLE');
 const retired=await f.retire(item);assert.equal(retired.result.status,'WAITING');
 let blockers=await f.call('private.closure_blockers_v5',[item.owner]);
 assert.ok(blockers.includes('PENDING_WORKFLOW'));assert.equal(blockers.includes('STORAGE_PRODUCER_UNSETTLED'),false);
 await f.actor(d,item.owner);
 const prepared=await f.call('public.rpc_prepare_account_closure',[item.owner,0,next()]);
 assert.equal(prepared.state,'BLOCKED');
 await f.auth(null,'service_role');await f.verifyStorage(item);
 const retry=await f.claimFor(item);assert.equal((await f.execute(retry)).status,'SUCCEEDED');
 blockers=await f.call('private.closure_blockers_v5',[item.owner]);assert.equal(blockers.includes('PENDING_WORKFLOW'),false);
 await f.actor(d,item.owner);
 await f.call('public.rpc_prepare_account_closure',[item.owner,prepared.revision,next()]);
 const reviewed=await f.call('public.rpc_review_account_closure_execution',[item.owner]);
 assert.equal(reviewed.ready,true,'closure can resume through its real review once exact pending work completes');
 return {actualClosurePreparationBlocked:true,settledProducerNotTheBlocker:true,verifiedUploadUnblocksClosureReview:true};
});
scenario(8,async()=>{
 const d=await f.domain(2),items=[await f.upload(d,'PRIVATE_PHOTO',{state:'STAGED'}),await f.upload(d,'GROUP_VOICE',{state:'STAGED'})];
 await f.complete(d,0);await f.complete(d,1);
 const closed=await f.closeExisting(d,d.requester,async()=>{
  assert.equal((await f.claim(d.workers[0])).kind,'NONE');
  for(const item of items)assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(item)]),'SOURCE_CHANGED');
 });
 assert.equal(closed.state,'CLOSED');
 const reads=[],jobs=[];
 // New eligible uploads precede delayed retries. Retire both exact subjects
 // through the real owner before verifying either asynchronous Storage action.
 for(const item of items){
  const retired=await f.retire(item);assert.equal(retired.result.status,'WAITING');jobs.push(retired.job);
  const read=await f.producer(item,'READ');assertFailed(item,read);
  await f.reject(()=>f.producer(item,'CLAIM'),/MEDIA_NOT_EDITABLE|GROUP_READ_ONLY|ACCOUNT_CLOSING/);
  reads.push({shape:item.shape,accountId:item.owner,read});
 }
 for(const [index,item] of items.entries()){
  await f.auth(null,'service_role');await f.verifyStorage(item);
  const j=await f.claimFor(item);assert.equal(j.jobId,jobs[index].jobId,'resume the same exact asset job');
  assert.equal((await f.execute(j)).status,'SUCCEEDED');
 }
 return {actualPeerClosureFinalized:true,persistedActivePeerProtected:true,closedPeerDoesNotRetainOtherOwner:true,
  bothSubjectsRetiredBeforeRecovery:true,exactExistingJobsResumed:true,
  terminalParentWritingGuardsPreserved:true,terminalReads:reads};
});
scenario(9,async()=>{
 // Agreement owns an older queued path first: unfinished admission must wait.
 const a=await f.domain(),old=await f.upload(a,'PRIVATE_PHOTO',{state:'STAGED'});await f.complete(a);
 let agreementJob=await f.base.claim(old.owner);assert.equal(agreementJob.kind,'CLAIMED');
 assert.equal((await f.base.execute(agreementJob)).code,'STORAGE_PENDING');
 assert.equal((await f.claim(old.owner)).kind,'NONE');
 assert.equal(await f.call('private.retention_upload_blocker',[await f.candidate(old)]),'PRODUCER_UNSETTLED');
 assert.equal((await f.drainStorage()).length,1);
 agreementJob=await f.base.claim(old.owner);assert.equal((await f.base.execute(agreementJob)).status,'SUCCEEDED');
 assert.equal(await f.row(old),null);assert.equal(await jobCount(),0);

 // Unfinished owns first: Agreement may redact its other rows, but cannot
 // enqueue a second action or delete this row before exact minimization.
 const b=await f.domain(),pending=await f.upload(b,'PRIVATE_PHOTO',{state:'STAGED'});await f.complete(b);
 const uploadJob=await f.retire(pending);assert.equal(uploadJob.result.code,'STORAGE_PENDING');
 let other=await f.base.claim(pending.owner);assert.equal(other.kind,'CLAIMED');
 const deferred=await f.base.execute(other);assert.equal(deferred.code,'PRODUCER_UNSETTLED');assert.equal(deferred.deletedMediaRecords,0);
 assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_storage_actions WHERE job_id=$1',[other.jobId]),0);
 assert.equal((await f.row(pending)).state,'STAGED');
 await f.verifyStorage(pending);
 const retry=await f.claimFor(pending);assert.equal((await f.execute(retry)).status,'SUCCEEDED');
 other=await f.base.again(other,pending.owner);assert.equal((await f.base.execute(other)).status,'SUCCEEDED');
 assert.equal(await f.row(pending),null);
 assert.equal(await f.value('SELECT status value FROM private.retention_jobs WHERE id=$1',[uploadJob.job.jobId]),'SUCCEEDED');
 assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_storage_actions WHERE asset_id=$1',[pending.assetId]),1);

 // Exercise the exact existing Need blocker with a real leased Need job.
 const n=await f.solo(),task=await f.upload(n,'TASK',{state:'STAGED'}),need=next();
 await f.call('pg_temp.o10_need',[need,task.owner]);
 await f.db.query('UPDATE public.ai_conversations SET bound_need_id=$2 WHERE id=$1',[task.parent,need]);
 const historical=await f.value("SELECT (clock_timestamp()-interval '31 days')::text value");
 await f.call('pg_temp.o10_terminal',[need,historical]);
 assert.equal((await f.retire(task)).result.code,'STORAGE_PENDING');
 await f.auth(task.owner,'service_role');
 const needJob=await f.call('private.claim_need_retention_job',[task.owner]);assert.equal(needJob.kind,'CLAIMED');
 assert.equal(await f.value("SELECT private.retention_need_row_blocker(j,'private.owned_media_assets',(SELECT to_jsonb(m) FROM private.owned_media_assets m WHERE id=$2)) value FROM private.retention_jobs j WHERE id=$1",[needJob.jobId,task.assetId]),'PRODUCER_UNSETTLED');
 return {existingAgreementOwnerWins:true,unfinishedOwnerWins:true,oneActionPerExactAsset:true,
  subsequentAuthorizedAgreementDeletionAllowed:true,noOrphanedPendingJob:true,realNeedScopeBlocker:true};
});
