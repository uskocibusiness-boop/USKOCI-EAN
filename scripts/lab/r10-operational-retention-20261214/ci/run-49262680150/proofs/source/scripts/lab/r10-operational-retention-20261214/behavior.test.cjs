'use strict';
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {prepare,CONTRACTS,RELATIONS,DAY,next}=require('./fixture.cjs');
const review=JSON.parse(fs.readFileSync(path.join(__dirname,'review-input.json'),'utf8'));
const names=[
 'exact approved subtype bindings, private ACL and original disabled enabled partial V7 status',
 'server-created thirty-day events expire while real Need and export recovery receipts survive',
 'pending export actions, account holds and active closure preserve their exact technical logs',
 'real terminal push transport is minimized without altering in-app content or allowing a normal resend',
 'expired message single-target receipt keeps its original hash and returns only a terminal replay',
 'real WORKER opportunity producer passes the corrected CHECK while target device deadline and replay fences remain',
 'ninety-day block access history expires without losing current block state command replay or live safety evidence',
 'ninety-day operator access alone may leave immutable history while grants cases and concrete holds remain',
 'a protected old prefix cannot hide a later independent due event and deletion is idempotent',
];
const proof={schemaVersion:1,status:'FAILED_OR_INCOMPLETE',sourceSha:process.env.GITHUB_SHA||'LOCAL_UNCOMMITTED',
 preimage:review.preimage,engine:'PGlite PostgreSQL 18',nativeExecuted:false,hostedCalls:0,noHostedCalls:true,
 censusScope:{schemas:['public','private','rls_private'],relationKinds:['r','p','v','m','S','f'],routineKind:'APPLICATION_ROUTINES_INCLUDING_ONE_PROCEDURE'},
 seams:[
  'Existing qualified797 plus unchanged reviewed812 and reviewed827/844 are loaded by their canonical fixtures',
  'Actual export request/cancel, notification emission/admission/claim, block commands and support operator reads execute',
  'Historical fixture clocks are explicit inserts or permitted updates; immutable support rows are inserted from the real server-produced shape, never updated with a bypass',
  'Synthetic provider FATAL and export artifact state fixtures are relational evidence only; no provider request, HTTP request, Storage deletion or physical-byte claim',
  'Exact temporary source seal and synthetic subordinate policy bindings are rolled back with every new catalog object',
 ],cases:[],clientProjections:{},finalSourceReady:null};
let f;
before(async()=>{
 try{
  if(process.env.USKOCI_AGREEMENT_NATIVE_DB_DESCRIPTOR){
   const {prepareWithDatabase}=require('../r10-agreement-content-20261214/native-db.cjs');
   assert.equal(typeof prepareWithDatabase,'function','reviewed native fixture adapter must explicitly support the shared prepare contract');
   f=await prepareWithDatabase(prepare,native=>{proof.nativeExecuted=true;proof.nativeDatabase=native;proof.engine=native.engine;});
  }else f=await prepare();
  proof.before=f.before;proof.after=f.after;proof.clientProjections=f.projections;
 }catch(e){proof.setupError={code:e.code||e.name,message:String(e.message).slice(0,700)};throw e;}
});
after(async()=>{
 let restored=false;
 try{if(f){Object.assign(proof,await f.restore());restored=true;}}
 finally{
  if(f)await f.db.close();
  proof.status=restored&&proof.cases.length===names.length&&proof.cases.every(c=>c.status==='PASS')?'PASS':'FAILED_OR_INCOMPLETE';
  if(process.env.USKOCI_OPERATIONAL_RETENTION_PROOF){
   fs.mkdirSync(path.dirname(process.env.USKOCI_OPERATIONAL_RETENTION_PROOF),{recursive:true});
   fs.writeFileSync(process.env.USKOCI_OPERATIONAL_RETENTION_PROOF,JSON.stringify(proof,null,2)+'\n');
  }
 }
});
function scenario(index,run){
 test(names[index],async()=>{
  await f.db.exec('SAVEPOINT operational_behavior_case');
  try{const observed=await run();proof.cases.push({name:names[index],status:'PASS',...observed});}
  catch(e){proof.cases.push({name:names[index],status:'FAILED',code:e.code||e.name,message:String(e.message).slice(0,700)});throw e;}
  finally{await f.db.exec('ROLLBACK TO SAVEPOINT operational_behavior_case;RELEASE SAVEPOINT operational_behavior_case');}
 });
}
scenario(0,async()=>{
 const statuses=f.projections;
 assert.equal(statuses.retentionStatusDisabled.datasets.length,9);assert.ok(statuses.retentionStatusDisabled.datasets.every(d=>!d.ready));
 assert.ok(statuses.retentionStatusEnabled.datasets.every(d=>d.ready));assert.equal(statuses.partialBindingStatus.datasets.filter(d=>!d.ready).length,1);
 const acl=await f.value("SELECT bool_and(pg_get_userbyid(p.proowner)='postgres' AND NOT has_function_privilege('anon',p.oid,'EXECUTE') AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE') AND NOT has_function_privilege('service_role',p.oid,'EXECUTE') AND has_function_privilege('postgres',p.oid,'EXECUTE')) value FROM unnest($1::text[])s(signature) JOIN pg_proc p ON p.oid=to_regprocedure(s.signature)",[review.newRoutines]);
 assert.equal(acl,true);
 await f.db.exec('SET LOCAL ROLE authenticated');
 try{await f.expectError(()=>f.call('private.retention_operational_maintenance',[1]),'42501',/permission denied/);}
 finally{await f.db.exec('RESET ROLE');}
 const log=await f.audit(null,'RETENTION_LEGAL_CONSENT_DELETED','SYSTEM',null,null,31*DAY,{dataset:'LEGAL_CONSENT_CLOSED',deletedAcceptances:1});
 assert.ok(await f.candidate(RELATIONS[0],log));
 await f.sourceOff();assert.equal(await f.apply(RELATIONS[0],log),false);assert.ok(await f.row(RELATIONS[0],log));
 await f.sourceOn();
 for(const [key,contract]of Object.entries(CONTRACTS)){
  for(const bad of [{...contract,retentionSeconds:contract.retentionSeconds+1},{...contract,scope:'ALL_ROWS'},{...contract,action:'DELETE_ALL'},{...contract,unreviewed:true}]){
   await f.setContract(key,bad);assert.equal(await f.call('private.retention_operational_binding',[contract.dataset]),null);
  }
  await f.setContract(key,contract);assert.ok(await f.call('private.retention_operational_binding',[contract.dataset]));
 }
 await f.setContract('technicalLogs',{...CONTRACTS.technicalLogs,retentionSeconds:2592001});
 assert.equal(await f.apply(RELATIONS[0],log),false);assert.ok(await f.row(RELATIONS[0],log));
 await f.setContract('technicalLogs',CONTRACTS.technicalLogs);assert.equal(await f.apply(RELATIONS[0],log),true);
 return {originalStatusVersions:['R10_RETENTION_V7'],originalDatasetCount:9,oneBadAdapterOnlyOneNotReady:true,
  privateHelpers:review.newRoutines.length,malformedSubtypesRejected:12,closedSourcePreservedRow:true,changedPeriodPreservedRow:true};
});
scenario(1,async()=>{
 const d=await f.domain(),request=await f.exportRequest(d);
 const receiptBefore=await f.value('SELECT to_jsonb(t) value FROM public.data_export_requests t WHERE id=$1',[request.id]);
 const draft=next();await f.actor(d,d.requester);
 await f.db.query("INSERT INTO public.needs(id,requester_account_id,requester_profile_id,title,description,category,required_slots,schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode) SELECT $1,requester_account_id,requester_profile_id,'Operational recovery draft','Synthetic removable draft',category,1,'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE' FROM public.needs WHERE id=$2",[draft,d.need]);
 await f.call('public.rpc_delete_draft_need',[draft,1]);
 const recovery=await f.value("SELECT id::text value FROM private.marketplace_audit_log WHERE event_type='NEED_DRAFT_DELETED' AND actor_user_id=$1 AND entity_id=$2 ORDER BY id DESC LIMIT 1",[d.requester,draft]);
 assert.match(recovery,/^[1-9][0-9]*$/);await f.age(RELATIONS[0],recovery,91*DAY);
 const before=await f.call('public.rpc_get_need_lifecycle_receipt',[draft,1,'DELETE_DRAFT']);assert.equal(before.state,'CONFIRMED');assert.equal(before.receipt.deleted,true);
 const future=await f.audit(d.requester,'DATA_EXPORT_CANCELLED','SYSTEM',request.id,null,-60);
 const younger=await f.audit(d.requester,'DATA_EXPORT_CANCELLED','SYSTEM',request.id,null,30*DAY-60);
 assert.equal(await f.candidate(RELATIONS[0],future),null);assert.equal(await f.candidate(RELATIONS[0],younger),null);
 const boundary=await f.audit(d.requester,'DATA_EXPORT_CANCELLED','SYSTEM',request.id,null,30*DAY);
 assert.ok(await f.candidate(RELATIONS[0],boundary));
 assert.equal(await f.value("SELECT (private.retention_operational_candidate('private.marketplace_audit_log',to_jsonb(t))->>'dueAt')::timestamptz=created_at+interval '2592000 seconds' value FROM private.marketplace_audit_log t WHERE id=$1::bigint",[boundary]),true);
 for(const log of [...request.logs.map(x=>x.id),boundary])assert.equal(await f.apply(RELATIONS[0],log),true);
 assert.equal(await f.apply(RELATIONS[0],recovery),false);assert.ok(await f.row(RELATIONS[0],recovery));
 await f.actor(d,d.requester);
 assert.deepEqual(await f.call('public.rpc_get_need_lifecycle_receipt',[draft,1,'DELETE_DRAFT']),before);
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM public.data_export_requests t WHERE id=$1',[request.id]),receiptBefore);
 const replay=await f.call('public.rpc_request_data_export',[request.requestKey]);assert.equal(replay.receiptId,request.id);assert.equal(replay.idempotentReplay,true);
 return {technicalRowsDeleted:request.logs.length+1,exactCreatedAtPlusSeconds:true,futureAndUnderThirtyDaysPreserved:true,
  actualNeedDeleteReceiptPreserved:true,actualExportCommandReplayPreserved:true,noBusinessReceiptDelete:true};
});
scenario(2,async()=>{
 const d=await f.domain(),request=await f.exportRequest(d,{cancel:false}),log=request.logs[0].id;
 assert.equal(await f.candidate(RELATIONS[0],log),null);assert.equal(await f.apply(RELATIONS[0],log),false);
 await f.actor(d,d.requester);await f.call('public.rpc_cancel_data_export',[request.id]);
 const aid=await f.artifact(request.id,d.requester);assert.equal(await f.candidate(RELATIONS[0],log),null);
 await f.db.query("UPDATE private.data_export_artifacts SET cleanup_deleted=true,download_grant_id=$2,download_grant_expires_at=clock_timestamp()+interval '1 hour' WHERE id=$1",[aid,next()]);
 assert.equal(await f.candidate(RELATIONS[0],log),null);
 await f.db.query("UPDATE private.data_export_artifacts SET download_grant_id=NULL,download_grant_expires_at=NULL,cleanup_lease_until=clock_timestamp()+interval '1 hour' WHERE id=$1",[aid]);
 assert.equal(await f.candidate(RELATIONS[0],log),null);
 await f.db.query('UPDATE private.data_export_artifacts SET cleanup_lease_until=NULL WHERE id=$1',[aid]);
 const artifactBefore=await f.value('SELECT to_jsonb(t) value FROM private.data_export_artifacts t WHERE id=$1',[aid]);
 const holdKey='operational:'+next();await f.auth(null,'service_role');
 await f.call('public.rpc_set_retention_hold',[d.requester,null,holdKey,true,0]);
 assert.equal(await f.candidate(RELATIONS[0],log),null);assert.equal(await f.apply(RELATIONS[0],log),false);
 await f.call('public.rpc_set_retention_hold',[d.requester,null,holdKey,false,1]);assert.equal(await f.apply(RELATIONS[0],log),true);
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM private.data_export_artifacts t WHERE id=$1',[aid]),artifactBefore);
 const closing=await f.domain();await f.complete(closing);
 const r2=await f.exportRequest(closing),l2=r2.logs[0].id;assert.ok(await f.candidate(RELATIONS[0],l2));
 await f.startClosure(closing,closing.requester);
 assert.equal(await f.candidate(RELATIONS[0],l2),null);assert.equal(await f.apply(RELATIONS[0],l2),false);assert.ok(await f.row(RELATIONS[0],l2));
 return {pendingRequestProtected:true,unresolvedArtifactProtected:true,liveDownloadGrantProtected:true,liveCleanupLeaseProtected:true,
  exactOwnerHoldProtected:true,releaseRestoresEligibility:true,artifactNeverDeleted:true,activeClosureProtected:true};
});
scenario(3,async()=>{
 const d=await f.domain(),context=await f.pushContext(d);
 await f.auth(null,'service_role');
 const claim=await f.call('public.rpc_claim_push_transport',['SEND']);assert.equal(claim.kind,'SEND');
 const attempt=await f.row('public.notification_push_attempts',claim.attemptId);assert.equal(attempt.delivery_id,context.delivery);
 await f.age('public.notification_push_attempts',claim.attemptId,31*DAY);
 await f.age('public.notification_deliveries',context.delivery,31*DAY);await f.age('public.notification_deliveries',context.inApp,31*DAY);
 assert.equal(await f.candidate('public.notification_push_attempts',claim.attemptId),null);
 assert.equal(await f.candidate('public.notification_deliveries',context.delivery),null);
 assert.equal((await f.call('public.rpc_begin_push_send',[claim.attemptId,claim.leaseId])).kind,'SEND');
 await f.call('public.rpc_complete_push_transport',[claim.attemptId,claim.leaseId,'FATAL',null]);
 assert.equal((await f.row('public.notification_push_attempts',claim.attemptId)).transport_state,'FINAL');
 const parent=await f.row('public.notification_deliveries',context.delivery),inApp=await f.row('public.notification_deliveries',context.inApp);
 const event=await f.value('SELECT to_jsonb(t) value FROM public.user_activity_events t WHERE id=$1',[context.event]);
 assert.ok(parent.push_started_at);assert.ok(parent.title.length>0&&parent.body.length>0);
 assert.equal(await f.apply('public.notification_push_attempts',claim.attemptId),true);
 assert.equal(await f.apply('public.notification_deliveries',context.delivery),true);
 const minimized=await f.row('public.notification_deliveries',context.delivery);assert.equal(minimized.title,'');assert.equal(minimized.body,'');
 for(const key of ['id','event_id','dedupe_key','push_started_at','recipient_user_id','recipient_role','state'])assert.deepEqual(minimized[key],parent[key]);
 assert.deepEqual(await f.row('public.notification_deliveries',context.inApp),inApp);
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM public.user_activity_events t WHERE id=$1',[context.event]),event);
 assert.equal(await f.apply('public.notification_deliveries',context.inApp),false);
 await f.call('public.rpc_claim_push_transport',['SEND']);
 assert.equal(await f.value('SELECT count(*)::int value FROM public.notification_push_attempts WHERE delivery_id=$1',[context.delivery]),0);
 return {actualClaimBeginCompleteExecuted:true,providerResultFixture:'FATAL_NO_PROVIDER_REQUEST',pendingTransportProtected:true,
  terminalAttemptDeleted:true,privateTechnicalTextRemoved:true,inAppAndEventUnchanged:true,parentReplayFencePreserved:true,noNormalResend:true};
});
scenario(4,async()=>{
 const context=await f.pushContext(await f.domain()),shot=await f.retireHistorical(await f.admit(context));
 assert.equal(await f.apply('public.notification_push_attempts',shot.id),true);
 const minimal=await f.row('public.notification_push_attempts',shot.id);
 assert.deepEqual(minimal.single_target_admission,{schema:'PUSH_SINGLE_TARGET_RETIRED_V1',authorizationId:shot.authorization,inputSha256:shot.inputSha256});
 assert.equal(minimal.id,shot.id);assert.equal(minimal.delivery_id,shot.delivery);assert.equal(minimal.single_target_authorization_id,shot.authorization);
 assert.equal(minimal.transport_state,'SUPPRESSED');assert.ok(minimal.single_target_claimed_at);
 for(const key of ['device_id','device_revision','provider_ticket_id','error_code','lease_id','lease_until','next_attempt_at','last_claimed_at'])assert.equal(minimal[key],null);
 assert.deepEqual(await f.call(shot.name,shot.args),{kind:'EXISTING',admissionId:shot.id,state:'SUPPRESSED'});
 const changed=[...shot.args];changed[6]=next();
 await f.expectError(()=>f.call(shot.name,changed),'PT409','PUSH_ADMISSION_CONFLICT');
 await f.auth(null,'service_role');assert.notEqual((await f.call('public.rpc_claim_push_single_target',[shot.id])).kind,'SEND');
 await f.call('public.rpc_claim_push_transport',['SEND']);
 assert.equal(await f.value('SELECT count(*)::int value FROM public.notification_push_attempts WHERE delivery_id=$1',[shot.delivery]),1);
 assert.equal(await f.apply('public.notification_push_attempts',shot.id),false);
 const repeat=await f.sweep();
 assert.deepEqual(repeat.relations['public.notification_push_attempts'],{mutatedRows:0,deferred:0});
 assert.deepEqual(await f.row('public.notification_push_attempts',shot.id),minimal,'completed one-shot receipt is never rescanned as deferred');
 await f.expectError(()=>f.db.query("INSERT INTO public.notification_push_attempts SELECT (jsonb_populate_record(NULL::public.notification_push_attempts,to_jsonb(t)||jsonb_build_object('id',$2::uuid,'attempt_no',2))).* FROM public.notification_push_attempts t WHERE id=$1",[shot.id,next()]),'23505',/push_single_target_authorization_v1/);
 return {originalProducer:'private.admit_push_single_target_v1',originalAdmissionSha256:shot.inputSha256,
  authorizationAndTerminalReceiptPreserved:true,personalTransportFieldsRemoved:true,exactOldRetryTerminal:true,changedInputRejected:true,
  uniqueAuthorizationStillEnforced:true,singleTargetAndNormalClaimCannotResend:true,idempotentMinimization:true,repeatMaintenanceDeferred:0};
});
scenario(5,async()=>{
 const context=await f.pushContext(await f.domain(),{opportunity:true}),name='private.admit_push_opportunity_single_target_v1';
 const args=f.admissionArgs(context,next(),next());
 const badDevice=[...args];badDevice[6]=Number(context.device.revision)+1;
 await f.expectError(()=>f.call(name,badDevice),'PT409','PUSH_DEVICE_CHANGED');
 const badSession=[...args];badSession[7]=next();
 await f.expectError(()=>f.call(name,badSession),'PT409','PUSH_DEVICE_CHANGED');
 await f.expectError(async()=>{
  await f.db.query('UPDATE public.opportunity_deliveries SET need_revision=2 WHERE need_id=$1 AND worker_account_id=$2',[context.d.need,context.account]);
  await f.call(name,args);
 },'PT409','PUSH_TARGET_UNAVAILABLE');
 const expired=[...args];expired[8]='2020-01-01T00:00:00Z';expired[9]='2020-01-01T01:00:00Z';
 await f.expectError(()=>f.call(name,expired),'22023','INVALID_PUSH_ADMISSION');
 const long=[...args],dates=await f.value("SELECT jsonb_build_object('a',clock_timestamp()+interval '2 days','b',clock_timestamp()+interval '2 days 1 hour') value");
 long[8]=dates.a;long[9]=dates.b;await f.expectError(()=>f.call(name,long),'22023','INVALID_PUSH_ADMISSION');
 const admitted=await f.admit(context),initial=await f.row('public.notification_push_attempts',admitted.id);
 assert.equal(initial.single_target_admission.eventType,'OPPORTUNITY_AVAILABLE');assert.equal(initial.single_target_admission.recipientRole,'WORKER');
 await f.expectError(()=>f.db.query("UPDATE public.notification_push_attempts SET single_target_admission=jsonb_set(single_target_admission,'{recipientRole}','\"REQUESTER\"'::jsonb) WHERE id=$1",[admitted.id]),'23514',/push_single_target_shape_v1/);
 await f.expectError(()=>f.db.query("UPDATE public.notification_push_attempts SET single_target_admission=jsonb_set(single_target_admission,'{eventType}','\"RESPONSE_RECEIVED\"'::jsonb) WHERE id=$1",[admitted.id]),'23514',/push_single_target_shape_v1/);
 const shot=await f.retireHistorical(admitted);assert.equal(await f.apply('public.notification_push_attempts',shot.id),true);
 assert.deepEqual(await f.call(name,shot.args),{kind:'EXISTING',admissionId:shot.id,state:'SUPPRESSED'});
 const another=[...shot.args];another[0]=next();another[1]=next();
 await f.expectError(()=>f.call(name,another),'22023','INVALID_PUSH_ADMISSION');
 const altered=[...shot.args];altered[7]=next();
 await f.expectError(()=>f.call(name,altered),'PT409','PUSH_ADMISSION_CONFLICT');
 await f.auth(null,'service_role');assert.notEqual((await f.call('public.rpc_claim_push_single_target',[shot.id])).kind,'SEND');
 return {actualOpportunityProducerAdmittedByCheck:true,scope:'OPPORTUNITY_AVAILABLE_WORKER_ONLY',deviceRevisionFence:true,sessionFence:true,
  exactNeedRevisionFence:true,newExpiredOrOver24hRefused:true,requesterRoleAndUnknownSubtypeRefused:true,
  expiredOriginalInputReturnsTerminalReceipt:true,modifiedOldInputRejected:true,noNewSendPermission:true};
});
scenario(6,async()=>{
 const d=await f.domain(),command=next();await f.actor(d,d.requester);
 const blocked=await f.call('public.rpc_set_account_block',[d.workers[0],true,0,command]);
 const log=await f.value("SELECT id::text value FROM private.marketplace_audit_log WHERE actor_user_id=$1 AND event_type='ACCOUNT_BLOCKED' AND entity_id=$2 ORDER BY id DESC LIMIT 1",[d.requester,d.workers[0]]);
 await f.age(RELATIONS[0],log,90*DAY-60);assert.equal(await f.candidate(RELATIONS[0],log),null);
 await f.age(RELATIONS[0],log,91*DAY);
 const blockBefore=await f.value('SELECT to_jsonb(t) value FROM private.account_blocks t WHERE blocker_account_id=$1 AND blocked_account_id=$2',[d.requester,d.workers[0]]);
 const receiptBefore=await f.value('SELECT to_jsonb(t) value FROM private.account_block_commands t WHERE actor_account_id=$1 AND client_request_id=$2',[d.requester,command]);
 assert.equal(await f.apply(RELATIONS[0],log),true);
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM private.account_blocks t WHERE blocker_account_id=$1 AND blocked_account_id=$2',[d.requester,d.workers[0]]),blockBefore);
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM private.account_block_commands t WHERE actor_account_id=$1 AND client_request_id=$2',[d.requester,command]),receiptBefore);
 await f.actor(d,d.requester);
 assert.equal((await f.call('public.rpc_set_account_block',[d.workers[0],true,0,command])).idempotentReplay,true);
 await f.call('public.rpc_set_account_block',[d.workers[0],false,blocked.revision,next()]);
 const unresolved=await f.value("SELECT id::text value FROM private.marketplace_audit_log WHERE actor_user_id=$1 AND event_type='ACCOUNT_UNBLOCKED' AND entity_id=$2 ORDER BY id DESC LIMIT 1",[d.requester,d.workers[0]]);
 await f.age(RELATIONS[0],unresolved,91*DAY);
 const report=await f.call('public.rpc_submit_safety_report',[d.workers[0],d.need,d.agreements[0],'OTHER','Concrete pending safety review','Synthetic live evidence context',next()]);
 assert.ok(report.reportId);assert.equal(await f.candidate(RELATIONS[0],unresolved),null);assert.equal(await f.apply(RELATIONS[0],unresolved),false);
 assert.ok(await f.row(RELATIONS[0],unresolved));assert.equal(await f.value('SELECT count(*)::int value FROM private.safety_reports WHERE id=$1',[report.reportId]),1);
 return {ninetyDayClock:true,currentBlockStateUnchanged:true,commandReceiptUnchanged:true,actualCommandReplay:true,
  realPendingSafetyReportPreservesRelatedAudit:true,noSafetyReportOrSupportCaseDeleted:true};
});
scenario(7,async()=>{
 const d=await f.domain(),operator=await f.operator(d);
 const old=await f.historicalAccess(operator.original),young=await f.historicalAccess(operator.original,90*DAY-60);
 const originalGrant=await f.value("SELECT to_jsonb(t) value FROM private.support_operator_audit_v5 t WHERE actor_account_id=$1 AND action='SERVICE_GRANT' ORDER BY created_at DESC,id DESC LIMIT 1",[operator.account]);
 assert.ok(originalGrant);const oldGrant=await f.historicalAccess(originalGrant);
 const key='access:'+next();await f.auth(null,'service_role');await f.call('public.rpc_set_retention_hold',[operator.account,null,key,true,0]);
 assert.equal(await f.candidate(RELATIONS[1],old),null);assert.equal(await f.apply(RELATIONS[1],old),false);
 await f.call('public.rpc_set_retention_hold',[operator.account,null,key,false,1]);assert.equal(await f.candidate(RELATIONS[1],young),null);
 await f.expectError(()=>f.db.query("UPDATE private.support_operator_audit_v5 SET action='INBOX_SAFETY' WHERE id=$1",[old]),'55000','SUPPORT_HISTORY_IMMUTABLE');
 await f.expectError(()=>f.db.query('DELETE FROM private.support_operator_audit_v5 WHERE id=$1',[oldGrant]),'55000','SUPPORT_HISTORY_IMMUTABLE');
 await f.sourceOff();
 await f.expectError(()=>f.db.query('DELETE FROM private.support_operator_audit_v5 WHERE id=$1',[old]),'55000','SUPPORT_HISTORY_IMMUTABLE');
 await f.sourceOn();assert.equal(await f.apply(RELATIONS[1],old),true);
 assert.ok(await f.row(RELATIONS[1],oldGrant));assert.ok(await f.row(RELATIONS[1],young));
 const caseId=next();
 await f.db.query("INSERT INTO private.support_cases_v5(id,account_id,channel,topic,title,context,status,ordinary) VALUES($1,$2,'LEGAL_PRIVACY','PRIVACY_RIGHTS','Concrete pending legal purpose','{}'::jsonb,'IN_REVIEW',false)",[caseId,d.workers[0]]);
 await f.actor(d,operator.account);await f.call('public.rpc_support_detail_v5',[operator.account,caseId,'0']);
 const detail=await f.value("SELECT to_jsonb(t) value FROM private.support_operator_audit_v5 t WHERE actor_account_id=$1 AND case_id=$2 AND action='DETAIL_READ' ORDER BY created_at DESC,id DESC LIMIT 1",[operator.account,caseId]);
 assert.ok(detail);const oldDetail=await f.historicalAccess(detail);
 const caseBefore=await f.value('SELECT to_jsonb(t) value FROM private.support_cases_v5 t WHERE id=$1',[caseId]);
 assert.equal(await f.candidate(RELATIONS[1],oldDetail),null);assert.equal(await f.apply(RELATIONS[1],oldDetail),false);
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM private.support_cases_v5 t WHERE id=$1',[caseId]),caseBefore);
 assert.deepEqual(await f.row(RELATIONS[1],operator.original.id),operator.original);
 return {actualServerInboxAndDetailLogs:true,expiredReadOnlySubtypeDeleted:true,youngAndHeldReadsPreserved:true,
  grantAuditStillImmutable:true,updatesStillImmutable:true,closedSourceStillImmutable:true,
  concreteLegalCasePreserved:true,originalRecentAccessStillPresent:true};
});
scenario(8,async()=>{
 const held=await f.domain(),a=await f.exportRequest(held),other=await f.domain(),b=await f.exportRequest(other);
 for(let i=0;i<105;i++)await f.audit(held.requester,'DATA_EXPORT_CANCELLED','SYSTEM',a.id,null,40*DAY+i);
 const hold='prefix:'+next();await f.auth(null,'service_role');
 await f.call('public.rpc_set_retention_hold',[held.requester,null,hold,true,0]);
 const countHeld=()=>f.value("SELECT count(*)::int value FROM private.marketplace_audit_log WHERE entity_id=$1 AND event_type LIKE 'DATA_EXPORT_%'",[a.id]);
 const protectedBefore=await countHeld();assert.ok(protectedBefore>100);
 const sweep=await f.sweep(1);
 assert.equal(sweep.databaseTransactionOnly,true);assert.equal(sweep.businessRecoveryReceiptsDeleted,false);
 assert.equal(sweep.relations[RELATIONS[0]].mutatedRows,1);
 assert.equal(await countHeld(),protectedBefore);
 const missing=[];
 for(const log of b.logs)if(!await f.row(RELATIONS[0],log.id))missing.push(log.id);
 assert.equal(missing.length,1);assert.equal(await f.apply(RELATIONS[0],missing[0]),false);
 assert.equal(await f.value('SELECT count(*)::int value FROM public.data_export_requests WHERE id=ANY($1::uuid[])',[[a.id,b.id]]),2);
 return {earlierHeldRows:protectedBefore,independentLaterEventDeleted:true,actualMutationBudget:1,
  noProtectedPrefixLimit:true,bothRecoveryReceiptsPreserved:true,secondDeleteReturnsFalse:true};
});
