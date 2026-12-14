'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const base = require('../r10-unfinished-upload-20261214/fixture.cjs');
const ancestor = require('../r10-agreement-content-20261214/fixture.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const review = JSON.parse(fs.readFileSync(path.join(__dirname,'review-input.json'),'utf8'));
const SQL_FILES = ['schema.sql','new-functions.sql','guards.sql','read-rpcs.sql','integrations.sql','export.sql','grants.sql'];
const CONTRACT = Object.freeze({
 schemaVersion:1,adapterVersion:'R53_AGREEMENT_CORE_COMPLETED_V1',dataset:'AGREEMENT_CORE',dataClass:'AGREEMENT_CORE',
 action:'MINIMIZE_COMPLETED_PRESERVE_RECEIPTS',trigger:'CANONICAL_COMPLETED_AGREEMENT',calendarYears:3,calendarZone:'UTC',
});
const TOMBSTONE = Object.freeze({schemaVersion:1,retentionState:'EXPIRED',adapterVersion:CONTRACT.adapterVersion,scope_note:''});
let serial=1040000;
const next=()=>ancestor.id(++serial);
const normalize=input=>{const v=JSON.parse(JSON.stringify(input));for(const k of ['captured_at','transaction_read_only','normalized_sections'])delete v[k];return v;};
async function prepare(existingDb=null){
 for(const [file,sha] of Object.entries(review.sqlGitBlobs))assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(__dirname,file))),sha,'reviewed CORE '+file);
 for(const [file,sha] of Object.entries(review.preimage.sqlGitBlobs))assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-unfinished-upload-20261214',file))),sha,'reviewed unfinished827 '+file);
 assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-unfinished-upload-20261214/fixture.cjs'))),review.preimage.fixtureGitBlob,'same reviewed predecessor fixture');
 assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-unfinished-upload-20261214/review-input.json'))),review.preimage.reviewInputGitBlob,'same predecessor review authority');
 const f=await base.prepare(existingDb),{db,value,call,auth}=f;
 await call('pg_temp.o10_restore_source');
 const baseline827=await capture(db),before=await f.counts();
 assert.equal(before.functions,827);assert.equal(before.relations,170);assert.equal(before.tables,160);
 assert.equal(await call('private.retention_ai_source_ready'),false);
 await db.exec('SAVEPOINT before_agreement_core');
 for(const file of SQL_FILES)await db.exec(fs.readFileSync(path.join(__dirname,file),'utf8'));
 const after=await f.counts();assert.equal(after.functions,844);assert.equal(after.relations,170);assert.equal(after.tables,160);
 async function setContract(contract){
  await db.query("UPDATE private.retention_policy_sets SET retention_execution=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('agreementCore',$1::jsonb) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id",[JSON.stringify(contract)]);
 }
 await setContract(CONTRACT);
 await db.exec("UPDATE private.retention_policy_sets SET export_delivery=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(export_delivery-'contentSha256')||jsonb_build_object('projectionSha256',private.data_export_projection_sha_v5(),'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key') FROM jsonb_array_elements(private.data_export_dataset_catalog())x)) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id");
 assert.ok(await call('private.retention_core_binding'));
 assert.ok(await call('private.data_export_policy_binding'));
 const reader=f.legacyEvent.requester;
 await f.actor(f.legacyEvent,reader);
 const disabled=await call('public.rpc_get_retention_execution_status');
 assert.equal(disabled.engineVersion,'R10_RETENTION_V6');assert.equal(disabled.executionAdmitted,false);
 assert.ok(disabled.datasets.every(d=>d.ready===false));
 assert.deepEqual(await call('private.claim_core_retention_job'),{kind:'NOT_READY',code:'SOURCE_NOT_READY'});
 assert.match(await call('private.closure_source_digest_v5'),/^[a-f0-9]{64}$/);
 await call('pg_temp.o10_enable_source');
 await db.exec('UPDATE private.closure_erasure_source_v5 SET sha256=private.closure_source_digest_v5() WHERE singleton;');
 const enabled=await call('public.rpc_get_retention_execution_status');
 assert.equal(enabled.executionAdmitted,true);assert.equal(enabled.datasets.length,6);
 assert.ok(enabled.datasets.every(d=>d.ready===true));
 const projections={
  retentionReaderAccountId:reader,retentionStatusDisabled:disabled,retentionStatusEnabled:enabled,
  enabledScope:'ROLLBACK_ONLY_EXACT_SOURCE_AND_SYNTHETIC_POLICY_FIXTURE',
  agreements:null,applications:null,ownExports:[],
 };
 async function candidate(id){return call('private.retention_core_candidate',[id]);}
 async function claim(owner=null){await auth(null,'service_role');return call('private.claim_core_retention_job',[owner]);}
 async function execute(job){await auth(null,'service_role');return call('public.rpc_execute_retention_job',[job.jobId,job.attemptId]);}
 async function again(job,owner=null){
  await db.query("UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=$1",[job.jobId]);return claim(owner);
 }
 async function drainAudiences(){
  const rows=(await db.query('SELECT need_id FROM private.dispatch_publications_v1 WHERE audience_completed_at IS NULL AND stopped_at IS NULL ORDER BY need_id')).rows;
  const outcomes=[];
  for(const row of rows){let result,steps=0;do{assert.ok(++steps<=20,'bounded existing audience materialization');result=await call('private.prepare_dispatch_audience_chunk_v1',[row.need_id,1500]);outcomes.push({needId:row.need_id,...result});}while(result.more);}
  return outcomes;
 }
 async function error(operation,message,code){
  await db.exec('SAVEPOINT core_expected_error');
  let actual;
  try{try{await operation();}catch(e){actual={message:String(e.message),code:String(e.code)};}
   assert.ok(actual,'operation must reject');assert.equal(actual.message,message);assert.equal(actual.code,code);
  }finally{await db.exec('ROLLBACK TO SAVEPOINT core_expected_error;RELEASE SAVEPOINT core_expected_error;');}
  return actual;
 }
 async function snapshot(aid){
  const v=await candidate(aid);assert.ok(v);
  const result={};
  for(const relation of await call('private.retention_core_relations')){
   const scope=await call('private.retention_core_scope',[relation]);
   result[relation]=await value('SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)::text),\'[]\'::jsonb) value FROM '+relation+' t WHERE $1::uuid IS NOT NULL AND $2::jsonb IS NOT NULL AND('+scope+')',[aid,JSON.stringify(v)]);
  }
  return result;
 }
 async function makeHistorical(options={}){
  const count=options.workers??2,d=await f.domain(count),aid=d.agreements[0];
  const response=await value('SELECT selected_response_id value FROM public.agreements WHERE id=$1',[aid]);
  const profile=await value('SELECT worker_profile_id value FROM public.agreements WHERE id=$1',[aid]);
  const scope='Original private scope for approved three-year minimization';
  await f.actor(d,d.requester);
  await db.query("UPDATE public.agreement_versions SET terms=terms||jsonb_build_object('scope_note',$2::text) WHERE agreement_id=$1 AND version=1",[aid,scope]);
  const changeCommand={p_agreement_id:aid,p_expected_version:1,p_patch:{scope_note:'Historical proposed private change'},p_reason:'Historical private explanation',p_client_request_id:'core-change:'+next()};
  const proposalId=await call('public.rpc_propose_agreement_change_v2',[aid,1,JSON.stringify(changeCommand.p_patch),changeCommand.p_reason,changeCommand.p_client_request_id]);
  await f.actor(d,d.workers[0]);await call('public.rpc_respond_agreement_change',[proposalId,false]);
  await f.complete(d,0,null);
  const reviewKey=next();await f.actor(d,d.requester);
  const rating=await call('public.rpc_submit_agreement_review_v2',[aid,d.workers[0],'5','[]',reviewKey,null]);
  await db.query('UPDATE public.agreement_execution SET completed_at=$2 WHERE agreement_id=$1',[aid,options.completedAt||'2020-02-29T12:00:00.000Z']);
  await db.query("UPDATE public.marketplace_responses SET scope_note=$2,bounded_message='Historical offer message',proposed_start_at='2020-02-29T10:00:00Z',proposed_end_at='2020-02-29T11:00:00Z' WHERE id=$1",[response,scope]);
  await db.query("UPDATE public.marketplace_response_versions SET scope_note=$2,proposed_start_at='2020-02-29T10:00:00Z',proposed_end_at='2020-02-29T11:00:00Z' WHERE response_id=$1",[response,scope]);
  // Historical immutable receipts are constrained fixture input. Later output
  // comes from the unchanged real RPCs; no successful submit is claimed here.
  await db.query("INSERT INTO private.response_application_snapshots(response_id,response_version,snapshot_schema,worker_profile_id,worker_team_capacity,covered_slots,need_required_slots,need_selected_slots_before_submit,need_remaining_slots_before_submit,pricing_mode,requester_price_rsd,worker_skills,worker_tools,worker_licenses,worker_vehicles,provider_capacity,provider_capacity_revision,provider_capacity_category_id,execution_scope) SELECT $1,1,'APPLICATION_V1_SELF_DECLARED',$2,2,1,n.required_slots,0,n.required_slots,'MY_PRICE',1000,ARRAY['historical declared skill'],ARRAY['historical tool'],ARRAY['historical declaration'],ARRAY['historical vehicle'],'PRIVATE',1,n.category_id,'REMOTE' FROM public.needs n WHERE id=$3",[response,profile,d.need]);
  const submitCommand={p_need_id:d.need,p_need_revision:1,p_worker_profile_id:profile,p_covered_slots:1,p_price_rsd:1000,
   p_proposed_start_at:null,p_proposed_end_at:null,p_scope_note:scope,p_client_request_id:'core-submit:'+next(),
   p_provider_capacity:'PRIVATE',p_expected_capacity_revision:1,p_execution_scope:'REMOTE'};
  const semantic={needId:d.need,needRevision:1,workerProfileId:profile,coveredSlots:1,priceRsd:1000,proposedStartAt:null,proposedEndAt:null,scopeNote:scope,
   providerCapacityDeclaration:'PRIVATE',expectedCapacityRevision:1,executionScope:'REMOTE'};
  await db.query("INSERT INTO private.response_submit_commands(worker_account_id,client_request_id,request_hash,response_id,response_version,result) SELECT $1,$2,encode(sha256(convert_to(($3::jsonb)::text,'UTF8')),'hex'),r.id,1,jsonb_build_object('responseId',r.id,'applicationId',r.id,'version',1,'needRevision',1,'contentHash',v.content_hash,'status','SUBMITTED','pricingMode','MY_PRICE','applicationPriceBasis','TOTAL','currency','RSD','coveredSlots',1,'priceRsd',1000,'snapshotSchema','APPLICATION_V1_SELF_DECLARED','providerCapacity',jsonb_build_object('capacity','PRIVATE','revision',1),'executionScope','REMOTE','authoritative',true,'idempotentReplay',false) FROM public.marketplace_responses r JOIN public.marketplace_response_versions v ON v.response_id=r.id AND v.version=1 WHERE r.id=$4",
   [d.workers[0],submitCommand.p_client_request_id,JSON.stringify(semantic),response]);
  const locationKey=next(),calendarId=next();
  await db.query("INSERT INTO private.agreement_location_commands(actor_account_id,client_request_id,agreement_id,agreement_version,kind,state,input_hash,semantic_hash) VALUES($1,$2,$3,1,'SHARE','COMMITTED',repeat('1',64),repeat('2',64))",[d.workers[0],locationKey,aid]);
  await db.query("INSERT INTO private.agreement_location_points(actor_account_id,client_request_id,latitude,longitude,accuracy_meters,captured_at) VALUES($1,$2,44.12345,20.54321,5,'2020-02-29T10:00:00Z')",[d.workers[0],locationKey]);
  await db.query("INSERT INTO private.agreement_personal_periods(agreement_id,account_id,starts_at,ends_at) VALUES($1,$2,'2020-02-29T10:00:00Z','2020-02-29T11:00:00Z'),($1,$3,'2020-02-29T10:00:00Z','2020-02-29T11:00:00Z')",[aid,d.requester,d.workers[0]]);
  await db.query("INSERT INTO private.worker_calendar_events(id,agreement_id,worker_account_id,worker_profile_id,agreement_version,starts_at,ends_at,state,agreement_status) VALUES($1,$2,$3,$4,1,'2020-02-29T10:00:00Z','2020-02-29T11:00:00Z','RELEASED','COMPLETED')",[calendarId,aid,d.workers[0],profile]);
  await db.query("INSERT INTO public.access_grants(agreement_id,channel,granted_by_account_id,granted_to_account_id,status,revoked_at) VALUES($1,'PHONE',$2,$3,'REVOKED',clock_timestamp())",[aid,d.requester,d.workers[0]]);
  const asset=await f.upload(d,'TASK',{owner:d.requester,state:'READY',ageSeconds:100});
  await db.query("INSERT INTO private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) VALUES($1,$2,'AGREEMENT_VERSION',$3,1)",[asset.assetId,d.requester,aid]);
  if(d.agreements[1])await db.query("INSERT INTO private.media_evidence_refs_v5(asset_id,account_id,source_kind,source_id,source_version) VALUES($1,$2,'AGREEMENT_VERSION',$3,1)",[asset.assetId,d.requester,d.agreements[1]]);
  await db.exec('SET CONSTRAINTS ALL IMMEDIATE;SET CONSTRAINTS ALL DEFERRED;');
  return {...d,aid,response,profile,scope,proposalId,changeCommand,submitCommand,reviewKey,rating,locationKey,calendarId,asset};
 }
 function submitArgs(c){return [c.p_need_id,c.p_need_revision,c.p_worker_profile_id,c.p_covered_slots,c.p_price_rsd,c.p_proposed_start_at,c.p_proposed_end_at,c.p_scope_note,c.p_client_request_id,c.p_provider_capacity,c.p_expected_capacity_revision,c.p_execution_scope];}
 async function readApplication(d){
  await f.actor(d,d.workers[0]);
  return {page:await call('public.rpc_list_my_applications_page',['ALL',30,null,null,null]),
   command:await call('public.rpc_read_own_application_command_state_v1',[d.response,d.need])};
 }
 async function recordProjections(d,prior){
  const app=await readApplication(d);
  const submitExpiredError=await error(()=>call('public.rpc_submit_response_with_scope_v2',submitArgs(d.submitCommand)),'AGREEMENT_CONTENT_EXPIRED','55000');
  const readReplayExpiredError=await error(()=>call('public.rpc_read_response_submit_result_with_scope_v2',submitArgs(d.submitCommand)),'AGREEMENT_CONTENT_EXPIRED','55000');
  projections.applications={accountId:d.workers[0],page:app.page,command:app.command,submitCommand:d.submitCommand,
   submitExpiredError,readReplayExpiredError,activePage:prior.application.page,activeCommand:prior.application.command,
   pageRequest:{scope:'ALL',limit:30,cursor:null}};
  await f.actor(d,d.requester);
  const workspace=await call('public.rpc_get_agreement_workspace',[d.aid]);
  const page=await call('public.rpc_list_my_agreements_page',['ALL',100,null,null]);
  const groupsRequest={view:{section:d.agreements.length>1?'active':'history',role:'all',outcome:'all',confirmationOnly:false,query:''},limit:20,cursor:null};
  const groups=await call('public.rpc_list_my_agreement_groups_page',[JSON.stringify(groupsRequest.view),groupsRequest.limit,groupsRequest.cursor]);
  const c=d.changeCommand;
  const changeReplayError=await error(()=>call('public.rpc_propose_agreement_change_v2',[c.p_agreement_id,c.p_expected_version,JSON.stringify(c.p_patch),c.p_reason,c.p_client_request_id]),'AGREEMENT_CONTENT_EXPIRED','55000');
  let changeReadback;
  await db.exec('SET LOCAL ROLE authenticated');
  try{changeReadback=await value("SELECT row_to_json(q)::jsonb value FROM(SELECT id,agreement_id,base_version,proposed_by_account_id,status FROM public.agreement_change_proposals WHERE agreement_id=$1 AND proposed_by_account_id=$2 AND client_request_id=$3)q",[d.aid,d.requester,c.p_client_request_id]);}
  finally{await db.exec('RESET ROLE');}
  projections.agreements={accountId:d.requester,agreementId:d.aid,needId:d.need,workspaceBefore:prior.workspace,workspace,page,
   pageRequest:{scope:'ALL',limit:100,cursor:null},groupsRequest,groups,
   ...(d.agreements.length>1?{groupsMixed:groups,groupsMixedRequest:groupsRequest}:{}),changeCommand:c,changeReplayError,changeReadback};
  return {applications:projections.applications,agreements:projections.agreements};
 }
 async function restore({sourceAlreadyRestored=false}={}){
  assert.equal(typeof sourceAlreadyRestored,'boolean','explicit nested source lifecycle');
  if(sourceAlreadyRestored){
   assert.equal(await value('SELECT count(*)::integer value FROM pg_temp.o10_fixture_source'),0,'nested caller already consumed its exact source admission');
  }else await call('pg_temp.o10_restore_source');
  const finalSourceReady=await call('private.retention_ai_source_ready');assert.equal(finalSourceReady,false);
  await db.exec('ROLLBACK TO SAVEPOINT before_agreement_core');
  assert.deepEqual(normalize(await capture(db)),normalize(baseline827),'exact reviewed827 catalog restored');
  const rollback=await f.counts();assert.equal(rollback.functions,827);assert.equal(rollback.relations,170);
  const ancestorRollback=await f.restore({sourceAlreadyRestored:true});
  return {finalSourceReady,rollback:{...rollback,fullCatalogRestored:true},ancestorRollback};
 }
 return {...f,base:f,review,before,after,baseline827,projections,setContract,candidate,claim,execute,again,drainAudiences,error,snapshot,
  makeHistorical,submitArgs,readApplication,recordProjections,restore};
}
module.exports={prepare,CONTRACT,TOMBSTONE,next,normalize};
