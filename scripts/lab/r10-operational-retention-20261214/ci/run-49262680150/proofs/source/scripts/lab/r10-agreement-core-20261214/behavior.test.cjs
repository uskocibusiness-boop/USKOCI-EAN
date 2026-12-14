'use strict';
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {prepare,CONTRACT,TOMBSTONE,next}=require('./fixture.cjs');
const {prepareWithDatabase}=require('../r10-agreement-content-20261214/native-db.cjs');
const review=JSON.parse(fs.readFileSync(path.join(__dirname,'review-input.json'),'utf8'));
const names=[
 'exact three-year authority, full private ACL, closed source and ordinary positive prices',
 'finite current-version COMPLETED clock and UTC calendar anniversary are the only admission',
 'actual complete minimization preserves a live sibling, ratings, receipts and original client projections',
 'concrete holds and live cases protect the shared source without preserving resolved content forever',
 'stale attempts, source drift, policy changes and forged row authority cannot mutate source',
 'one hundred actual row changes resume with a new attempt and retain stable public history',
 'one hundred held parents cannot hide a later independent completed Agreement',
 'MESSAGE and CORE coexist, AF-D22 remains valid and a CLOSED owner remains eligible',
];
const proof={
 schemaVersion:1,status:'FAILED_OR_INCOMPLETE',sourceSha:process.env.GITHUB_SHA||'LOCAL_UNCOMMITTED',
 preimage:review.preimage,engine:'PGlite PostgreSQL 18',nativeExecuted:false,hostedCalls:0,noHostedCalls:true,
 censusScope:{schemas:['public','private','rls_private'],relationKinds:['r','p','v','m','S','f'],routineKind:'APPLICATION_ROUTINES_INCLUDING_ONE_PROCEDURE'},
 seams:[
  'Exact qualified797 source plus reviewed812 and unfinished827 deltas; no native successor provenance is invented',
  'Constrained historical child/receipt rows seed terms, locations and copies; real completion, rating, change, retention, own-read/export and closure routines execute',
  'Exact temporary source admission and synthetic existing policy bindings exist only inside the rolled-back fixture',
  'No HTTP request, Storage object DELETE or physical-byte deletion claim belongs to this relational CORE suite',
 ],
 cases:[],clientProjections:{},finalSourceReady:null,
};
let f;
before(async()=>{
 try{
  f=await prepareWithDatabase(prepare,actual=>{proof.engine=actual.engine;proof.nativeExecuted=true;proof.nativeDatabase=actual;});
  proof.before=f.before;proof.after=f.after;proof.clientProjections=f.projections;
 }catch(e){proof.setupError={code:e.code||e.name,message:String(e.message).slice(0,600)};throw e;}
});
after(async()=>{
 let restored=false;
 try{if(f){Object.assign(proof,await f.restore());restored=true;}}
 finally{
  if(f)await f.db.close();
  proof.status=restored&&proof.cases.length===names.length&&proof.cases.every(c=>c.status==='PASS')?'PASS':'FAILED_OR_INCOMPLETE';
  if(process.env.USKOCI_AGREEMENT_CORE_PROOF){fs.mkdirSync(path.dirname(process.env.USKOCI_AGREEMENT_CORE_PROOF),{recursive:true});fs.writeFileSync(process.env.USKOCI_AGREEMENT_CORE_PROOF,JSON.stringify(proof,null,2)+'\n');}
 }
});
function scenario(index,run){
 test(names[index],async()=>{
  await f.db.exec('SAVEPOINT core_behavior_case');
  try{const details=await run();proof.cases.push({name:names[index],status:'PASS',...details});}
  catch(e){proof.cases.push({name:names[index],status:'FAILED',code:e.code||e.name,message:String(e.message).slice(0,600)});throw e;}
  finally{await f.db.exec('ROLLBACK TO SAVEPOINT core_behavior_case;RELEASE SAVEPOINT core_behavior_case;');}
 });
}
const marker=raw=>{assert.deepEqual(Object.keys(raw).sort(),['calendarYears','calendarZone','completedAt','coveredSlots','schemaVersion','state'].sort());assert.equal(raw.state,'MINIMIZED');assert.equal(raw.calendarYears,3);assert.equal(raw.calendarZone,'UTC');assert.equal(raw.schemaVersion,1);assert.equal(raw.coveredSlots,1);};
async function claimFor(d){const j=await f.claim(d.requester);assert.equal(j.kind,'CLAIMED');assert.equal(await f.value('SELECT agreement_id value FROM private.retention_jobs WHERE id=$1',[j.jobId]),d.aid||d.agreements[0]);return j;}
async function finish(d){
 let job=await claimFor(d),result=await f.execute(job),attempts=1;
 while(result.status==='WAITING'){assert.ok(++attempts<=10);await f.drainAudiences();job=await f.again(job,d.requester);assert.equal(job.kind,'CLAIMED');result=await f.execute(job);}
 assert.equal(result.status,'SUCCEEDED');return {job,result,attempts};
}
scenario(0,async()=>{
 assert.equal(f.before.functions,827);assert.equal(f.after.functions,844);assert.equal(f.after.relations,170);
 const acl=await f.value("SELECT jsonb_build_object('count',count(*),'owner',bool_and(pg_get_userbyid(p.proowner)='postgres'),'definer',bool_and(p.prosecdef),'closed',bool_and(NOT has_function_privilege('anon',p.oid,'EXECUTE') AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE') AND NOT has_function_privilege('service_role',p.oid,'EXECUTE'))) value FROM pg_proc p WHERE p.oid IN(SELECT to_regprocedure(x) FROM unnest($1::text[])x)",[review.newRoutines]);
 assert.deepEqual(acl,{count:17,owner:true,definer:true,closed:true});
 assert.equal(await f.value("SELECT count(*)::int value FROM pg_trigger WHERE NOT tgisinternal AND tgfoid='private.retention_core_row_fence()'::regprocedure AND tgenabled='O'"),13);
 assert.equal((await f.call('private.retention_core_relations')).length,14);
 assert.match(await f.call('private.closure_source_digest_v5'),/^[a-f0-9]{64}$/);
 for(const altered of [{...CONTRACT,calendarYears:2},{...CONTRACT,calendarZone:'Europe/Belgrade'},{...CONTRACT,trigger:'CANCELLED_OR_COMPLETED'},{...CONTRACT,permission:true}]){
  await f.setContract(altered);assert.equal(await f.call('private.retention_core_binding'),null);
 }
 await f.setContract(CONTRACT);assert.ok(await f.call('private.retention_core_binding'));
 const d=await f.domain(),rid=await f.value('SELECT selected_response_id value FROM public.agreements WHERE id=$1',[d.agreements[0]]);
 await f.error(()=>f.db.query('UPDATE public.marketplace_responses SET price_rsd=NULL WHERE id=$1',[rid]),'AGREEMENT_CONTENT_EXPIRED','55000');
 await f.error(()=>f.db.query("INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,content_hash) VALUES($1,2,1,NULL,1,repeat('c',64))",[rid]),'AGREEMENT_CONTENT_EXPIRED','55000');
 const p=f.projections;assert.equal(p.retentionStatusDisabled.executionAdmitted,false);assert.equal(p.retentionStatusEnabled.executionAdmitted,true);
 assert.equal(p.retentionStatusEnabled.datasets.at(-1).dataset,'AGREEMENT_CORE');
 assert.equal(p.retentionStatusEnabled.datasets.at(-1).calendarYears,3);
 assert.equal(p.retentionStatusEnabled.unsupportedDataClasses.includes('AGREEMENT_CORE'),false);
 return {newPrivateFunctions:17,rowFences:13,fixedPatchRelations:14,validlyHashedNegativeContracts:4,ordinaryNullPricesRejected:2,actualStatusRpc:true,permanentSourceAdmission:false};
});
scenario(1,async()=>{
 const d=await f.domain(),aid=d.agreements[0];
 assert.equal(await f.candidate(aid),null,'active agreement is never a three-year candidate');
 await f.complete(d,0,'2020-02-29T12:00:00Z');
 const c=await f.candidate(aid);assert.equal(c.due,true);
 assert.equal(new Date(c.dueAt).toISOString(),'2023-02-28T12:00:00.000Z');
 await f.db.exec("SET LOCAL timezone='Pacific/Kiritimati'");
 assert.deepEqual(await f.candidate(aid),c,'UTC helper ignores the caller session zone');
 await f.db.exec("SET LOCAL timezone='UTC'");
 for(const clock of [null,'infinity','-infinity','2099-01-01T00:00:00Z']){
  await f.db.query('UPDATE public.agreement_execution SET completed_at=$2 WHERE agreement_id=$1',[aid,clock]);
  assert.equal(await f.candidate(aid),null);
 }
 await f.db.query("UPDATE public.agreement_execution SET completed_at=statement_timestamp()-interval '2 years' WHERE agreement_id=$1",[aid]);
 assert.equal((await f.candidate(aid)).due,false);assert.equal((await f.claim(d.requester)).kind,'NONE');
 await f.db.query("UPDATE public.agreement_execution SET completed_at='2020-02-29T12:00:00Z',agreement_version=2 WHERE agreement_id=$1",[aid]);
 assert.equal(await f.candidate(aid),null,'noncurrent execution cannot define the lifetime');
 for(const cancelled of [f.legacyEvent,f.legacyMutual,f.legacyUnknown])assert.equal(await f.candidate(cancelled.agreements[0]),null,'no inferred cancellation retention rule');
 return {leapDayAnniversary:'2023-02-28T12:00:00.000Z',callerTimezoneIgnored:true,unknownInfiniteFutureAndYoungClocksPreserved:true,currentVersionRequired:true,cancelledExcluded:true};
});
scenario(2,async()=>{
 const d=await f.makeHistorical();
 await f.actor(d,d.requester);
 const workspaceBefore=await f.call('public.rpc_get_agreement_workspace',[d.aid]);
 const peerBefore=await f.call('public.rpc_get_agreement_workspace',[d.agreements[1]]);
 const prior={workspace:workspaceBefore,application:await f.readApplication(d)};
 assert.equal(Object.hasOwn(workspaceBefore,'coreRetention'),false);
 assert.equal(prior.application.command.price_rsd,1000);
 const before=await f.snapshot(d.aid);
 const reviews=await f.value("SELECT jsonb_agg(to_jsonb(r) ORDER BY id) value FROM private.agreement_reviews r WHERE agreement_id=$1",[d.aid]);
 const assetBefore=await f.value("SELECT to_jsonb(t) value FROM private.owned_media_assets t WHERE id=$1",[d.asset.assetId]);
 assert.ok(before['private.dispatch_match_facts_v1'].length>0);
 let j=await claimFor(d),r=await f.execute(j);
 assert.equal(r.status,'WAITING','unfinished original audience protects only the old calendar copy');
 const partial=await f.snapshot(d.aid);
 assert.equal(partial['private.worker_calendar_events'].length,0);
 assert.ok(partial['private.dispatch_match_facts_v1'].length>0);
 marker(await f.call('private.retention_core_document',[d.aid]));
 await f.drainAudiences();j=await f.again(j,d.requester);assert.equal(j.kind,'CLAIMED');r=await f.execute(j);assert.equal(r.status,'SUCCEEDED');
 const after=await f.snapshot(d.aid);
 for(const relation of ['private.agreement_location_points','private.agreement_personal_periods','private.worker_calendar_events','public.access_grants','private.media_evidence_refs_v5','private.agreement_media_snapshots_v5','private.response_application_snapshots','private.dispatch_match_facts_v1'])assert.deepEqual(after[relation],[],relation+' physically removed');
 for(const row of after['public.agreement_versions'])assert.deepEqual(row.terms,TOMBSTONE);
 for(const row of after['public.agreement_change_proposals']){assert.deepEqual(row.proposed_terms,TOMBSTONE);assert.equal(row.reason,null);}
 for(const relation of ['public.marketplace_responses','public.marketplace_response_versions']){
  for(const row of after[relation]){assert.equal(row.price_rsd,null);assert.equal(row.price_basis,null);assert.equal(row.scope_note,'');assert.equal(row.proposed_start_at,null);assert.equal(row.proposed_end_at,null);}
 }
 assert.equal(after['private.response_submit_commands'][0].client_request_id,before['private.response_submit_commands'][0].client_request_id);
 assert.equal(after['private.response_submit_commands'][0].request_hash,before['private.response_submit_commands'][0].request_hash);
 assert.deepEqual(await f.value("SELECT jsonb_agg(to_jsonb(r) ORDER BY id) value FROM private.agreement_reviews r WHERE agreement_id=$1",[d.aid]),reviews);
 assert.deepEqual(await f.value("SELECT to_jsonb(t) value FROM private.owned_media_assets t WHERE id=$1",[d.asset.assetId]),assetBefore);
 assert.equal(await f.value("SELECT count(*)::int value FROM private.media_evidence_refs_v5 WHERE asset_id=$1 AND source_id=$2",[d.asset.assetId,d.agreements[1]]),1);
 await f.actor(d,d.requester);assert.deepEqual(await f.call('public.rpc_get_agreement_workspace',[d.agreements[1]]),peerBefore,'active sibling terms stay byte-identical');
 const original=await f.recordProjections(d,prior);
 marker(original.agreements.workspace.coreRetention);assert.equal(original.agreements.workspace.terms,null);
 assert.equal(original.agreements.workspace.needId,d.need);assert.equal(original.agreements.workspace.applicationId,d.response);
 assert.equal(original.agreements.changeReadback.id,d.proposalId);assert.equal(original.agreements.changeReadback.status,'REJECTED');
 marker(original.applications.command.coreRetention);assert.equal(original.applications.command.price_rsd,null);
 assert.equal(original.applications.page.items[0].approximateArea,null);assert.equal(original.applications.page.items[0].approximateCity,null);
 for(const account of [d.requester,d.workers[0]]){
  const exported=await f.exportSnapshot(d,account);f.projections.ownExports.push({accountId:account,snapshot:exported});
  const agreement=exported.datasets.agreements.find(a=>a.id===d.aid);assert.ok(agreement);marker(agreement.coreRetention);
  const response=exported.datasets.responses.find(a=>a.id===d.response);
  if(account===d.workers[0]){assert.ok(response);assert.equal(response.priceRsd,null);assert.equal(response.scopeNote,'');assert.equal(response.message,'');marker(response.coreRetention);}
  else assert.equal(response,undefined,'requester export never acquires the worker-only response dataset');
  for(const job of exported.datasets.ownRetentionJobs){assert.equal(Object.hasOwn(job,'source_scope'),false);assert.equal(Object.hasOwn(job,'mutation_certificate'),false);}
 }
 const unchanged=await f.snapshot(d.aid);
 await f.actor(d,d.workers[0]);
 const changedArgs=f.submitArgs({...d.submitCommand,p_price_rsd:1001});
 await f.error(()=>f.call('public.rpc_submit_response_with_scope_v2',changedArgs),'IDEMPOTENCY_KEY_REUSED','22023');
 await f.error(()=>f.call('public.rpc_read_response_submit_result_with_scope_v2',changedArgs),'IDEMPOTENCY_KEY_REUSED','22023');
 assert.deepEqual(await f.snapshot(d.aid),unchanged,'both expired reads and changed-key rejection write nothing');
 assert.equal(await f.value('SELECT count(*)::int value FROM private.retention_storage_actions WHERE job_id=$1',[j.jobId]),0);
 return {fixedRelations:14,completedOnly:true,originalAudienceDeferredThenCompleted:true,activeSiblingUnchanged:true,sharedMediaPreserved:true,ratingsPreserved:true,exactCommandHashesPreserved:true,originalClientResponses:true,originalOwnerExports:2,physicalStorageClaim:false};
});
scenario(3,async()=>{
 const d=await f.domain(),aid=d.agreements[0];await f.complete(d);
 const source=await f.candidate(aid),holdKey='core-hold:'+next();
 await f.auth(null,'service_role');await f.call('public.rpc_set_retention_hold',[d.workers[0],null,holdKey,true,0]);
 assert.equal(await f.call('private.retention_core_blocker',[JSON.stringify(source)]),'HELD');assert.equal((await f.claim(d.requester)).kind,'NONE');
 await f.call('public.rpc_set_retention_hold',[d.workers[0],null,holdKey,false,1]);
 await f.db.exec('SAVEPOINT live_support_case');
 try{
  await f.db.query("INSERT INTO private.support_cases_v5(account_id,channel,topic,title,context,status,ordinary) VALUES($1,'TASK','COLLABORATION','Concrete unresolved collaboration',$2,'IN_REVIEW',true)",[d.workers[0],JSON.stringify({kind:'AGREEMENT',id:aid})]);
  assert.equal(await f.call('private.retention_core_blocker',[JSON.stringify(source)]),'HELD');assert.equal((await f.claim(d.requester)).kind,'NONE');
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT live_support_case;RELEASE SAVEPOINT live_support_case;');}
 const resolved=next();
 await f.db.query("INSERT INTO private.support_cases_v5(id,account_id,channel,topic,title,context,status,ordinary) VALUES($1,$2,'TASK','COLLABORATION','Resolved original collaboration',$3,'CLOSED',true)",[resolved,d.workers[0],JSON.stringify({kind:'AGREEMENT',id:aid})]);
 assert.equal(await f.call('private.retention_core_blocker',[JSON.stringify(source)]),null);
 const oldCase=await f.value('SELECT to_jsonb(t) value FROM private.support_cases_v5 t WHERE id=$1',[resolved]);
 const ended=await finish(d);assert.equal(ended.result.status,'SUCCEEDED');
 assert.deepEqual(await f.value('SELECT to_jsonb(t) value FROM private.support_cases_v5 t WHERE id=$1',[resolved]),oldCase,'restricted resolved case is outside ordinary source cleanup');
 return {actualPeerHoldBlocks:true,liveCaseBlocks:true,resolvedCaseNotAnIndefiniteOrdinaryContentHold:true,restrictedCaseUnchanged:true};
});
scenario(4,async()=>{
 const d=await f.domain(),aid=d.agreements[0];await f.complete(d);
 let j=await claimFor(d);const original=await f.snapshot(aid);
 await f.error(()=>f.execute({...j,attemptId:next()}),'RETENTION_ATTEMPT_STALE','PT409');
 await f.db.exec('SAVEPOINT changed_source_metadata');
 try{
  await f.db.exec("ALTER FUNCTION private.retention_core_patch(text,jsonb) SET statement_timeout='1s'");
  assert.equal(await f.call('private.retention_ai_source_ready'),false);
  const blocked=await f.execute(j);assert.equal(blocked.code,'SOURCE_CHANGED');assert.equal(blocked.rowsMinimized,0);
  assert.deepEqual(await f.snapshot(aid),original);
 }finally{await f.db.exec('ROLLBACK TO SAVEPOINT changed_source_metadata;RELEASE SAVEPOINT changed_source_metadata;');}
 await f.setContract({...CONTRACT,calendarYears:4});
 const blocked=await f.execute(j);assert.equal(blocked.code,'POLICY_CHANGED');assert.equal(blocked.rowsMinimized,0);
 assert.deepEqual(await f.snapshot(aid),original);await f.setContract(CONTRACT);
 const oldAttempt=j.attemptId;j=await f.again(j,d.requester);assert.notEqual(j.attemptId,oldAttempt);
 await f.error(()=>f.execute({...j,attemptId:oldAttempt}),'RETENTION_ATTEMPT_STALE','PT409');
 const row=await f.value("SELECT jsonb_build_object('tid',ctid::text,'document',to_jsonb(t)) value FROM public.agreement_versions t WHERE agreement_id=$1 AND version=1",[aid]);
 assert.equal(await f.call('private.retention_core_apply_row',[j.jobId,'public.agreement_versions',row.tid,JSON.stringify({...row.document,content_hash:'f'.repeat(64)})]),false,'wrong preimage cannot mint authority');
 await f.error(async()=>{await f.db.exec("SELECT set_config('uskoci.retention_mutation','authorized',true)");await f.db.query("UPDATE public.agreement_versions SET terms='{}' WHERE agreement_id=$1",[aid]);},'AGREEMENT_CONTENT_EXPIRED','55000');
 await f.reject(async()=>{await f.db.exec('SET LOCAL ROLE service_role');await f.call('private.retention_core_apply_row',[j.jobId,'public.agreement_versions',row.tid,JSON.stringify(row.document)]);},/permission denied/);
 assert.deepEqual(await f.snapshot(aid),original);
 const done=await f.execute(j);assert.equal(done.status,'SUCCEEDED');
 assert.equal(await f.value('SELECT mutation_certificate value FROM private.retention_jobs WHERE id=$1',[j.jobId]),null);
 return {staleAttemptsRejected:2,fullSourceMetadataDriftBlocks:true,policyChangeBlocks:true,wrongFullPreimageRefused:true,forgedGucRefused:true,servicePrivateCallRefused:true,sourceUnchangedUntilValidExecution:true};
});
scenario(5,async()=>{
 const d=await f.makeHistorical({workers:1});await f.drainAudiences();
 await f.actor(d,d.requester);
 await f.db.query("INSERT INTO public.agreement_change_proposals(agreement_id,base_version,proposed_terms,content_hash,reason,client_request_id,proposed_by_account_id,status) SELECT $1,1,jsonb_build_object('price_rsd',1000,'scope_note','Historic bounded proposal '||n::text),repeat('c',64),'Historic reason','core-batch:'||n::text,$2,'REJECTED' FROM generate_series(1,102)n",[d.aid,d.requester]);
 let j=await claimFor(d);const first=await f.execute(j);
 assert.equal(first.status,'WAITING');assert.equal(first.rowsMinimized,100);assert.equal(first.code,'ROWS_REMAIN');
 assert.equal(await f.value('SELECT mutation_certificate value FROM private.retention_jobs WHERE id=$1',[j.jobId]),null);
 const replay=await f.execute(j);assert.equal(replay.idempotentReplay,true);assert.equal(replay.rowsMinimized,100);
 const firstId=j.attemptId;j=await f.again(j,d.requester);assert.notEqual(j.attemptId,firstId);
 const second=await f.execute(j);assert.equal(second.status,'SUCCEEDED');assert.ok(second.rowsMinimized>0&&second.rowsMinimized<100);
 assert.equal(await f.value("SELECT count(*)::int value FROM public.agreement_change_proposals WHERE agreement_id=$1 AND proposed_terms<>$2::jsonb",[d.aid,JSON.stringify(TOMBSTONE)]),0);
 assert.equal((await f.claim(d.requester)).kind,'NONE');
 assert.equal(await f.value('SELECT count(*)::int value FROM public.agreements WHERE id=$1',[d.aid]),1);
 return {firstActualRows:100,secondActualRows:second.rowsMinimized,replayNoSecondMutation:true,newAttemptResumes:true,agreementReceiptSurvives:true};
});
scenario(6,async()=>{
 const held=await f.domain();await f.complete(held,0,'2020-01-01T00:00:00Z');
 for(let i=1;i<100;i++){const peer=await f.domain(1,held);await f.complete(peer,0,'2020-01-01T00:00:00Z');}
 const independent=await f.domain();await f.complete(independent,0,'2021-01-01T00:00:00Z');
 await f.auth(null,'service_role');await f.call('public.rpc_set_retention_hold',[held.requester,null,'core-prefix:'+next(),true,0]);
 const j=await f.claim();assert.equal(j.kind,'CLAIMED');
 assert.equal(await f.value('SELECT agreement_id value FROM private.retention_jobs WHERE id=$1',[j.jobId]),independent.agreements[0]);
 assert.equal((await f.execute(j)).status,'SUCCEEDED');
 assert.equal(await f.value("SELECT count(*)::int value FROM private.retention_jobs WHERE dataset='AGREEMENT_CORE' AND account_id=$1",[held.requester]),0);
 return {earlierHeldParents:100,independentLaterParentClaimed:true,noPrelockPrefixLimit:true};
});
scenario(7,async()=>{
 const d=await f.domain(),aid=d.agreements[0];
 await f.actor(d,d.requester);await f.call('public.rpc_send_agreement_message_v2',[d.requester,aid,next(),'Original requester message']);
 await f.complete(d);
 await f.auth(null,'service_role');
 const message=await f.call('private.claim_agreement_retention_job',[d.requester]);assert.equal(message.kind,'CLAIMED');
 assert.equal((await f.call('public.rpc_execute_retention_job',[message.jobId,message.attemptId])).status,'SUCCEEDED');
 const core=await finish(d);
 const jobs=await f.value("SELECT jsonb_agg(dataset ORDER BY dataset) value FROM private.retention_jobs WHERE account_id=$1 AND agreement_id=$2",[d.requester,aid]);
 assert.deepEqual(jobs,['AGREEMENT_CORE','AGREEMENT_MESSAGES']);
 await f.actor(d,d.requester);
 const groupsAllCoreRequest={view:{section:'history',role:'all',outcome:'all',confirmationOnly:false,query:''},limit:20,cursor:null};
 const groupsAllCore=await f.call('public.rpc_list_my_agreement_groups_page',[JSON.stringify(groupsAllCoreRequest.view),20,null]);
 assert.equal(groupsAllCore.groups.length,1);marker(groupsAllCore.groups[0].items[0].coreRetention);
 Object.assign(f.projections.agreements??={},{groupsAllCore,groupsAllCoreRequest,groupsAllCoreAccountId:d.requester});
 const closed=await f.closeExisting(d,d.requester);assert.equal(closed.state,'CLOSED');
 const receipt=await f.value("SELECT jsonb_build_object('scope',source_scope,'certificate',mutation_certificate,'result',result) value FROM private.retention_jobs WHERE id=$1",[core.job.jobId]);
 assert.deepEqual(receipt,{scope:null,certificate:null,result:{erasedBy:'AF-D22'}});
 marker(await f.call('private.retention_core_document',[aid]));
 const later=await f.domain();await f.complete(later);
 await f.closeExisting(later,later.requester);
 const afterClosed=await finish(later);
 assert.equal(afterClosed.result.status,'SUCCEEDED');
 assert.equal(await f.value('SELECT state value FROM private.account_closure_requests WHERE account_id=$1',[later.requester]),'CLOSED');
 return {sameOwnerMessageAndCoreJobsCoexist:true,allCoreOriginalGroupRpc:true,canonicalAfD22Receipt:true,coreThenClosure:true,closedOwnerThenCore:true,noPermanentClosedAccountExemption:true};
});
