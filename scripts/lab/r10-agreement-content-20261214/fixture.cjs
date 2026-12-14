'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { prepareDatabase, helpers, id, CONTRACT: CONSENT } = require('../legal-consent-retention-20261213/fixture.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const { digest, identity } = require('../need-retention-20261213/fixtures/catalog-projector.cjs');
const root = path.resolve(__dirname, '../../..');
const review = JSON.parse(fs.readFileSync(path.join(__dirname, 'review-input.json'), 'utf8'));
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const hash = raw => crypto.createHash('sha256').update(raw).digest('hex');
const gitBlob = raw => crypto.createHash('sha1').update('blob ' + Buffer.byteLength(raw) + '\0').update(raw).digest('hex');
const MARKER = 'Sadržaj uklonjen po isteku roka čuvanja.';
const CONTRACT = {
 schemaVersion: 1, adapterVersion: 'R53_AGREEMENT_MESSAGES_COMPLETED_V1', dataset: 'AGREEMENT_MESSAGES',
 dataClass: 'AGREEMENT_MESSAGES', action: 'REDACT_CONTENT_AND_DELETE_MEDIA',
 trigger: 'CANONICAL_COMPLETED_AGREEMENT', calendarYears: 1, calendarZone: 'UTC',
};
let serial = 910000;
const next = () => id(++serial);
async function counts(db) {
 return (await db.query("SELECT jsonb_build_object('functions',(SELECT count(*) FROM pg_proc WHERE pronamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace)), 'relations',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p','v','m','S','f')), 'tables',(SELECT count(*) FROM pg_class WHERE relnamespace IN('public'::regnamespace,'private'::regnamespace,'rls_private'::regnamespace) AND relkind IN('r','p'))) value")).rows[0].value;
}
async function prepare(existingDb = null) {
 const archive = path.join(root, review.preimage.archivePath);
 const nativeSql = fs.readFileSync(path.join(archive, 'isolated-candidate-application.sql'));
 const nativeProvenance = fs.readFileSync(path.join(archive, 'candidate-object-provenance.json'));
 const nativeQualification = fs.readFileSync(path.join(archive, 'qualification.json'));
 const nativeBuckets = fs.readFileSync(path.join(archive, 'candidate-buckets.json'));
 assert.equal(gitBlob(nativeBuckets),'dd93752c4202ba5c2e6dd518ea76c34481ffe330','qualified797 bucket reference');
 const bucketReference=JSON.parse(nativeBuckets);assert.equal(bucketReference.status,'PASS');
 assert.equal(hash(nativeSql), review.preimage.sqlSha256);
 assert.equal(hash(nativeProvenance), review.preimage.provenanceSha256);
 assert.equal(gitBlob(nativeQualification), review.preimage.qualificationGitBlob);
 const provenance = JSON.parse(nativeProvenance), qualification = JSON.parse(nativeQualification);
 assert.equal(qualification.sourceSha, review.preimage.sourceSha);
 assert.match(qualification.status, /PASS$/);
 for (const [name, expected] of Object.entries(review.sqlGitBlobs)) assert.equal(gitBlob(read(name)), expected, name + ' reviewed bytes');
 const db = existingDb || (await prepareDatabase(true, { combined: true })).db;
 const baseline = await capture(db);
 const rows = baseline.catalog_sections.function_inventory.filter(r => ['public','private','rls_private'].includes(r.schema));
 const expected = new Map(provenance.sections.function_inventory.objects.map(r => [r.identity, r.sha256]));
 assert.equal(rows.length, 797);
 for (const row of rows) assert.equal(digest(row), expected.get(identity('function_inventory', row)), 'exact native797 preimage: ' + row.name);
 const before = await counts(db);
 assert.equal(before.functions, 797);assert.equal(before.relations, 170);
 await db.exec("BEGIN;SET LOCAL timezone='UTC';SET LOCAL uskoci.r01.bootstrap='LOCAL_ONLY';");
 await db.exec(fs.readFileSync(path.join(__dirname, '../need-retention-20261213/fixtures/policy.sql'), 'utf8'));
 await db.exec(fs.readFileSync(path.join(__dirname, '../need-retention-20261213/fixtures/scenario-setup.sql'), 'utf8'));
 const h = helpers(db), { value, call, auth } = h;

 // Native Storage v1.106.5 uses this exact guard and transaction-local API
 // context. The rollback-only fixture has metadata rows, not uploaded bytes.
 // This models only that DB context; the real four-shape HTTP delete is later.
 let nativeStorageMetadataContext = null;
 if(existingDb){
  const guard=await value("SELECT jsonb_build_object('body',p.prosrc,'definition',pg_get_functiondef(p.oid),'language',l.lanname,'securityDefiner',p.prosecdef,'returnsTrigger',p.prorettype='trigger'::regtype,'enabled',t.tgenabled::text,'internal',t.tgisinternal,'type',t.tgtype::integer,'triggerDefinition',pg_get_triggerdef(t.oid)) value FROM pg_proc p JOIN pg_language l ON l.oid=p.prolang JOIN pg_trigger t ON t.tgfoid=p.oid WHERE p.oid='storage.protect_delete()'::regprocedure AND t.tgrelid='storage.objects'::regclass AND t.tgname='protect_objects_delete'");
  assert.ok(guard,'original managed Storage delete guard and statement trigger are required');
  assert.equal(guard.body.trim(),"BEGIN\n    -- Check if storage.allow_delete_query is set to 'true'\n    IF COALESCE(current_setting('storage.allow_delete_query', true), 'false') != 'true' THEN\n        RAISE EXCEPTION 'Direct deletion from storage tables is not allowed. Use the Storage API instead.'\n            USING HINT = 'This prevents accidental data loss from orphaned objects.',\n                  ERRCODE = '42501';\n    END IF;\n    RETURN NULL;\nEND;",'exact pinned Storage v1.106.5 guard body');
  assert.deepEqual({language:guard.language,securityDefiner:guard.securityDefiner,returnsTrigger:guard.returnsTrigger,
   enabled:guard.enabled,internal:guard.internal,type:guard.type},
   {language:'plpgsql',securityDefiner:false,returnsTrigger:true,enabled:'O',internal:false,type:10});
  nativeStorageMetadataContext={
   schemaVersion:'USKOCI_NATIVE_STORAGE_METADATA_CONTEXT_V1',storageVersion:'1.106.5',
   upstreamCommit:'790c44ae050de273bd01a28822396d19e7cbb79b',
   guardMigrationGitBlob:'15119ffe63c55a398482ade2bd0bd28091003ef6',
   backendScopeGitBlob:'11f148240973279ba79970dee5e54f7fcb7b7374',
   guardDefinitionSha256:hash(guard.definition),triggerDefinitionSha256:hash(guard.triggerDefinition),
   originalGuardVerified:true,originalTriggerEnabled:true,setting:'storage.allow_delete_query',
   admittedValue:'true',transactionLocal:true,savepointBounded:true,
   roleChanged:false,triggersDisabled:false,metadataOnly:true,physicalStorageClaim:false,
   unsetAndEmptyBothDeny:true,contextEntries:0,completedDeletes:0,rejectedDeletes:0,scopeRestorations:0,
  };
 }
 async function deleteStorageMetadata(bucket,objectPath){
  assert.ok(['profile-media','agreement-voice'].includes(bucket));
  assert.ok(typeof objectPath==='string'&&objectPath.length>0);
  const remove=()=>db.query('DELETE FROM storage.objects WHERE bucket_id=$1 AND name=$2',[bucket,objectPath]);
  if(!nativeStorageMetadataContext)return remove();
  // A custom GUC first introduced here can become empty after rollback/reset.
  // Compare its exact prior non-NULL value; NULL and empty both deny deletion.
  const state=()=>value("SELECT jsonb_build_object('setting',coalesce(current_setting('storage.allow_delete_query',true),''),'role',current_user,'replicationRole',current_setting('session_replication_role')) value");
  const previous=await state();
  assert.notEqual(previous.setting,'true','Storage API metadata scope must be closed on entry');
  assert.equal(previous.role,'postgres');assert.equal(previous.replicationRole,'origin');
  await db.exec('SAVEPOINT managed_storage_metadata_delete');
  nativeStorageMetadataContext.contextEntries++;
  let failed=true;
  try{
   await db.exec("SELECT set_config('storage.allow_delete_query','true',true)");
   const result=await remove();failed=false;return result;
  }finally{
   if(failed)await db.exec('ROLLBACK TO SAVEPOINT managed_storage_metadata_delete');
   await db.query("SELECT set_config('storage.allow_delete_query',$1,true)",[previous.setting]);
   assert.deepEqual(await state(),previous,'metadata context must restore the original denying state and role');
   await db.exec('RELEASE SAVEPOINT managed_storage_metadata_delete');
   nativeStorageMetadataContext.scopeRestorations++;
   if(failed)nativeStorageMetadataContext.rejectedDeletes++;else nativeStorageMetadataContext.completedDeletes++;
  }
 }
 // The PGlite platform creates only the Storage schema. Reuse the exact two
 // chat bucket configurations proved by the native797 artifact. Native callers
 // must already have these through Storage API provisioning; never overwrite.
 for(const id of ['profile-media','agreement-voice']){
  const bucket=bucketReference.buckets.find(b=>b.id===id);assert.ok(bucket,id+' canonical bucket reference');
  if(!existingDb)await db.query("INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES($1,$2,$3,$4,$5) ON CONFLICT(id) DO NOTHING",
   [bucket.id,bucket.name,bucket.public,bucket.fileSizeLimit,bucket.allowedMimeTypes]);
  const actual=await value("SELECT jsonb_build_object('id',id,'name',name,'public',public,'fileSizeLimit',file_size_limit,'allowedMimeTypes',allowed_mime_types) value FROM storage.buckets WHERE id=$1",[id]);
  assert.deepEqual(actual,bucket,id+' exact native797 configuration');
 }
 // Synthetic relational domain preparation, using real constraints/triggers.
 // Completion/cancellation, messages/media and retention use their actual RPCs.
 await db.exec("INSERT INTO private.connection_policy_versions(policy_key,version,beneficiary_role,activation_reason,charge_mode,unit_basis,platform_cost_rsd,policy_snapshot) VALUES('REQUESTER_SELECTION_V1',1,'REQUESTER','SELECTION','PROMOTIONAL_FREE','HEADCOUNT',0,'{\"schema\":\"CONNECTION_POLICY_V1\",\"policyKey\":\"REQUESTER_SELECTION_V1\",\"version\":1,\"beneficiaryRole\":\"REQUESTER\",\"activationReason\":\"SELECTION\",\"chargeMode\":\"PROMOTIONAL_FREE\",\"unitBasis\":\"HEADCOUNT\",\"platformCostRsd\":0}') ON CONFLICT(policy_key,version) DO NOTHING;");
 const connectionPolicy=await value("SELECT jsonb_build_object('beneficiaryRole',beneficiary_role,'activationReason',activation_reason,'chargeMode',charge_mode,'unitBasis',unit_basis,'platformCostRsd',platform_cost_rsd,'policy',policy_snapshot) value FROM private.connection_policy_versions WHERE policy_key='REQUESTER_SELECTION_V1' AND version=1");
 assert.deepEqual(connectionPolicy,{beneficiaryRole:'REQUESTER',activationReason:'SELECTION',chargeMode:'PROMOTIONAL_FREE',unitBasis:'HEADCOUNT',platformCostRsd:0,
  policy:{schema:'CONNECTION_POLICY_V1',policyKey:'REQUESTER_SELECTION_V1',version:1,beneficiaryRole:'REQUESTER',activationReason:'SELECTION',chargeMode:'PROMOTIONAL_FREE',unitBasis:'HEADCOUNT',platformCostRsd:0}});

 // Synthetic taxonomy/reference input, with the actual V2 snapshot, signed
 // commit, Need binder and publication guards. No model/hosted call is made.
 await db.exec("INSERT INTO private.work_taxonomy_control(singleton) VALUES(true) ON CONFLICT(singleton) DO NOTHING");
 let catalogRoot = await value("SELECT id value FROM private.work_taxonomy_categories WHERE state='ESTABLISHED' AND node_kind='ROOT' AND parent_id IS NULL");
 const catalogVersion = await value('SELECT catalog_version value FROM private.work_taxonomy_control WHERE singleton');
 if (!catalogRoot) {
  catalogRoot = next();
  await db.query("INSERT INTO private.work_taxonomy_categories(id,canonical_key,label,state,source,catalog_version,node_kind) VALUES($1,private.taxonomy_normalize_v1($2),$2,'ESTABLISHED','SYSTEM',$3,'ROOT')",
   [catalogRoot,'R53 synthetic fixture catalog',catalogVersion]);
 }
 const categoryId = next(), service = 'R53 synthetic remote service', handoff = { required:false };
 await db.query("INSERT INTO private.work_taxonomy_categories(id,canonical_key,label,parent_id,state,source,catalog_version,node_kind) VALUES($1,private.taxonomy_normalize_v1($2),$2,$3,'ESTABLISHED','SYSTEM',$4,'SERVICE')",
  [categoryId,service,catalogRoot,catalogVersion]);
 await db.query("INSERT INTO private.work_taxonomy_category_modes(category_id,execution_scope,source_ref) VALUES($1,'REMOTE','R53_SYNTHETIC_REFERENCE')",[categoryId]);
 async function classifyRemoteNeed(need,requester) {
  assert.equal(await call('private.taxonomy_need_scope_admitted_v2',[need,'REMOTE']),false,'unbound fixture Need fails closed');
  const catalog = await call('private.taxonomy_catalog_snapshot_v2');
  const reviewId=next(), requestKey=next(), conversation=next();
  const profileId=await value("SELECT id value FROM public.app_profiles WHERE account_id=$1 AND kind='REQUESTER'",[requester]);
  const plans=[{schema:'CATALOG_PROPOSAL_V2',version:catalog.snapshot.version,catalogFingerprint:catalog.catalogFingerprint,
   action:'REUSE_EXISTING',service,mode:'REMOTE',categoryId,handoff}];
  // These are synthetic already reviewed model inputs. Actual server functions
  // verify the JSONB digest, saved command, catalog version/fingerprint and mode.
  const envelope={reviewId,accountId:requester,profileId,canAccept:true,classificationState:'READY',
   classificationCatalogSchema:'CATALOG_TREE_V2',classificationCatalogVersion:catalog.snapshot.version,
   classificationCatalogFingerprint:catalog.catalogFingerprint,classificationCandidates:plans,
   reviewedServiceModes:[{service,mode:'REMOTE'}],publicProjection:[
    {key:'need.category',status:'CONFIRMED',value:service},
    {key:'need.handoff',status:'CONFIRMED',value:handoff}],location:{geography:{mode:'REMOTE'}}};
  await db.query("INSERT INTO public.need_requirement_details(need_id,handoff) VALUES($1,$2)",[need,JSON.stringify(handoff)]);
  await db.query("INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version) VALUES($1,$2,'NEED_INTAKE','OPEN','NEED_FACT_V2')",[conversation,requester]);
  await db.query(`INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,expires_at)
   SELECT $1,$2,$3,$4,encode(extensions.digest(($5::jsonb)::text,'sha256'),'hex'),'{}'::jsonb,
    $5::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(
     jsonb_build_object('envelope',$5::jsonb,'policy','{}'::jsonb)::text,'sha256'),'hex')),
    clock_timestamp()+interval '1 day'`,[reviewId,requester,conversation,profileId,JSON.stringify(envelope)]);
  await db.query("INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state) VALUES($1,$2,$3,$4,1,'ACCEPTED')",
   [reviewId,requester,requestKey,need]);
  const committed=await call('private.taxonomy_commit_signed_capture_v2',[requester,requestKey,'NEED_SERVICE',reviewId]);
  assert.equal(committed.status,'COMMITTED_V2');assert.equal(committed.items[0].categoryId,categoryId);
  const bound=await call('public.rpc_taxonomy_bind_reviewed_need_service',[requester,requestKey,reviewId,need,1]);
  assert.equal(bound.status,'BOUND_NEED_REVISION_V2');assert.deepEqual(bound.executionScopes,['REMOTE']);
  assert.equal(await call('private.taxonomy_need_scope_admitted_v2',[need,'REMOTE']),true,'canonical fixture REMOTE admission');
  await db.query("UPDATE public.ai_conversations SET bound_need_id=$2,status='COMPLETED',completed_at=clock_timestamp() WHERE id=$1",[conversation,need]);
 }

 async function domain(workerCount = 1, reuse = null) {
  const requester = reuse?.requester || next(), workers = reuse?.workers || Array.from({length: workerCount}, next), need = next(), sessions = reuse?.sessions || {};
  for (const account of reuse ? [] : [requester, ...workers]) {
   await call('pg_temp.o10_account', [account]);sessions[account] = next();
   await db.query('INSERT INTO auth.sessions(id,user_id) VALUES($1,$2)', [sessions[account], account]);
  }
  await auth(requester, 'authenticated', sessions[requester]);
  await db.query("INSERT INTO public.needs(id,requester_account_id,requester_profile_id,title,description,category,required_slots,schedule_kind,mode,requester_price_rsd,price_basis,execution_location_mode) SELECT $1,$2,id,'R53 content fixture','Synthetic parent; actual guarded message and terminal RPCs',$4,$3,'REMOTE_ANYTIME','MY_PRICE',1000,'TOTAL','REMOTE' FROM public.app_profiles WHERE account_id=$2 AND kind='REQUESTER'", [need, requester, workerCount, service]);
  await classifyRemoteNeed(need,requester);
  const agreements = [];
  for (const worker of workers) {
   const response = next(), selection = next(), agreement = next();
   const reqProfile = await value("SELECT id value FROM public.app_profiles WHERE account_id=$1 AND kind='REQUESTER'", [requester]);
   const workerProfile = await value("SELECT id value FROM public.app_profiles WHERE account_id=$1 AND kind='WORKER'", [worker]);
   await db.query("INSERT INTO public.marketplace_responses(id,need_id,worker_account_id,worker_profile_id,response_kind,status,submitted_against_need_revision,price_rsd,price_basis,covered_slots) VALUES($1,$2,$3,$4,'APPLICATION','SELECTED',1,1000,'TOTAL',1)", [response, need, worker, workerProfile]);
   await db.query("INSERT INTO public.marketplace_response_versions(response_id,version,need_revision,price_rsd,covered_slots,content_hash,price_basis) VALUES($1,1,1,1000,1,repeat('a',64),'TOTAL')", [response]);
   await db.query("INSERT INTO public.need_selections(id,need_id,need_revision,selected_by_account_id,client_request_id,covered_slots,response_id,worker_account_id,worker_profile_id,selection_mode) VALUES($1,$2,1,$3,$4,1,$5,$6,$7,'REQUESTER_SELECTS')", [selection, need, requester, 'r53-selection:'+selection, response, worker, workerProfile]);
   await db.query("INSERT INTO public.agreements(id,need_id,selection_id,selected_response_id,requester_account_id,requester_profile_id,worker_account_id,worker_profile_id,current_version,status) VALUES($1,$2,$3,$4,$5,$6,$7,$8,1,'CONFIRMED')", [agreement, need, selection, response, requester, reqProfile, worker, workerProfile]);
   // Canonical rpc_select_response always copies the NOT NULL response scope_note.
   const terms = { price_rsd:1000, priceBasis:'TOTAL', currency:'RSD', covered_slots:1, required_slots:workerCount, executionScope:'REMOTE', scope_note:'' };
   await db.query("INSERT INTO public.agreement_versions(agreement_id,version,status,terms,content_hash,created_by_account_id) VALUES($1,1,'CONFIRMED',$2,encode(extensions.digest(($2::jsonb)::text,'sha256'),'hex'),$3)", [agreement, JSON.stringify(terms), requester]);
   await db.query("INSERT INTO public.agreement_execution(agreement_id,agreement_version,mode,state) VALUES($1,1,'REMOTE','CONFIRMED')", [agreement]);
   await db.query("INSERT INTO private.connection_activations(requester_account_id,beneficiary_account_id,client_request_id,request_hash,policy_key,policy_version,policy_snapshot,activation_reason,need_id,need_revision,selection_id,agreement_id,response_id,response_version,response_content_hash,worker_account_id,worker_profile_id,units,platform_cost_rsd,state) SELECT $1,$1,$2,repeat('b',64),p.policy_key,p.version,p.policy_snapshot,'SELECTION',$3,1,$4,$5,$6,1,repeat('a',64),$7,$8,1,0,'SATISFIED' FROM private.connection_policy_versions p WHERE policy_key='REQUESTER_SELECTION_V1' AND version=1", [requester, 'r53-selection:'+selection, need, selection, agreement, response, worker, workerProfile]);
   agreements.push(agreement);
  }
  // Guarded synthetic parent lifecycle; the actual publication trigger must
  // capture the canonical classification above. No model/geo execution claim.
  await db.exec("SELECT set_config('uskoci.need_lifecycle','PUBLISH',true)");
  await db.query("UPDATE public.needs SET status='PUBLISHED',published_at=statement_timestamp() WHERE id=$1", [need]);
  assert.equal(await value("SELECT count(*)::int value FROM private.dispatch_publications_v1 WHERE need_id=$1 AND captured_revision=1 AND task_inputs#>'{scopeWitness,REMOTE,admitted}'='true'::jsonb",[need]),1,'actual dispatch publication captures the admitted REMOTE revision');
  await db.exec("SELECT set_config('uskoci.need_lifecycle','SELECT',true)");
  await db.query("UPDATE public.needs SET status='ACTIVE' WHERE id=$1", [need]);
  await db.exec('SET CONSTRAINTS ALL IMMEDIATE;SET CONSTRAINTS ALL DEFERRED;');
  const group = await value('SELECT id value FROM private.group_conversations_v5 WHERE need_id=$1', [need]);
  return { requester, workers, need, agreements, group, sessions };
 }
 async function actor(d, who = d.workers[0], role = 'authenticated') { await auth(who, role, d.sessions[who]); }
 async function complete(d, index = 0, at = '2020-02-29T12:00:00.000Z') {
  await actor(d, d.workers[index]);await call('public.rpc_mark_work_done', [d.agreements[index]]);
  await actor(d, d.requester);const result = await call('public.rpc_confirm_completion', [d.agreements[index]]);
  assert.equal(result.state, 'COMPLETED');
  if (at) await db.query('UPDATE public.agreement_execution SET completed_at=$2 WHERE agreement_id=$1', [d.agreements[index], at]);
  return result;
 }
 async function textMessage(d, grouped = false) {
  await actor(d);const key = next(), body = 'Private original R53 fixture text';
  const result = grouped ? await call('public.rpc_send_group_message_v5', [d.workers[0], d.group, key, body])
   : await call('public.rpc_send_agreement_message_v2', [d.workers[0], d.agreements[0], key, body]);
  return { key, body, result, id: grouped ? result.messageId : result };
 }
 async function mediaMessage(d, kind, grouped = false, attach = true) {
  const owner = d.workers[0], key = next(), type = kind === 'PHOTO' ? 'image/png' : 'audio/mp4';
  await actor(d, owner, 'service_role');
  const name = grouped ? 'public.rpc_group_media_upload_service_v5' :
   kind === 'PHOTO' ? 'public.rpc_agreement_photo_upload_service_v5' : 'public.rpc_agreement_voice_upload_service_v1';
  const run = (operation, input = {}) => grouped
   ? call(name, [owner,d.sessions[owner],d.group,key,operation,JSON.stringify(input)])
   : call(name, [owner,d.sessions[owner],operation,d.agreements[0],1,key,JSON.stringify(input)]);
  const claim = await run('CLAIM', { ...(grouped ? {kind} : {}),sha256:'a'.repeat(64),byteSize:100,contentType:type });
  assert.equal(claim.acquired, true);
  const outputSha = kind === 'VOICE' ? 'a'.repeat(64) : 'b'.repeat(64), bytes = kind === 'VOICE' ? 100 : 80;
  await run('STAGE', {attemptId:claim.attemptId,sha256:outputSha,byteSize:bytes,...(kind==='PHOTO'?{width:20,height:20}:{durationMs:2500})});
  const dispatched = await run('DISPATCH');assert.equal(dispatched.acquired,true);
  const bucket = kind==='PHOTO'?'profile-media':'agreement-voice';
  await db.query("INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) VALUES($1,$2,$3,$4)", [bucket,dispatched.path,owner,JSON.stringify({size:bytes,mimetype:kind==='PHOTO'?'image/jpeg':'audio/mp4'})]);
  const settled = await run('SETTLE',{sha256:outputSha,outcome:'STORED'});assert.equal(settled.receipt.state,'READY');
  let result;
  if (attach) {
   await actor(d);
   result = grouped ? await call('public.rpc_send_group_media_message_v5',[owner,d.group,key,'',settled.receipt.assetId])
    : kind==='PHOTO' ? await call('public.rpc_send_agreement_photo_message_v5',[owner,d.agreements[0],1,key,'',[settled.receipt.assetId]])
    : await call('public.rpc_send_agreement_voice_message_v1',[owner,d.agreements[0],1,key,settled.receipt.assetId]);
   await db.exec('SET CONSTRAINTS ALL IMMEDIATE;SET CONSTRAINTS ALL DEFERRED;');
  }
  return {owner,key,assetId:settled.receipt.assetId,path:dispatched.path,bucket,kind,grouped,result};
 }
 async function reject(operation, pattern) {
  await db.exec('SAVEPOINT expected_rejection');
  try { await assert.rejects(operation, pattern); }
  finally { await db.exec('ROLLBACK TO SAVEPOINT expected_rejection;RELEASE SAVEPOINT expected_rejection;'); }
 }
 async function claim(owner) { await auth(owner,'service_role');return call('private.claim_agreement_retention_job',[owner]); }
 async function execute(job) { return call('public.rpc_execute_retention_job',[job.jobId,job.attemptId]); }
 async function again(job, owner) {
  await db.query("UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE id=$1",[job.jobId]);
  return claim(owner);
 }
 async function drainStorage() {
  await auth(null,'service_role');const actions=[];
  for(let i=0;i<20;i++){
   const action=await call('public.rpc_claim_retention_storage_action_service');if(action.kind==='NONE')return actions;
   assert.equal(action.kind,'STORAGE_DELETE');
   const sent=await call('public.rpc_dispatch_retention_storage_action_service',[action.jobId,action.actionId,action.attemptId]);
   assert.equal(sent.admitted,true);
   // Metadata-only seam; native mode uses the pinned Storage API DB context.
   await db.exec("SELECT set_config('request.jwt.claims','{}',true)");
   await deleteStorageMetadata(action.bucket,action.objectPath);
   await auth(null,'service_role');
   const done=await call('public.rpc_complete_retention_storage_action_service',[action.jobId,action.actionId,action.attemptId,'STORAGE_OBJECT_ABSENT']);
   assert.equal(done.state,'VERIFIED');actions.push(done);
  }
  throw new Error('retention Storage drain exceeded bounded fixture work');
 }
 async function startClosure(d, account) {
  await actor(d,account);
  await call('public.rpc_prepare_account_closure',[account,0,next()]);
  const reviewed=await call('public.rpc_review_account_closure_execution',[account]);assert.equal(reviewed.ready,true);
  const started=await call('public.rpc_start_account_closure_execution',[account,reviewed.requestId,reviewed.revision,next(),reviewed.policySha256]);
  assert.equal(started.state,'EXECUTING');return started;
 }
 async function closeExisting(d,account,afterStart=null) {
  const started=await startClosure(d,account);if(afterStart)await afterStart(started);
  await actor(d,account,'service_role');
  const action=await call('public.rpc_claim_account_closure_action_service',[account,started.generation]);
  assert.equal(action.kind,'RELATIONAL_REDACT');
  assert.equal((await call('public.rpc_dispatch_account_closure_action_service',[account,started.generation,action.actionId,action.attemptId])).admitted,true);
  let r,steps=0;do{assert.ok(++steps<=160);r=await call('public.rpc_redact_account_closure_step_service',[account,started.generation,action.actionId,action.attemptId]);}while(r.state!=='VERIFIED');
  const identity=await call('public.rpc_claim_account_closure_action_service',[account,started.generation]);assert.equal(identity.kind,'AUTH_IDENTITY_ERASE',JSON.stringify(identity));
  await call('public.rpc_dispatch_account_closure_action_service',[account,started.generation,identity.actionId,identity.attemptId]);
  // Explicit existing managed Auth metadata seam, not GoTrue qualification.
  await db.query("UPDATE auth.users SET deleted_at=clock_timestamp(),email=NULL,phone=NULL,raw_user_meta_data='{}',raw_app_meta_data='{}' WHERE id=$1",[account]);
  await db.query('DELETE FROM auth.sessions WHERE user_id=$1',[account]);
  await call('public.rpc_complete_account_closure_action_service',[account,started.generation,identity.actionId,identity.attemptId,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED']);
  const receipt=await call('public.rpc_finalize_account_closure_service',[account,started.generation]);assert.equal(receipt.state,'CLOSED');return receipt;
 }
 // Prepare three real pre-upgrade cancellations for the migration itself.
 const legacyEvent=await domain(),legacyUnknown=await domain(),legacyMutual=await domain();
 for(const d of [legacyEvent,legacyUnknown]){
  await actor(d,d.requester);await call('public.rpc_cancel_agreement',[d.agreements[0],'Legacy server-evidence fixture']);
 }
 await actor(legacyMutual,legacyMutual.requester);
 const proposal=await call('public.rpc_propose_mutual_cancel_v1',[legacyMutual.agreements[0],1,'Mutual fixture',next()]);
 const proposalId=proposal.proposalId||proposal.id;
 assert.ok(proposalId,'canonical mutual cancellation receipt contains proposal ID');
 await actor(legacyMutual,legacyMutual.workers[0]);
 await call('public.rpc_respond_mutual_cancel_v1',[proposalId,true]);
 // Missing recipient event is a documented historical condition after closure.
 await db.query("DELETE FROM public.notification_deliveries WHERE event_id IN(SELECT id FROM public.user_activity_events WHERE dedupe_key IN($1,$2))",
  ['agreement-cancelled:'+legacyUnknown.agreements[0],'agreement-cancelled:'+legacyMutual.agreements[0]]);
 await db.query("DELETE FROM public.user_activity_events WHERE dedupe_key IN($1,$2)",
  ['agreement-cancelled:'+legacyUnknown.agreements[0],'agreement-cancelled:'+legacyMutual.agreements[0]]);
 await db.exec('SAVEPOINT before_successor');
 for(const file of ['schema.sql','cancellation-clock.sql','new-functions.sql','integrations.sql','export.sql','grants.sql']) await db.exec(read(file));
 const after=await counts(db);assert.equal(after.functions,812);assert.equal(after.relations,before.relations);
 await db.query("UPDATE private.retention_policy_sets SET retention_execution=q.value||jsonb_build_object('contentSha256',encode(extensions.digest(q.value::text,'sha256'),'hex')) FROM(SELECT id,(retention_execution-'contentSha256')||jsonb_build_object('legalConsent',$1::jsonb,'agreementMessages',$2::jsonb) value FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id",[JSON.stringify(CONSENT),JSON.stringify(CONTRACT)]);
 await db.exec("UPDATE private.retention_policy_sets SET export_delivery=q.v||jsonb_build_object('contentSha256',encode(extensions.digest(q.v::text,'sha256'),'hex')) FROM(SELECT id,(export_delivery-'contentSha256')||jsonb_build_object('projectionSha256',private.data_export_projection_sha_v5(),'datasets',(SELECT jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields') ORDER BY x->>'key') FROM jsonb_array_elements(private.data_export_dataset_catalog())x)) v FROM private.retention_policy_sets WHERE retired_at IS NULL)q WHERE retention_policy_sets.id=q.id");
 assert.ok(await call('private.data_export_policy_binding'),'fixture binds the actual extended export projection hash');
 assert.ok(await call('private.retention_agreement_binding'));
 assert.equal(await call('private.retention_ai_source_ready'),false);
 await call('pg_temp.o10_enable_source');
 await db.exec('INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,private.closure_source_digest_v5());');
 async function exportSnapshot(d,account){
  await actor(d,account);
  const receipt=await call('public.rpc_request_data_export',[next()]);
  await actor(d,account,'service_role');
  const part=await call('public.rpc_claim_data_export',[receipt.receiptId,account]);assert.notEqual(part.kind,'NONE');
  const text=await value('SELECT snapshot_text value FROM private.data_export_artifacts WHERE receipt_id=$1 AND account_id=$2',[receipt.receiptId,account]);
  assert.equal(typeof text,'string');return JSON.parse(text);
 }
 return {db,review,baseline,before,after,legacyEvent,legacyUnknown,legacyMutual,helpers:h,value,call,auth,domain,actor,complete,
  textMessage,mediaMessage,reject,claim,execute,again,drainStorage,deleteStorageMetadata,nativeStorageMetadataContext,startClosure,closeExisting,exportSnapshot,counts:()=>counts(db)};
}
module.exports={prepare,MARKER,CONTRACT,next,id,hash,gitBlob,counts};
