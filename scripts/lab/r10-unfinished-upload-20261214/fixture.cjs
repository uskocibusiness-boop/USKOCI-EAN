'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const base = require('../r10-agreement-content-20261214/fixture.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const review = JSON.parse(fs.readFileSync(path.join(__dirname, 'review-input.json'), 'utf8'));
const SQL_FILES = ['schema.sql','new-functions.sql','upload-rpcs.sql','integrations.sql','export.sql','grants.sql'];
const CONTRACT = Object.freeze({
 schemaVersion:1,adapterVersion:'R53_UNFINISHED_UPLOAD_V1',dataset:'MEDIA_UPLOAD_UNFINISHED',
 dataClass:'MEDIA_OBJECTS',action:'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
 trigger:'SERVER_UPLOAD_ADMISSION',retentionSeconds:86400,scope:'PROCESSING_STAGED_ONLY',
});
const SHAPES = ['TASK','AVATAR','PRIVATE_PHOTO','PRIVATE_VOICE','GROUP_PHOTO','GROUP_VOICE'];
const RELATIONS = {
 TASK:'private.owned_media_assets',AVATAR:'private.owned_media_assets',
 PRIVATE_PHOTO:'private.agreement_photo_uploads_v5',PRIVATE_VOICE:'private.agreement_voice_uploads_v1',
 GROUP_PHOTO:'private.group_media_uploads_v5',GROUP_VOICE:'private.group_media_uploads_v5',
};
let serial = 980000;
const next = () => base.id(++serial);
const normalize = input => {const v=JSON.parse(JSON.stringify(input));for(const k of ['captured_at','transaction_read_only','normalized_sections'])delete v[k];return v;};
async function prepare(existingDb = null) {
 for(const [file,expected] of Object.entries(review.sqlGitBlobs)){
  assert.equal(base.gitBlob(fs.readFileSync(path.join(__dirname,file))),expected,file+' reviewed source');
 }
 assert.equal(base.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-agreement-content-20261214/fixture.cjs'))),review.preimage.fixtureGitBlob,'same frozen812 fixture and managed Storage context');
 for(const [file,expected] of Object.entries(review.preimage.sqlGitBlobs)){
  assert.equal(base.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-agreement-content-20261214',file))),expected,'frozen812 '+file);
 }
 assert.equal(base.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-agreement-content-20261214/review-input.json'))),review.preimage.reviewInputGitBlob,'frozen812 review authority');
 assert.equal(base.gitBlob(fs.readFileSync(path.join(__dirname,'../r10-agreement-content-20261214/native-db.cjs'))),review.preimage.nativeAdapterGitBlob,'same declared native transport');

 const f = await base.prepare(existingDb);
 const {db,value,call,auth}=f;
 // Close the ancestor fixture's exact temporary812 source admission before
 // recording the preimage. No change to that frozen package is made.
 await call('pg_temp.o10_restore_source');
 const baseline812=await capture(db),before=await f.counts();
 assert.equal(before.functions,812);assert.equal(before.relations,170);assert.equal(before.tables,160);
 assert.equal(await call('private.retention_ai_source_ready'),false);
 await db.exec('SAVEPOINT before_unfinished_upload');
 for(const file of SQL_FILES)await db.exec(fs.readFileSync(path.join(__dirname,file),'utf8'));
 const after=await f.counts();assert.equal(after.functions,827);assert.equal(after.relations,170);assert.equal(after.tables,160);

 async function setContract(contract){
  await db.query("UPDATE private.retention_policy_sets SET retention_execution=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('unfinishedUpload',$1::jsonb) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id",[JSON.stringify(contract)]);
 }
 await setContract(CONTRACT);
 await db.exec("UPDATE private.retention_policy_sets SET export_delivery=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(export_delivery-'contentSha256')||jsonb_build_object('projectionSha256',private.data_export_projection_sha_v5(),'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key') FROM jsonb_array_elements(private.data_export_dataset_catalog())x)) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id");
 assert.ok(await call('private.retention_upload_binding'));
 assert.ok(await call('private.data_export_policy_binding'));
 const reader=f.legacyEvent.requester;
 await f.actor(f.legacyEvent,reader);
 const disabled=await call('public.rpc_get_retention_execution_status');
 assert.equal(disabled.engineVersion,'R10_RETENTION_V5');assert.equal(disabled.executionAdmitted,false);
 assert.ok(disabled.datasets.every(d=>d.ready===false));
 const beforeAdmission=await call('private.claim_upload_retention_job');
 assert.deepEqual(beforeAdmission,{kind:'NOT_READY',code:'SOURCE_NOT_READY'});
 await call('pg_temp.o10_enable_source');
 await db.exec('UPDATE private.closure_erasure_source_v5 SET sha256=private.closure_source_digest_v5() WHERE singleton;');
 const enabled=await call('public.rpc_get_retention_execution_status');
 assert.equal(enabled.executionAdmitted,true);assert.equal(enabled.datasets.length,5);
 assert.ok(enabled.datasets.every(d=>d.ready===true));
 const projections={
  retentionReaderAccountId:reader,retentionStatusDisabled:disabled,retentionStatusEnabled:enabled,
  enabledScope:'ROLLBACK_ONLY_EXACT_SOURCE_AND_SYNTHETIC_POLICY_FIXTURE',
  uploads:[],ownExports:[],
 };
 async function solo(){
  const account=next(),session=next();
  await call('pg_temp.o10_account',[account]);
  await db.query('INSERT INTO auth.sessions(id,user_id) VALUES($1,$2)',[session,account]);
  return {requester:account,workers:[account],sessions:{[account]:session},agreements:[],group:null};
 }
 async function conversation(owner){
  const id=next();
  await auth(owner,'service_role');
  await db.query("INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version) VALUES($1,$2,'NEED_INTAKE','OPEN','NEED_FACT_V2')",[id,owner]);
  return id;
 }
 async function upload(d,shape,options={}){
  assert.ok(SHAPES.includes(shape));
  const owner=options.owner||d.workers[0],assetId=next(),key=next(),attemptId=next();
  const owned=shape==='TASK'||shape==='AVATAR',grouped=shape.startsWith('GROUP'),kind=shape.endsWith('VOICE')?'VOICE':'PHOTO';
  const relation=RELATIONS[shape],inputSha='a'.repeat(64),outputSha=kind==='VOICE'?inputSha:'b'.repeat(64);
  const inputBytes=100,outputBytes=kind==='VOICE'?100:80,inputType=kind==='VOICE'?'audio/mp4':'image/png';
  const state=options.state||'PROCESSING',staged=['STAGED','READY'].includes(state);
  const dispatchState=options.dispatchState||(state==='READY'?'SETTLED':options.objectPresent?'DISPATCHING':'NOT_DISPATCHED');
  const dispatchOutcome=dispatchState==='SETTLED'?'STORED':null;
  const admittedAt=Object.hasOwn(options,'admittedAt')?options.admittedAt:
   await value("SELECT (clock_timestamp()-($1::integer*interval '1 second'))::text value",[options.ageSeconds??86410]);
  const namespace=owned?'v5':grouped?(kind==='VOICE'?'group-voice-v5':'group-photo-v5'):(kind==='VOICE'?'agreement-voice-v1':'agreement-v5');
  const objectPath=staged?owner+'/'+namespace+'/'+assetId+'/'+outputSha+(kind==='VOICE'?'.m4a':'.jpg'):null;
  const bucket=kind==='VOICE'?'agreement-voice':'profile-media';
  const parent=shape==='TASK'?(options.conversationId||await conversation(owner)):shape==='AVATAR'?
   await value("SELECT id value FROM public.app_profiles WHERE account_id=$1 AND kind='REQUESTER'",[owner]):
   grouped?d.group:d.agreements[0];
  assert.ok(parent,'synthetic upload has a real authorized parent');
  await f.actor(d,owner,'service_role');
  if(owned){
   await db.query("INSERT INTO private.owned_media_assets(id,account_id,scope,conversation_id,profile_id,client_request_id,attempt_id,input_sha256,input_bytes,input_type,state,selected,dispatch_state,dispatch_outcome,avatar_source_marker,sanitized_sha256,storage_path,width,height,byte_size,created_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,true,$12,$13,$14,$15,$16,$17,$18,$19,$20)",
    [assetId,owner,shape,shape==='TASK'?parent:null,shape==='AVATAR'?parent:null,key,attemptId,inputSha,inputBytes,inputType,state,dispatchState,dispatchOutcome,shape==='AVATAR'?'c'.repeat(64):null,staged?outputSha:null,objectPath,staged?20:null,staged?20:null,staged?outputBytes:null,admittedAt]);
  }else if(grouped){
   await db.query("INSERT INTO private.group_media_uploads_v5(id,group_id,account_id,client_request_id,attempt_id,kind,state,input_sha256,input_bytes,input_type,sanitized_sha256,storage_path,width,height,duration_ms,byte_size,dispatch_state,dispatch_outcome,dispatch_deadline,admitted_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,CASE WHEN $17='NOT_DISPATCHED' THEN NULL ELSE clock_timestamp()+interval '60 seconds' END,$19)",
    [assetId,parent,owner,key,attemptId,kind,state,inputSha,inputBytes,inputType,staged?outputSha:null,objectPath,staged&&kind==='PHOTO'?20:null,staged&&kind==='PHOTO'?20:null,staged&&kind==='VOICE'?2500:null,staged?outputBytes:null,dispatchState,dispatchOutcome,admittedAt]);
  }else if(kind==='PHOTO'){
   await db.query("INSERT INTO private.agreement_photo_uploads_v5(id,account_id,agreement_id,agreement_version,client_request_id,attempt_id,state,input_sha256,input_bytes,input_type,admitted_at,sanitized_sha256,storage_path,width,height,byte_size,dispatch_state,dispatch_outcome) VALUES($1,$2,$3,1,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17)",
    [assetId,owner,parent,key,attemptId,state,inputSha,inputBytes,inputType,admittedAt,staged?outputSha:null,objectPath,staged?20:null,staged?20:null,staged?outputBytes:null,dispatchState,dispatchOutcome]);
  }else{
   await db.query("INSERT INTO private.agreement_voice_uploads_v1(id,account_id,agreement_id,agreement_version,client_request_id,attempt_id,state,input_sha256,input_bytes,input_type,admitted_at,validated_sha256,storage_path,byte_size,duration_ms,dispatch_state,dispatch_outcome) VALUES($1,$2,$3,1,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16)",
    [assetId,owner,parent,key,attemptId,state,inputSha,inputBytes,inputType,admittedAt,staged?outputSha:null,objectPath,staged?outputBytes:null,staged?2500:null,dispatchState,dispatchOutcome]);
  }
  const item={d,shape,owner,assetId,key,attemptId,kind,owned,grouped,relation,parent,inputSha,inputBytes,inputType,outputSha,outputBytes,objectPath,bucket,admittedAt};
  if(options.objectPresent)await insertObject(item);
  return item;
 }
 async function insertObject(item){
  assert.ok(item.objectPath);
  await db.query('INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES($1,$2,$3,$4)',
   [item.bucket,item.objectPath,item.owner,JSON.stringify({size:item.outputBytes,mimetype:item.kind==='VOICE'?'audio/mp4':'image/jpeg'})]);
 }
 async function row(item){return call('private.retention_upload_document',[item.relation,item.assetId]);}
 async function candidate(item){return call('private.retention_upload_candidate',[item.relation,item.assetId]);}
 async function producer(item,operation,input={},key=item.key){
  await f.actor(item.d,item.owner,'service_role');
  if(item.owned){
   if(operation==='CLAIM')return call('public.rpc_claim_media_upload_service',[item.owner,item.shape,item.parent,key,input.sha256??item.inputSha,input.byteSize??item.inputBytes,input.contentType??item.inputType]);
   if(operation==='READ'){await f.actor(item.d,item.owner);return call('public.rpc_read_media_upload',[key]);}
   if(operation==='STAGE')return call('public.rpc_stage_media_upload_service',[item.owner,item.assetId,item.attemptId,item.outputSha,20,20,item.outputBytes]);
   if(operation==='DISPATCH')return call('public.rpc_dispatch_media_upload_service',[item.owner,item.assetId,item.attemptId]);
   if(operation==='SETTLE')return call('public.rpc_settle_media_upload_service',[item.owner,item.assetId,item.outputSha,'STORED']);
   if(operation==='COMPLETE')return call('public.rpc_complete_media_upload_service',[item.owner,item.assetId,item.outputSha]);
   if(operation==='FAIL')return call('public.rpc_fail_media_upload_service',[item.owner,item.assetId,item.attemptId]);
   throw new Error('Unsupported owned operation '+operation);
  }
  const name=item.grouped?'public.rpc_group_media_upload_service_v5':
   item.kind==='PHOTO'?'public.rpc_agreement_photo_upload_service_v5':'public.rpc_agreement_voice_upload_service_v1';
  let payload=input;
  if(operation==='CLAIM')payload={...(item.grouped?{kind:item.kind}:{}),sha256:item.inputSha,byteSize:item.inputBytes,contentType:item.inputType,...input};
  if(operation==='STAGE')payload={attemptId:item.attemptId,sha256:item.outputSha,byteSize:item.outputBytes,...(item.kind==='PHOTO'?{width:20,height:20}:{durationMs:2500}),...input};
  if(operation==='SETTLE')payload={sha256:item.outputSha,outcome:'STORED',...input};
  return item.grouped?call(name,[item.owner,item.d.sessions[item.owner],item.parent,key,operation,JSON.stringify(payload)]):
   call(name,[item.owner,item.d.sessions[item.owner],operation,item.parent,1,key,JSON.stringify(payload)]);
 }
 async function claim(owner){
  await auth(owner,'service_role');return call('private.claim_upload_retention_job',[owner]);
 }
 async function execute(job){await auth(null,'service_role');return call('public.rpc_execute_retention_job',[job.jobId,job.attemptId]);}
 async function again(job,owner){
  await db.query("UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=$1",[job.jobId]);
  return claim(owner);
 }
 async function claimFor(item){
  const job=await claim(item.owner);assert.equal(job.kind,'CLAIMED');
  assert.equal(await value('SELECT media_asset_id value FROM private.retention_jobs WHERE id=$1',[job.jobId]),item.assetId);
  return job;
 }
 async function retire(item){
  const job=await claimFor(item),result=await execute(job);
  return {job,result};
 }
 async function storageAction(item){
  return value('SELECT private.retention_storage_document(a,j) value FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id WHERE j.media_relation=$1 AND j.media_asset_id=$2',[item.relation,item.assetId]);
 }
 async function verifyStorage(item){
  await auth(null,'service_role');
  const action=await storageAction(item);assert.ok(action);
  const dispatched=await call('public.rpc_dispatch_retention_storage_action_service',[action.jobId,action.actionId,action.attemptId]);
  assert.equal(dispatched.admitted,true);
  await f.deleteStorageMetadata(action.bucket,action.objectPath);
  const verified=await call('public.rpc_complete_retention_storage_action_service',[action.jobId,action.actionId,action.attemptId,'STORAGE_OBJECT_ABSENT']);
  assert.equal(verified.state,'VERIFIED');return verified;
 }
 async function projectionsFor(item,phase){
  const read=await producer(item,'READ'),claim=await producer(item,'CLAIM');
  const entry={shape:item.shape,phase,accountId:item.owner,clientRequestId:item.key,assetId:item.assetId,
   conversationId:item.shape==='TASK'?item.parent:null,profileId:item.shape==='AVATAR'?item.parent:null,
   agreementId:!item.owned&&!item.grouped?item.parent:null,agreementVersion:!item.owned&&!item.grouped?1:null,
   groupId:item.grouped?item.parent:null,kind:item.kind,read,claim};
  projections.uploads.push(entry);return entry;
 }
 async function restore({sourceAlreadyRestored=false}={}){
  assert.equal(typeof sourceAlreadyRestored,'boolean','explicit nested source lifecycle');
  if(sourceAlreadyRestored){
   assert.equal(await value('SELECT count(*)::integer value FROM pg_temp.o10_fixture_source'),0,'nested caller already consumed its exact source admission');
  }else await call('pg_temp.o10_restore_source');
  const finalSourceReady=await call('private.retention_ai_source_ready');assert.equal(finalSourceReady,false);
  await db.exec('ROLLBACK TO SAVEPOINT before_unfinished_upload');
  assert.deepEqual(normalize(await capture(db)),normalize(baseline812),'exact812 catalog restored including new columns/indexes/triggers/routines/ACL');
  const rollback=await f.counts();assert.equal(rollback.functions,812);assert.equal(rollback.relations,170);
  await db.exec('ROLLBACK TO SAVEPOINT before_successor');
  assert.deepEqual(normalize(await capture(db)),normalize(f.baseline),'original qualified797 baseline restored through ancestor savepoint');
  const ancestorRollback=await f.counts();assert.equal(ancestorRollback.functions,797);assert.equal(ancestorRollback.relations,170);
  await db.exec('ROLLBACK');
  return {finalSourceReady,rollback:{...rollback,fullCatalogRestored:true},ancestorRollback:{...ancestorRollback,fullCatalogRestored:true}};
 }
 return {...f,base:f,review,before,after,baseline812,projections,setContract,solo,conversation,upload,insertObject,row,candidate,producer,
  claim,execute,again,claimFor,retire,storageAction,verifyStorage,projectionsFor,restore};
}
module.exports={prepare,CONTRACT,SHAPES,RELATIONS,next,normalize};
