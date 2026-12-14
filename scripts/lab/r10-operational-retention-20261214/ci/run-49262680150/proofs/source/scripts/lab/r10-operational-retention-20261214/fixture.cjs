'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const base=require('../r10-agreement-core-20261214/fixture.cjs');
const ancestor=require('../r10-agreement-content-20261214/fixture.cjs');
const {capture}=require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const {statements}=require('../need-retention-20261213/fixtures/database.cjs');
const review=JSON.parse(fs.readFileSync(path.join(__dirname,'review-input.json'),'utf8'));
const SQL_FILES=['schema.sql','new-functions.sql','guards.sql','integrations.sql','grants.sql'];
const CONTRACTS=Object.freeze({
 "technicalLogs": {
  "schemaVersion": 1,
  "adapterVersion": "R53_TECHNICAL_LOGS_V1",
  "dataset": "TECHNICAL_LOGS_30D",
  "dataClass": "AUDIT_SECURITY_LOGS",
  "action": "DELETE_SETTLED_OPERATIONS",
  "trigger": "SERVER_EVENT_CREATED_AT",
  "scope": "SETTLED_EXPORT_RETENTION_EVENTS_ONLY",
  "retentionSeconds": 2592000
 },
 "notificationTechnical": {
  "schemaVersion": 1,
  "adapterVersion": "R53_NOTIFICATION_TECHNICAL_V1",
  "dataset": "NOTIFICATION_TECHNICAL_30D",
  "dataClass": "NOTIFICATION_DELIVERY",
  "action": "MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY",
  "trigger": "SERVER_EVENT_CREATED_AT",
  "scope": "PUSH_ONLY_TERMINAL_TRANSPORT",
  "retentionSeconds": 2592000
 },
 "securityLogs": {
  "schemaVersion": 1,
  "adapterVersion": "R53_SECURITY_ACCESS_LOGS_V1",
  "dataset": "SECURITY_LOGS_90D",
  "dataClass": "AUDIT_SECURITY_LOGS",
  "action": "DELETE_ACCESS_LOGS_PRESERVE_CASES",
  "trigger": "SERVER_EVENT_CREATED_AT",
  "scope": "OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY",
  "retentionSeconds": 7776000
 }
});
const RELATIONS=Object.freeze(['private.marketplace_audit_log','private.support_operator_audit_v5','public.notification_push_attempts','public.notification_deliveries']);
const DAY=86400;
let serial=1160000;
const next=()=>ancestor.id(++serial);
const normalize=input=>{const v=JSON.parse(JSON.stringify(input));for(const k of ['captured_at','transaction_read_only','normalized_sections'])delete v[k];return v;};
async function prepare(existingDb=null){
 for(const [name,blob]of Object.entries(review.sqlGitBlobs))assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(__dirname,name))),blob,'reviewed operational source '+name);
 const coreFolder=path.join(__dirname,'../r10-agreement-core-20261214');
 for(const [name,blob]of Object.entries(review.preimage.sqlGitBlobs))assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(coreFolder,name))),blob,'reviewed CORE844 source '+name);
 assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(coreFolder,'fixture.cjs'))),review.preimage.fixtureGitBlob,'current reviewed CORE fixture');
 assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(coreFolder,'review-input.json'))),review.preimage.reviewInputGitBlob,'current reviewed CORE authority');
 assert.equal(ancestor.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-approved-config-20261213/approved-policy-input.json'))),review.authority.policyInputGitBlob,'unchanged approved fifteen rules');
 const f=await base.prepare(existingDb),{db,value,call,auth}=f;
 // The existing exact helper restores the source captured by each preceding
 // admission. Compare its closed body with the corrected CORE structural pins.
 const closedReadiness=statements(fs.readFileSync(path.join(coreFolder,'integrations.sql'),'utf8'))
  .filter(s=>/CREATE OR REPLACE FUNCTION private\.retention_ai_source_ready\(\)\s+RETURNS boolean/i.test(s));
 assert.equal(closedReadiness.length,1,'corrected CORE readiness definition is an explicit predecessor');
 const closedBody=/AS \$function\$([\s\S]*?)\$function\$/.exec(closedReadiness[0]);assert.ok(closedBody);
 async function sourceOff(){
  await call('pg_temp.o10_restore_source');assert.equal(await call('private.retention_ai_source_ready'),false);
  assert.equal(await value("SELECT prosrc value FROM pg_proc WHERE oid='private.retention_ai_source_ready()'::regprocedure"),closedBody[1],'exact corrected CORE closed readiness body');
 }
 async function sourceOn(){
  await call('pg_temp.o10_enable_source');
  await db.exec('UPDATE private.closure_erasure_source_v5 SET sha256=private.closure_source_digest_v5() WHERE singleton');
  assert.equal(await call('private.retention_ai_source_ready'),true);
 }
 await sourceOff();
 const baseline844=await capture(db),before=await f.counts();
 assert.equal(before.functions,844);assert.equal(before.relations,170);assert.equal(before.tables,160);
 await db.exec('SAVEPOINT before_operational_retention');
 for(const file of SQL_FILES)await db.exec(fs.readFileSync(path.join(__dirname,file),'utf8'));
 const after=await f.counts();assert.equal(after.functions,850);assert.equal(after.relations,170);assert.equal(after.tables,160);
 async function setContract(key,contract){
  assert.ok(Object.hasOwn(CONTRACTS,key),'only the three existing approved subtypes');
  await db.query("UPDATE private.retention_policy_sets SET retention_execution=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(retention_execution-'contentSha256')||jsonb_build_object($1::text,$2::jsonb) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id",[key,JSON.stringify(contract)]);
 }
 for(const [key,contract]of Object.entries(CONTRACTS))await setContract(key,contract);
 for(const contract of Object.values(CONTRACTS))assert.ok(await call('private.retention_operational_binding',[contract.dataset]));
 const reader=f.legacyEvent.requester;
 await f.actor(f.legacyEvent,reader);
 const disabled=await call('public.rpc_get_retention_execution_status');
 assert.equal(disabled.engineVersion,'R10_RETENTION_V7');assert.equal(disabled.executionAdmitted,false);
 assert.equal(disabled.datasets.length,9);assert.ok(disabled.datasets.every(d=>d.ready===false));
 await sourceOn();await f.actor(f.legacyEvent,reader);
 const enabled=await call('public.rpc_get_retention_execution_status');
 assert.equal(enabled.executionAdmitted,true);assert.equal(enabled.datasets.length,9);assert.ok(enabled.datasets.every(d=>d.ready===true));
 await setContract('notificationTechnical',{...CONTRACTS.notificationTechnical,retentionSeconds:2592001});
 const partial=await call('public.rpc_get_retention_execution_status');
 assert.equal(partial.engineVersion,'R10_RETENTION_V7');assert.equal(partial.executionAdmitted,true);
 assert.equal(partial.datasets.filter(d=>!d.ready).length,1);
 assert.equal(partial.datasets.find(d=>!d.ready).dataset,'NOTIFICATION_TECHNICAL_30D');
 assert.equal(partial.datasets.find(d=>!d.ready).reason,'POLICY_NOT_READY');
 await setContract('notificationTechnical',CONTRACTS.notificationTechnical);
 const projections={retentionReaderAccountId:reader,retentionStatusDisabled:disabled,retentionStatusEnabled:enabled,partialBindingStatus:partial,
  enabledScope:'ROLLBACK_ONLY_EXACT_SOURCE_AND_SYNTHETIC_POLICY_FIXTURE'};
 async function row(relation,id){
  assert.ok(RELATIONS.includes(relation));
  const type=relation==='private.marketplace_audit_log'?'bigint':'uuid';
  return value('SELECT to_jsonb(t) value FROM '+relation+' t WHERE id=$1::'+type,[String(id)]);
 }
 async function candidate(relation,id){
  const record=await row(relation,id);
  return record===null||record===undefined?null:call('private.retention_operational_candidate',[relation,JSON.stringify(record)]);
 }
 async function apply(relation,id){await auth(null,'service_role');return call('private.retention_operational_apply_row',[relation,String(id)]);}
 async function sweep(batch=25){await auth(null,'service_role');return call('private.retention_operational_maintenance',[batch]);}
 async function expectError(operation,code,message){
  await db.exec('SAVEPOINT operational_expected_error');let actual;
  try{
   try{await operation();}catch(e){actual={code:String(e.code),message:String(e.message)};}
   assert.ok(actual,'operation must reject');assert.equal(actual.code,code);
   if(message instanceof RegExp)assert.match(actual.message,message);else if(message!==undefined)assert.equal(actual.message,message);
  }finally{await db.exec('ROLLBACK TO SAVEPOINT operational_expected_error;RELEASE SAVEPOINT operational_expected_error');}
  return actual;
 }
 async function age(relation,id,seconds){
  assert.ok(RELATIONS.includes(relation)&&relation!=='private.support_operator_audit_v5','immutable audit rows use historical INSERT only');
  const type=relation==='private.marketplace_audit_log'?'bigint':'uuid';
  await db.query('UPDATE '+relation+' SET created_at=clock_timestamp()-make_interval(secs=>$2::integer) WHERE id=$1::'+type,[String(id),seconds]);
 }
 async function audit(actor,event,entityType,entity,version=null,seconds=31*DAY,detail={}){
  await call('private.audit_marketplace',[actor,event,entityType,entity,version,JSON.stringify(detail)]);
  const id=await value("SELECT id::text value FROM private.marketplace_audit_log WHERE actor_user_id IS NOT DISTINCT FROM $1::uuid AND event_type=$2 AND entity_type=$3 AND entity_id IS NOT DISTINCT FROM $4::uuid ORDER BY id DESC LIMIT 1",[actor,event,entityType,entity]);
  assert.match(id,/^[1-9][0-9]*$/);await age(RELATIONS[0],id,seconds);return id;
 }
 async function exportRequest(d,{cancel=true}={}){
  await f.actor(d,d.requester);
  const requestKey='op_export_'+next().replaceAll('-','');
  const receipt=await call('public.rpc_request_data_export',[requestKey]);
  if(cancel)assert.equal((await call('public.rpc_cancel_data_export',[receipt.receiptId])).status,'CANCELLED');
  const logs=(await db.query("SELECT id::text id,event_type FROM private.marketplace_audit_log WHERE entity_type='SYSTEM' AND entity_id=$1 AND event_type LIKE 'DATA_EXPORT_%' ORDER BY id",[receipt.receiptId])).rows;
  for(const log of logs)await age(RELATIONS[0],log.id,31*DAY);
  return {id:receipt.receiptId,requestKey,logs};
 }
 async function artifact(receipt,account,options={}){
  const id=next(),body='{}';
  await db.query("INSERT INTO private.data_export_artifacts(id,receipt_id,account_id,attempt_number,policy_id,policy_sha256,policy_binding,snapshot_text,byte_length,sha256,md5,object_path,lease_until,artifact_expires_at,snapshot_expires_at,cleanup_not_before,cleanup_deleted,part_sha256) SELECT $1::uuid,$2::uuid,$3::uuid,1,p.id,repeat('1',64),'{}'::jsonb,$4::text,octet_length($4::text),encode(extensions.digest($4::text,'sha256'),'hex'),md5($4::text),$3::uuid::text||'/'||$2::uuid::text||'/'||$1::uuid::text||'.json',clock_timestamp()-interval '1 day',clock_timestamp()-interval '1 day',clock_timestamp()-interval '1 day',clock_timestamp()-interval '1 day',$5::boolean,ARRAY[encode(extensions.digest($4::text,'sha256'),'hex')] FROM private.retention_policy_sets p WHERE retired_at IS NULL",[id,receipt,account,body,options.deleted??false]);
  return id;
 }
 async function activateOpportunityWorker(d,account){
  await f.actor(d,account);
  const need=await value("SELECT jsonb_build_object('service',category,'categoryId',category_id,'revision',revision) value FROM public.needs WHERE id=$1::uuid",[d.need]);
  assert.equal(need.revision,1,'the revision-two negative case starts from the actual revision-one Need');
  const profile=await value("SELECT jsonb_build_object('id',id,'status',profile_status) value FROM public.app_profiles WHERE account_id=$1::uuid AND kind='WORKER'",[account]);
  assert.equal(profile.status,'DRAFT','Auth bootstrap creates a draft Worker, not an admitted push target');
  // Synthetic already-reviewed profile facts, under every original trigger.
  // Activation itself is performed only by the original guarded server writer.
  await db.query("UPDATE public.app_profiles SET skills=ARRAY[$2::text] WHERE id=$1::uuid",[profile.id,need.service]);
  await call('public.rpc_open_worker_ai',[next()]);
  const session=await value("SELECT to_jsonb(s) value FROM private.worker_ai_sessions s JOIN public.ai_conversations c ON c.id=s.conversation_id WHERE s.account_id=$1::uuid AND c.status='OPEN' ORDER BY s.created_at DESC LIMIT 1",[account]);
  assert.equal(session.profile_id,profile.id);assert.equal(session.safety,'ALLOW');
  const catalog=await call('private.taxonomy_catalog_snapshot_v2'),reviewId=next();
  const envelope={reviewId,accountId:account,profileId:profile.id,conversationId:session.conversation_id,
   revision:session.revision,profile:session.candidate,activate:true,canAccept:true,
   classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',
   classificationCatalogVersion:catalog.snapshot.version,classificationCatalogFingerprint:catalog.catalogFingerprint,
   classificationCandidates:[{schema:'CATALOG_PROPOSAL_V2',version:catalog.snapshot.version,
    catalogFingerprint:catalog.catalogFingerprint,action:'REUSE_EXISTING',service:need.service,mode:'REMOTE',categoryId:need.categoryId}],
   reviewedServiceModes:[{service:need.service,mode:'REMOTE'}]};
  const digest=await value("INSERT INTO private.worker_ai_reviews(id,account_id,conversation_id,revision,base_hash,envelope,expires_at) SELECT $1::uuid,$2::uuid,$3::uuid,$4::integer,$5::text,$6::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(($6::jsonb||jsonb_build_object('baseHash',$5::text))::text,'sha256'),'hex')),clock_timestamp()+interval '1 day' RETURNING envelope->>'displayedContentDigest' value",
   [reviewId,account,session.conversation_id,session.revision,session.base_hash,JSON.stringify(envelope)]);
  const previousToken=await value("SELECT coalesce(current_setting('uskoci.profile_mutation',true),'') value");
  await call('private.complete_worker_profile_v1',[profile.id,reviewId,digest]);
  assert.equal(await value("SELECT profile_status value FROM public.app_profiles WHERE id=$1::uuid",[profile.id]),'ACTIVE');
  assert.equal(await value("SELECT worker_dispatch_clock_source='FIRST_ACTIVATION' AND worker_dispatch_eligible_since IS NOT NULL value FROM public.app_profiles WHERE id=$1::uuid",[profile.id]),true,'original activation trigger owns the first eligible clock');
  assert.equal(await value("SELECT coalesce(current_setting('uskoci.profile_mutation',true),'') value"),previousToken,'original writer restores its own mutation context');
  return need.revision;
 }
 async function pushContext(d,{opportunity=false}={}){
  const account=d.workers[0],role='WORKER';
  if(opportunity){
   await f.actor(d,d.requester);await call('public.rpc_cancel_agreement',[d.agreements[0],'Synthetic future opportunity admission']);
   assert.equal(await value('SELECT status value FROM public.needs WHERE id=$1',[d.need]),'SELECTION');
  }
  await f.actor(d,account);
  const needRevision=opportunity?await activateOpportunityWorker(d,account):1;
  await db.query("INSERT INTO public.notification_preferences(user_id,role_context,in_app_enabled,push_enabled,opportunities_enabled,dogovor_enabled,quiet_hours_enabled) VALUES($1,'WORKER',true,true,true,true,false) ON CONFLICT(user_id,role_context) DO UPDATE SET in_app_enabled=true,push_enabled=true,opportunities_enabled=true,dogovor_enabled=true,quiet_hours_enabled=false",[account]);
  const device=await call('public.rpc_set_push_device_owned',[account,'ExpoPushToken[operational_'+next().replaceAll('-','')+']','ANDROID',true,0]);
  assert.equal(device.sessionBound,true);
  const clocks=await value("SELECT jsonb_build_object('expires',clock_timestamp()+interval '1 hour','receipt',clock_timestamp()+interval '2 hours') value");
  const eventType=opportunity?'OPPORTUNITY_AVAILABLE':'MESSAGE_RECEIVED';
  const entityType=opportunity?'NEED':'AGREEMENT',entity=opportunity?d.need:d.agreements[0];
  const dedupe=opportunity?'opp:'+d.need+':'+needRevision+':'+account:'operational-message:'+next();
  if(opportunity){
   await db.query("INSERT INTO public.opportunity_deliveries(worker_account_id,worker_profile_id,need_id,need_revision,match_score,score_components,reason_codes,status,expires_at) SELECT $1::uuid,p.id,$2::uuid,$4::integer,100,'{}'::jsonb,ARRAY[]::text[],'READY',$3::timestamptz FROM public.app_profiles p WHERE p.account_id=$1 AND p.kind='WORKER' ON CONFLICT DO NOTHING",[account,d.need,clocks.receipt,needRevision]);
   assert.equal(await value("SELECT count(*)::int value FROM public.opportunity_deliveries WHERE worker_account_id=$1 AND need_id=$2 AND need_revision=$3::integer AND status IN('READY','SEEN','RESPONDED') AND expires_at>clock_timestamp()",[account,d.need,needRevision]),1);
  }
  const event=await call('private.emit_event',[account,role,eventType,entityType,entity,needRevision,'Operational notification','Synthetic technical delivery body',dedupe,'NORMAL',JSON.stringify({fixture:'operational-retention'}),clocks.receipt]);
  assert.match(event,/^[a-f0-9-]{36}$/);
  const deliveries=(await db.query('SELECT id,channel FROM public.notification_deliveries WHERE event_id=$1 ORDER BY channel',[event])).rows;
  const delivery=deliveries.find(x=>x.channel==='PUSH').id,inApp=deliveries.find(x=>x.channel==='IN_APP').id;
  assert.equal((await row('public.notification_deliveries',delivery)).state,'CREATED');
  return {d,account,role,device,clocks,event,delivery,inApp,dedupe,opportunity};
 }
 function admissionArgs(context,id,authorization){
  const common=[id,authorization,context.account];
  if(!context.opportunity)common.push(context.role);
  return [...common,context.event,context.delivery,context.device.id,context.device.revision,context.d.sessions[context.account],context.clocks.expires,context.clocks.receipt];
 }
 async function admit(context,{id=next(),authorization=next()}={}){
  const args=admissionArgs(context,id,authorization);
  const name=context.opportunity?'private.admit_push_opportunity_single_target_v1':'private.admit_push_single_target_v1';
  const result=await call(name,args);assert.equal(result.kind,'ADMITTED');
  return {...context,id,authorization,args,name,result};
 }
 async function retireHistorical(shot,seconds=31*DAY){
  assert.equal(await call('private.revoke_push_single_target_v1',[shot.id]),true);
  await db.query("UPDATE public.notification_push_attempts SET created_at=clock_timestamp()-make_interval(secs=>$2::integer),single_target_claimed_at=clock_timestamp()-make_interval(secs=>$2::integer),single_target_admission=jsonb_set(jsonb_set(single_target_admission,'{expiresAt}',to_jsonb((single_target_admission->>'expiresAt')::timestamptz-make_interval(secs=>$2::integer))),'{receiptDeadline}',to_jsonb((single_target_admission->>'receiptDeadline')::timestamptz-make_interval(secs=>$2::integer))) WHERE id=$1",[shot.id,seconds]);
  const before=await row('public.notification_push_attempts',shot.id);
  const args=[...shot.args];args[args.length-2]=before.single_target_admission.expiresAt;args[args.length-1]=before.single_target_admission.receiptDeadline;
  return {...shot,args,before,inputSha256:await value("SELECT encode(extensions.digest(single_target_admission::text,'sha256'),'hex') value FROM public.notification_push_attempts WHERE id=$1",[shot.id])};
 }
 async function operator(d){
  const account=d.requester;await auth(null,'service_role');
  const revision=await value('SELECT coalesce((SELECT revision FROM private.support_operator_grants_v5 WHERE singleton),0) value');
  const grant=await call('public.rpc_support_set_operator_service_v5',[account,true,revision,next()]);
  await f.actor(d,account);
  await call('public.rpc_support_inbox_v5',[account,'OPERATOR',null]);
  const original=await value("SELECT to_jsonb(t) value FROM private.support_operator_audit_v5 t WHERE actor_account_id=$1 AND action='INBOX_OPERATOR' ORDER BY created_at DESC,id DESC LIMIT 1",[account]);
  assert.ok(original);return {account,grant,original};
 }
 async function historicalAccess(original,seconds=91*DAY){
  const id=next();
  // Only the clock/id are historical fixture values. No UPDATE, trigger
  // suppression or mutable authorization flag bypasses support immutability.
  await db.query("INSERT INTO private.support_operator_audit_v5(id,actor_account_id,action,case_id,grant_revision,created_at) VALUES($1,$2,$3,$4,$5,clock_timestamp()-make_interval(secs=>$6::integer))",[id,original.actor_account_id,original.action,original.case_id,original.grant_revision,seconds]);
  return id;
 }
 async function restore(){
  await sourceOff();const finalSourceReady=await call('private.retention_ai_source_ready');
  await db.exec('ROLLBACK TO SAVEPOINT before_operational_retention');
  assert.deepEqual(normalize(await capture(db)),normalize(baseline844),'exact corrected CORE844 catalog restored');
  const rollback=await f.counts();assert.equal(rollback.functions,844);assert.equal(rollback.relations,170);
  const ancestorRollback=await f.restore({sourceAlreadyRestored:true});
  return {finalSourceReady,rollback:{...rollback,fullCatalogRestored:true},ancestorRollback};
 }
 return {...f,base:f,review,before,after,baseline844,projections,setContract,sourceOff,sourceOn,row,candidate,apply,sweep,expectError,age,audit,exportRequest,artifact,pushContext,admissionArgs,admit,retireHistorical,operator,historicalAccess,restore};
}
module.exports={prepare,CONTRACTS,RELATIONS,DAY,next,normalize};
