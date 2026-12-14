'use strict';
// The existing local HTTP driver supplies the owned runtime and real Auth
// sessions. Historical incomplete records are explicit constrained SQL fixture
// inputs. All bytes enter and leave through actual Storage/worker HTTP.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {absentEnvelope}=require('../../need-retention-20261213/native-rehearsal/local-http-need-retention.cjs');
const ROOT=path.resolve(__dirname,'../../../..');
const POLICY='00000000-0000-4000-8000-00000000fc02';
const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/;
const HASH=/^[a-f0-9]{64}$/;
const SHAPES=['TASK','AVATAR','PRIVATE_PHOTO','PRIVATE_VOICE','GROUP_PHOTO','GROUP_VOICE'];
const RELATIONS={TASK:'private.owned_media_assets',AVATAR:'private.owned_media_assets',
 PRIVATE_PHOTO:'private.agreement_photo_uploads_v5',PRIVATE_VOICE:'private.agreement_voice_uploads_v1',
 GROUP_PHOTO:'private.group_media_uploads_v5',GROUP_VOICE:'private.group_media_uploads_v5'};
const CONTRACT=Object.freeze({schemaVersion:1,adapterVersion:'R53_UNFINISHED_UPLOAD_V1',
 dataset:'MEDIA_UPLOAD_UNFINISHED',dataClass:'MEDIA_OBJECTS',action:'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
 trigger:'SERVER_UPLOAD_ADMISSION',retentionSeconds:86400,scope:'PROCESSING_STAGED_ONLY'});
const PRIVATE=['source_scope','mutation_certificate','result','updated_at'];
const METADATA=['id','account_id','conversation_id','dataset','status','attempt_id','attempt_number','lease_until',
 'policy_id','policy_sha256','source_sha256','due_at','next_attempt_at','last_code','created_at','need_id','phase',
 'agreement_id','group_id','media_relation','media_asset_id'].sort();
const COLUMNS=[...METADATA,...PRIVATE].sort();
const sql=v=>v===null?'NULL':typeof v==='number'?String(v):typeof v==='boolean'?String(v):"'"+String(v).replaceAll("'","''")+"'";
const sha=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const need=(v,code)=>{if(!v)throw new Error('UNFINISHED_NATIVE_HTTP_'+code);};
const metadata=alias=>`to_jsonb(${alias})-ARRAY[${PRIVATE.map(sql).join(',')}]`;

function admitReceipts(rows){
 need(Array.isArray(rows)&&rows.length===6&&new Set(rows.map(r=>r.id)).size===6,'EXACT_SIX_RECEIPTS');
 for(const row of rows){
  need(row&&typeof row==='object'&&!Array.isArray(row)&&JSON.stringify(Object.keys(row).sort())===JSON.stringify(METADATA)
   &&['id','account_id','attempt_id','policy_id','media_asset_id'].every(k=>UUID.test(row[k]))
   &&row.dataset==='MEDIA_UPLOAD_UNFINISHED'&&row.phase==='RETENTION_END'&&row.status==='SUCCEEDED'
   &&row.conversation_id===null&&row.need_id===null&&row.agreement_id===null&&row.group_id===null
   &&Object.values(RELATIONS).includes(row.media_relation)&&Number.isInteger(row.attempt_number)&&row.attempt_number>=2
   &&HASH.test(row.policy_sha256)&&HASH.test(row.source_sha256)
   &&['lease_until','due_at','created_at'].every(k=>typeof row[k]==='string'&&Number.isFinite(Date.parse(row[k])))
   &&row.last_code===null&&row.next_attempt_at===null,'EXACT_TERMINAL_METADATA');
 }
 need(new Set(rows.map(r=>r.account_id)).size===1&&new Set(rows.map(r=>r.media_asset_id)).size===6,'OWNED_DISTINCT_UPLOAD_RECEIPTS');
 return Object.freeze(rows.map(r=>Object.freeze({...r})));
}
function unfinishedClosureReadbackSQL(expected){
 const rows=admitReceipts(expected);
 return `WITH expected AS(SELECT value metadata FROM jsonb_array_elements(${sql(JSON.stringify(rows))}::jsonb)),
 jobs AS(SELECT * FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED')
 SELECT jsonb_build_object('unfinishedUploadJobs',(SELECT count(*) FROM jobs),
 'unfinishedUploadStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
 'unfinishedUploadReceiptShape',jsonb_build_object(
 'knownColumns',(SELECT array_agg(attname::text ORDER BY attname)=ARRAY[${COLUMNS.map(sql).join(',')}]
  FROM pg_attribute WHERE attrelid='private.retention_jobs'::regclass AND attnum>0 AND NOT attisdropped),
 'metadataMatches',(SELECT count(*) FROM jobs j JOIN expected x ON ${metadata('j')}=x.metadata),
 'redacted',(SELECT count(*) FROM jobs WHERE source_scope IS NULL AND mutation_certificate IS NULL AND result='{"erasedBy":"AF-D22"}'::jsonb),
 'canonicalOffenders',(SELECT count(*) FROM jobs j LEFT JOIN private.closure_executions_v5 e
   ON e.account_id=j.account_id AND e.state='CLOSED' WHERE e.account_id IS NULL
   OR private.closure_redaction_patch_v5('private.retention_jobs',to_jsonb(j),j.account_id,e.generation) IS NOT NULL),
 'ownerClosed',(SELECT count(DISTINCT j.account_id) FROM jobs j JOIN private.closure_executions_v5 e
  ON e.account_id=j.account_id AND e.state='CLOSED')))`;
}
function assertUnfinishedClosureReadback(value){
 const r=value?.unfinishedUploadReceiptShape;
 need(value?.unfinishedUploadJobs===6&&value.unfinishedUploadStorageActions===0&&value.storageObjects===0
  &&r?.knownColumns===true&&r.metadataMatches===6&&r.redacted===6&&r.canonicalOffenders===0&&r.ownerClosed===1,
 'EXACT_CANONICAL_CLOSURE_RECEIPTS');
}
function insertSQL(item,photo,voice,conversationId,profileId,context){
 const {shape,id,owner,key,attempt,objectPath}=item,owned=['TASK','AVATAR'].includes(shape),grouped=shape.startsWith('GROUP_'),isVoice=shape.endsWith('VOICE');
 const data=isVoice?voice:photo,hash=data.sha256,bytes=data.byteLength,mime=isVoice?'audio/mp4':'image/jpeg';
 const clock="clock_timestamp()-interval '25 hours'";
 let columns,values,tail='';
 if(owned){
  columns=['id','account_id','scope','conversation_id','profile_id','client_request_id','attempt_id','input_sha256','input_bytes','input_type','state','selected','dispatch_state','dispatch_outcome','avatar_source_marker','sanitized_sha256','storage_path','width','height','byte_size','created_at'];
  values=[id,owner,shape,shape==='TASK'?conversationId:null,shape==='AVATAR'?profileId:null,key,attempt,hash,bytes,mime,'STAGED',true,'DISPATCHING',null,shape==='AVATAR'?'c'.repeat(64):null,hash,objectPath,data.width,data.height,bytes];
 }else if(grouped){
  columns=['id','group_id','account_id','client_request_id','attempt_id','kind','state','input_sha256','input_bytes','input_type','sanitized_sha256','storage_path','width','height','duration_ms','byte_size','dispatch_state','dispatch_outcome','dispatch_deadline','admitted_at'];
  values=[id,context.groupId,owner,key,attempt,isVoice?'VOICE':'PHOTO','STAGED',hash,bytes,mime,hash,objectPath,isVoice?null:data.width,isVoice?null:data.height,isVoice?data.durationMs:null,bytes,'DISPATCHING',null];
  tail="clock_timestamp()+interval '60 seconds',";
 }else if(isVoice){
  columns=['id','account_id','agreement_id','agreement_version','client_request_id','attempt_id','state','input_sha256','input_bytes','input_type','validated_sha256','storage_path','byte_size','duration_ms','dispatch_state','dispatch_outcome','admitted_at'];
  values=[id,owner,context.privateAgreementId,1,key,attempt,'STAGED',hash,bytes,mime,hash,objectPath,bytes,data.durationMs,'DISPATCHING',null];
 }else{
  columns=['id','account_id','agreement_id','agreement_version','client_request_id','attempt_id','state','input_sha256','input_bytes','input_type','sanitized_sha256','storage_path','width','height','byte_size','dispatch_state','dispatch_outcome','admitted_at'];
  values=[id,owner,context.privateAgreementId,1,key,attempt,'STAGED',hash,bytes,mime,hash,objectPath,data.width,data.height,bytes,'DISPATCHING',null];
 }
 need(columns.length===values.length+(grouped?2:1),'SEED_COLUMNS_EXACT');
 return `INSERT INTO ${RELATIONS[shape]}(${columns.join(',')})VALUES(${values.map(sql).join(',')},${tail}${clock});
 SELECT jsonb_build_object('candidate',private.retention_upload_candidate(${sql(RELATIONS[shape])},${sql(id)}),
 'state',(SELECT state FROM ${RELATIONS[shape]} WHERE id=${sql(id)}));`;
}

async function qualifyUnfinishedStorage({execute,request,media,serviceRPC,record,targetSQL,owner,context,photoTarget,voiceTarget}){
 need([execute,request,media,serviceRPC,record].every(f=>typeof f==='function')&&typeof targetSQL==='string'&&targetSQL.trim()
  &&UUID.test(owner)&&['needId','groupId','privateAgreementId'].every(k=>UUID.test(context?.[k]))
  &&UUID.test(photoTarget?.assetId)&&UUID.test(voiceTarget?.assetId),'EXISTING_OWNED_CONTEXT_REQUIRED');
 const claims=sql(JSON.stringify({sub:owner,role:'service_role'}));
 const run=text=>execute(`BEGIN;SET LOCAL search_path=pg_catalog;SET LOCAL timezone='UTC';SET LOCAL statement_timeout='120s';
  DO $owned$ BEGIN ${targetSQL} END $owned$;SELECT set_config('request.jwt.claims',${claims},true);
  ${text} SET CONSTRAINTS ALL IMMEDIATE;COMMIT;`).at(-1);
 const before=run(`SELECT jsonb_build_object('policy',retention_execution,'ready',private.retention_ai_source_ready(),
  'jobs',(SELECT count(*) FROM private.retention_jobs WHERE dataset='MEDIA_UPLOAD_UNFINISHED'),
  'pending',(SELECT count(*) FROM private.retention_storage_actions WHERE state<>'VERIFIED'))
 FROM private.retention_policy_sets WHERE id=${sql(POLICY)};`);
 need(before?.ready===true&&before.jobs===0&&before.pending===0&&before.policy?.adapterVersion==='P3_AI_ABANDONED_UNBOUND_V1'
  &&!Object.hasOwn(before.policy,'unfinishedUpload'),'EMPTY_UNFINISHED_SOURCE_BOUNDARY');
 const photoBytes=Buffer.from(await(await media('requester','group-media-read',photoTarget)).arrayBuffer());
 const voiceBytes=Buffer.from(await(await media('requester','agreement-voice-read',voiceTarget)).arrayBuffer());
 const source=run(`SELECT jsonb_build_object(
  'photo',(SELECT jsonb_build_object('sha256',sanitized_sha256,'byteLength',byte_size,'width',width,'height',height)
    FROM private.group_media_uploads_v5 WHERE id=${sql(photoTarget.assetId)} AND kind='PHOTO' AND state='READY'),
  'voice',(SELECT jsonb_build_object('sha256',validated_sha256,'byteLength',byte_size,'durationMs',duration_ms)
    FROM private.agreement_voice_uploads_v1 WHERE id=${sql(voiceTarget.assetId)} AND state='READY'),
  'profileId',(SELECT id FROM public.app_profiles WHERE account_id=${sql(owner)} AND kind='REQUESTER'));`);
 need(source?.photo?.sha256===sha(photoBytes)&&source.photo.byteLength===photoBytes.length
  &&source.voice?.sha256===sha(voiceBytes)&&source.voice.byteLength===voiceBytes.length
  &&Number.isInteger(source.photo.width)&&Number.isInteger(source.photo.height)&&Number.isInteger(source.voice.durationMs)
  &&UUID.test(source.profileId),'ACTUAL_PROTECTED_SOURCE_BYTES');
 const conversationId=crypto.randomUUID(),items=[],jobs=[];
 let expectedReceipts;
 const maintenance=async maxSteps=>{
  const value=await(await request(null,'/functions/v1/uskoci-account-closure-worker',
   {service:true,body:{action:'maintenance',maxSteps}})).json();
  need(value?.kind==='MAINTENANCE_CHECKED'&&value.retention?.notReady===false&&value.retention.blocked===0,'ACTUAL_WORKER_RETENTION');
  return value.retention;
 };
 const actualBytes=async item=>{
  const response=await request(null,`/storage/v1/object/${item.bucket}/${item.objectPath}`,{service:true,method:'GET'});
  const bytes=Buffer.from(await response.arrayBuffer());
  need(bytes.length===item.byteLength&&sha(bytes)===item.sha256,'ACTUAL_OBJECT_BYTES');bytes.fill(0);
 };
 try{
  const configured=run(`DO $policy$ DECLARE old jsonb:=${sql(JSON.stringify(before.policy))}::jsonb;next jsonb;BEGIN
   IF(SELECT retention_execution FROM private.retention_policy_sets WHERE id=${sql(POLICY)}) IS DISTINCT FROM old
    OR private.retention_ai_source_ready() IS DISTINCT FROM true THEN RAISE EXCEPTION 'UNFINISHED_NATIVE_HTTP_SOURCE_CHANGED';END IF;
   next:=(old-'contentSha256')||jsonb_build_object('unfinishedUpload',${sql(JSON.stringify(CONTRACT))}::jsonb);
   UPDATE private.retention_policy_sets SET retention_execution=next||jsonb_build_object('contentSha256',
    encode(extensions.digest(next::text,'sha256'),'hex')) WHERE id=${sql(POLICY)};
   IF private.retention_upload_binding() IS NULL THEN RAISE EXCEPTION 'UNFINISHED_NATIVE_HTTP_BINDING_MISSING';END IF;
   END $policy$;INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
    VALUES(${sql(conversationId)},${sql(owner)},'NEED_INTAKE','OPEN','NEED_FACT_V2');
   SELECT jsonb_build_object('configured',true);`);
  need(configured?.configured===true,'ORIGINAL_POLICY_CONFIGURED');
  for(const shape of SHAPES){
   const id=crypto.randomUUID(),isVoice=shape.endsWith('VOICE'),data=isVoice?source.voice:source.photo;
   const namespace=['TASK','AVATAR'].includes(shape)?'v5':shape==='PRIVATE_PHOTO'?'agreement-v5':shape==='PRIVATE_VOICE'?'agreement-voice-v1':isVoice?'group-voice-v5':'group-photo-v5';
   const item={shape,id,owner,key:crypto.randomUUID(),attempt:crypto.randomUUID(),bucket:isVoice?'agreement-voice':'profile-media',
    objectPath:owner+'/'+namespace+'/'+id+'/'+data.sha256+(isVoice?'.m4a':'.jpg'),sha256:data.sha256,byteLength:data.byteLength};
   const seeded=run(insertSQL(item,source.photo,source.voice,conversationId,source.profileId,context));
   need(seeded?.state==='STAGED'&&seeded.candidate?.due===true&&seeded.candidate.assetId===id
    &&seeded.candidate.accountId===owner&&seeded.candidate.objectPath===item.objectPath
    &&Date.parse(seeded.candidate.dueAt)-Date.parse(seeded.candidate.admittedAt)===86400000,'EXACT_HISTORICAL_ADMISSION');
   const uploaded=await request(null,`/storage/v1/object/${item.bucket}/${item.objectPath}`,
    {service:true,binary:true,body:isVoice?voiceBytes:photoBytes,headers:{'Content-Type':isVoice?'audio/mp4':'image/jpeg','x-upsert':'false'},statuses:[200,201]});
   await uploaded.body?.cancel();await actualBytes(item);items.push(item);
  }
  record('unfinishedUploadSixActualStorageObjects',{forms:SHAPES,actualStorageUploads:6,physicalByteRoundtrips:6,
   syntheticHistoricalAdmissionRows:6,sourceClockSeconds:86400,uploadClocksUpdated:false,triggersDisabled:false});
  for(let n=0;n<6;n++){
   const job=run(`SELECT private.claim_upload_retention_job(${sql(owner)});`);
   need(job?.kind==='CLAIMED'&&job.dataset==='MEDIA_UPLOAD_UNFINISHED'&&UUID.test(job.jobId)&&UUID.test(job.attemptId),'ACTUAL_CLAIM');
   const result=await serviceRPC('rpc_execute_retention_job',{p_job_id:job.jobId,p_attempt_id:job.attemptId});
   need(result?.status==='WAITING'&&result.code==='STORAGE_PENDING'&&result.storagePending===true
    &&result.mediaRecordMinimized===false&&result.receiptPreserved===true,'NO_EARLY_PHYSICAL_RESULT');
   jobs.push(job);
  }
  const queued=run(`SELECT jsonb_build_object('actions',jsonb_agg(jsonb_build_object('jobId',a.job_id,'actionId',a.id,
   'attemptId',a.attempt_id,'assetId',a.asset_id,'bucket',a.bucket,'objectPath',a.object_path,'state',a.state) ORDER BY a.id))
   FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id
   WHERE j.dataset='MEDIA_UPLOAD_UNFINISHED';`);
  const actions=queued?.actions;
  need(actions?.length===6&&new Set(actions.map(a=>a.actionId)).size===6&&actions.every(a=>a.state==='PENDING'
   &&jobs.some(j=>j.jobId===a.jobId)&&items.some(i=>i.id===a.assetId&&i.bucket===a.bucket&&i.objectPath===a.objectPath)),'EXACT_SIX_ACTIONS');
  for(const a of actions){
   const dispatched=await serviceRPC('rpc_dispatch_retention_storage_action_service',{p_job_id:a.jobId,p_action_id:a.actionId,p_attempt_id:a.attemptId});
   need(dispatched?.admitted===true&&dispatched.action?.state==='DISPATCHED'
    &&['jobId','actionId','attemptId','bucket','objectPath'].every(k=>dispatched.action[k]===a[k]),'ORIGINAL_DISPATCH_ADMITTED');
  }
  const pending=await maintenance(1);
  need(pending.checked===1&&pending.pending===1&&pending.verified===0,'UNKNOWN_NOT_ABSENT');
  for(const item of items)await actualBytes(item);
  record('unfinishedUploadInterruptedDispatchPreservesBytes',{realDispatchedActions:6,actualPresentObjects:6,
   unknownWorkerOutcome:true,syntheticAbsenceInserted:false,deliveryInterruptionSimulated:true});
  const retry=run(`DO $retry$ BEGIN
   IF(SELECT count(*) FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id
    JOIN storage.objects o ON o.bucket_id=a.bucket AND o.name=a.object_path
    WHERE j.dataset='MEDIA_UPLOAD_UNFINISHED' AND j.account_id=${sql(owner)} AND a.state='DISPATCHED')<>6
    THEN RAISE EXCEPTION 'UNFINISHED_NATIVE_HTTP_PRESENT_RETRY_REQUIRED';END IF;
   UPDATE private.retention_storage_actions a SET dispatched_at=clock_timestamp()-interval '16 minutes'
    FROM private.retention_jobs j WHERE j.id=a.job_id AND j.dataset='MEDIA_UPLOAD_UNFINISHED' AND j.account_id=${sql(owner)};
   END $retry$;SELECT jsonb_build_object('controlledDispatchLeaseExpired',true);`);
  need(retry?.controlledDispatchLeaseExpired===true,'EXACT_OLD_ATTEMPT_CLOCK_ONLY');
  const verified=await maintenance(6);
  need(verified.checked===6&&verified.verified===6&&verified.pending===0,'ACTUAL_SIX_DELETES_REQUIRED');
  for(const item of items){
   const response=await request(null,`/storage/v1/object/${item.bucket}/${item.objectPath}`,{service:true,method:'GET',statuses:[400,404]});
   need(absentEnvelope(response.status,await response.json()),'POSITIVE_STORAGE_ABSENCE_REQUIRED');
  }
  const absence=run(`SELECT jsonb_build_object('objects',(SELECT count(*) FROM storage.objects WHERE name=ANY(ARRAY[${items.map(i=>sql(i.objectPath)).join(',')}])),
   'verified',(SELECT count(*) FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id
    WHERE j.dataset='MEDIA_UPLOAD_UNFINISHED' AND a.state='VERIFIED' AND a.verified_at IS NOT NULL),
   'newAttempts',(SELECT count(*) FROM private.retention_storage_actions a
    WHERE a.id=ANY(ARRAY[${actions.map(a=>sql(a.actionId)).join(',')}]::uuid[])
     AND a.attempt_id<>ALL(ARRAY[${actions.map(a=>sql(a.attemptId)).join(',')}]::uuid[])));`);
  need(absence?.objects===0&&absence.verified===6&&absence.newAttempts===6,'AUTHORITATIVE_METADATA_AND_NEW_ATTEMPTS');
  record('unfinishedUploadActualWorkerDeletesSixObjects',{actualEdgeWorker:true,physicalHttpAbsences:6,storageMetadataAbsent:6,
   verifiedActions:6,newAttemptsAfterControlledLeaseExpiry:6});
  // The retry delay belongs to the test schedule. Never rewrite the original
  // upload clock, source document, authority or observed Storage evidence.
  run(`UPDATE private.retention_jobs j SET next_attempt_at=clock_timestamp()-interval '1 second'
   WHERE dataset='MEDIA_UPLOAD_UNFINISHED' AND account_id=${sql(owner)} AND status='WAITING'
    AND EXISTS(SELECT 1 FROM private.retention_storage_actions a WHERE a.job_id=j.id AND a.state='VERIFIED')
    AND NOT EXISTS(SELECT 1 FROM private.retention_storage_actions a WHERE a.job_id=j.id AND a.state<>'VERIFIED');
   SELECT jsonb_build_object('controlledJobRetryDelayExpired',true);`);
  let resumed=0;
  for(;resumed<6;resumed++){
   const job=run(`SELECT private.claim_upload_retention_job(${sql(owner)});`);
   if(job?.kind==='NONE')break;
   need(job?.kind==='CLAIMED'&&jobs.some(j=>j.jobId===job.jobId&&j.attemptId!==job.attemptId),'SAME_COMMAND_NEW_ATTEMPT');
   const result=await serviceRPC('rpc_execute_retention_job',{p_job_id:job.jobId,p_attempt_id:job.attemptId});
   need(result?.status==='SUCCEEDED'&&result.mediaRecordMinimized===true&&result.storagePending===false,'CANONICAL_MINIMIZATION_AFTER_ABSENCE');
  }
  need(run(`SELECT private.claim_upload_retention_job(${sql(owner)});`)?.kind==='NONE','NO_NEW_RETIREMENT');
  const rows=run(`SELECT jsonb_build_object('receipts',(SELECT jsonb_agg(${metadata('j')} ORDER BY j.id)
    FROM private.retention_jobs j WHERE dataset='MEDIA_UPLOAD_UNFINISHED'),
   'minimized',(${items.map(i=>`SELECT count(*) FROM ${RELATIONS[i.shape]} WHERE id=${sql(i.id)} AND state='FAILED' AND storage_path IS NULL`).map(q=>'('+q+')').join('+')}));`);
  expectedReceipts=admitReceipts(rows?.receipts);
  need(rows.minimized===6&&expectedReceipts.every(r=>jobs.some(j=>j.jobId===r.id)&&items.some(i=>i.id===r.media_asset_id)),'SIX_MINIMIZED_COMMAND_RECEIPTS');
  const empty=await maintenance(6);
  need(empty.checked===0&&empty.verified===0&&empty.pending===0,'NO_VERIFIED_DELETE_REPEATED');
  const afterVoice=Buffer.from(await(await media('requester','agreement-voice-read',voiceTarget)).arrayBuffer());
  need(afterVoice.length===voiceBytes.length&&sha(afterVoice)===source.voice.sha256,'PROTECTED_ACTIVE_VOICE_UNCHANGED');
  afterVoice.fill(0);
  record('unfinishedUploadCanonicalReceiptsAndProtectedVoice',{completedJobs:6,canonicalFailedRows:6,
   sourceClocksPreserved:true,commandReceiptIdentitiesPreserved:true,protectedLiveVoiceBeforeAndAfter:true,
   protectedVoiceSha256:source.voice.sha256,repeatedStorageDispatches:0,controlledJobRetryDelayExpired:true});
 }finally{
  photoBytes.fill(0);voiceBytes.fill(0);
  const restored=run(`UPDATE private.retention_policy_sets SET retention_execution=${sql(JSON.stringify(before.policy))}::jsonb
   WHERE id=${sql(POLICY)};SELECT jsonb_build_object('restored',retention_execution=${sql(JSON.stringify(before.policy))}::jsonb,
   'bindingNull',private.retention_upload_binding() IS NULL) FROM private.retention_policy_sets WHERE id=${sql(POLICY)};`);
  need(restored?.restored===true&&restored.bindingNull===true,'ORIGINAL_POLICY_NOT_RESTORED');
  record('unfinishedUploadOriginalPolicyRestored',{exactOriginalSyntheticPolicy:true,unfinishedBindingUnbound:true});
 }
 const files=['scripts/lab/r10-operational-retention-20261214/native-rehearsal/http-unfinished.cjs',
  'scripts/lab/r10-unfinished-upload-20261214/new-functions.sql','scripts/lab/r10-unfinished-upload-20261214/integrations.sql',
  'supabase/functions/uskoci-account-closure-worker/retention.ts'];
 return {status:'PASS',forms:SHAPES,actualStorageObjectsDeleted:6,completedJobs:6,protectedLiveVoice:true,expectedReceipts,
  sourceFiles:Object.fromEntries(files.map(file=>[file,sha(fs.readFileSync(path.join(ROOT,file)))]))};
}
module.exports={qualifyUnfinishedStorage,unfinishedClosureReadbackSQL,assertUnfinishedClosureReadback};
