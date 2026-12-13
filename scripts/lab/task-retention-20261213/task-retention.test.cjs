'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {fixture,read,source,inventory,functionSource,uid,A,B,PROFILE,N,C,R,POLICY}=require('./fixture.cjs');

test('O-10 applies only 30 days after the server final timestamp; active/young tasks survive',async t=>{
 const f=await fixture(t);assert.ok(f.incomingForeignKeys>=40);assert.equal(f.deleteTriggers,13);
 await f.task(N,29);assert.equal((await f.claim()).kind,'NONE');
 await f.task(uid(720),31);
 const j=await f.claim();assert.equal(j.kind,'CLAIMED');assert.equal(j.dataset,'NEED_TERMINAL_NO_AGREEMENT');
 const r=await f.execute(j);assert.equal(r.status,'SUCCEEDED');assert.equal(r.deletedTask,true);
 assert.equal((await f.db.query('select count(*)::int n from public.needs where id=$1',[N])).rows[0].n,1);
 assert.equal((await f.execute(j)).idempotentReplay,true);
 await assert.rejects(()=>f.call('public.rpc_execute_retention_job',[j.jobId,uid(9999)]),/RETENTION_ATTEMPT_STALE/);
});

test('terminal clock rejects caller backdating and preserves original terminal instant',async t=>{
 const f=await fixture(t);
 const n=await f.insert('public.needs',{id:N,requester_account_id:A,requester_profile_id:PROFILE,status:'DRAFT',retention_terminal_at:'2000-01-01',public_photo_paths:[]});
 assert.equal(n.retention_terminal_at,null);
 await f.db.exec(`select set_config('uskoci.need_lifecycle','CANCEL_NEED',false);update public.needs set status='CANCELLED',retention_terminal_at='2000-01-01' where id='${N}';`);
 const first=(await f.db.query('select retention_terminal_at at from public.needs where id=$1',[N])).rows[0].at;
 assert.ok(new Date(first)>new Date('2026-01-01'));
 await f.db.query("update public.needs set retention_terminal_at='2000-01-01' where id=$1",[N]);
 assert.equal((await f.db.query('select retention_terminal_at at from public.needs where id=$1',[N])).rows[0].at.getTime(),first.getTime());
 assert.equal((await f.claim()).kind,'NONE');
});

test('complete task-only descendants, receipts and location copies are removed; unrelated profile survives',async t=>{
 const f=await fixture(t);await f.task();
 await f.insert('public.ai_conversations',{id:C,account_id:A,purpose:'NEED_INTAKE',status:'COMPLETED',bound_need_id:N});
 await f.insert('public.ai_messages',{account_id:A,conversation_id:C,body:'Synthetic only',role:'USER'});
 await f.insert('public.ai_structured_facts',{account_id:A,conversation_id:C,subject_need_id:N,fact_key:'need.title',scope:'NEED_DRAFT'});
 await f.insert('private.need_draft_save_commands',{account_id:A,conversation_id:C,requester_profile_id:PROFILE,need_id:N});
 await f.insert('private.ai_task_reviews',{id:R,account_id:A,conversation_id:C,requester_profile_id:PROFILE});
 await f.insert('private.ai_task_review_commands',{review_id:R,account_id:A,need_id:N,state:'PUBLISHED'});
 await f.insert('private.ai_task_review_pre_evaluations',{account_id:A,review_id:R,state:'DECIDED'});
 await f.insert('private.ai_need_turn_commands',{account_id:A,conversation_id:C,state:'SUCCEEDED'});
 await f.insert('private.work_taxonomy_need_bindings_v1',{owner_account_id:A,source_review_id:R,need_id:N});
 await f.insert('private.work_taxonomy_review_batches_v1',{owner_account_id:A,source_review_id:R,purpose:'NEED_SERVICE'});
 const shared=await f.insert('private.work_taxonomy_review_batches_v1',{owner_account_id:B,source_review_id:uid(888),purpose:'WORKER_CAPABILITY'});
 await f.insert('private.work_taxonomy_admissions_v1',{owner_account_id:A,source_review_id:R,purpose:'NEED_SERVICE'});
 await f.insert('private.geo_privacy_20261121_preimage',{need_id:N});
 await f.insert('public.need_sensitive',{need_id:N,exact_address:'Synthetic precise location'});
 const response=await f.insert('public.marketplace_responses',{need_id:N,worker_account_id:B,worker_profile_id:PROFILE,status:'NOT_SELECTED'});
 await f.insert('public.marketplace_response_versions',{response_id:response.id});
 await f.insert('private.response_application_snapshots',{response_id:response.id,worker_profile_id:PROFILE});
 await f.insert('private.response_submit_commands',{response_id:response.id,worker_account_id:B});
 const q=await f.insert('private.preselection_qa_questions',{need_id:N,asker_account_id:B});
 await f.insert('private.preselection_qa_answer_versions',{question_id:q.id,answered_by_account_id:A});
 await f.insert('private.preselection_qa_commands',{actor_account_id:B,semantic_hash:'a'.repeat(64),result:{questionId:q.id}});
 const d=await f.insert('private.need_publication_decisions',{need_id:N,public_media_refs:[]});
 await f.insert('private.need_publish_commands',{need_id:N,requester_account_id:A,decision_id:d.id,decision_sequence:d.decision_sequence});
 await assert.rejects(()=>f.db.query('delete from private.need_publication_decisions where id=$1',[d.id]),/PUBLICATION_DECISION_IMMUTABLE/);
 const c=await f.call('private.retention_task_candidate',[N]);assert.equal(c.kind,'ELIGIBLE',JSON.stringify(c));
 const j=await f.claim();const result=await f.execute(j);assert.equal(result.status,'SUCCEEDED',JSON.stringify(result));
 assert.ok(result.deletedRows>=22);
 for(const table of ['public.needs','public.ai_conversations','public.ai_messages','public.ai_structured_facts','private.need_publication_decisions','private.work_taxonomy_admissions_v1','private.preselection_qa_commands','private.response_application_snapshots']) {
  assert.equal((await f.db.query(`select count(*)::int n from ${table}`)).rows[0].n,0,table);
 }
 assert.equal((await f.db.query('select count(*)::int n from public.app_profiles')).rows[0].n,1);
 assert.deepEqual((await f.db.query('select id from private.work_taxonomy_review_batches_v1')).rows.map(x=>x.id),[shared.id]);
 const facts=(await f.db.query('select source_kind,owner_account_id from private.dispatch_match_facts_v1')).rows;
 assert.deepEqual(facts,[{source_kind:7,owner_account_id:B}]);
 assert.equal((await f.db.query('select count(*)::int n from private.retention_jobs where execution_backend_pid is not null')).rows[0].n,0);
});

test('every Agreement history, scoped evidence, shared fact and media prevents ordinary SQL deletion',async t=>{
 const f=await fixture(t);await f.task();
 await f.insert('public.ai_conversations',{id:C,account_id:A,purpose:'NEED_INTAKE',status:'COMPLETED',bound_need_id:N});
 await f.insert('public.ai_structured_facts',{account_id:A,conversation_id:C,scope:'STABLE_PROFILE'});
 assert.equal((await f.call('private.retention_task_candidate',[N])).code,'SHARED_REFERENCE');
 await f.db.query('delete from public.ai_structured_facts where conversation_id=$1',[C]);
 await f.insert('private.owned_media_assets',{account_id:A,scope:'TASK',conversation_id:C});
 assert.equal((await f.call('private.retention_task_candidate',[N])).code,'MEDIA_REQUIRES_STORAGE_CLEANUP');
 await f.db.query('delete from private.owned_media_assets where conversation_id=$1',[C]);
 await f.insert('private.support_cases_v5',{account_id:B,context:{kind:'TASK',id:N}});
 assert.equal((await f.call('private.retention_task_candidate',[N])).code,'SCOPED_EVIDENCE');
 await f.db.exec('delete from private.support_cases_v5');
 const r=await f.insert('public.marketplace_responses',{need_id:N,worker_account_id:B,worker_profile_id:PROFILE});
 const s=await f.insert('public.need_selections',{need_id:N,response_id:r.id,selected_by_account_id:A});
 await f.insert('public.agreements',{need_id:N,selection_id:s.id,selected_response_id:r.id,requester_account_id:A,requester_profile_id:PROFILE,worker_account_id:B,worker_profile_id:PROFILE,status:'CANCELLED'});
 assert.equal((await f.call('private.retention_task_candidate',[N])).code,'AGREEMENT_HISTORY');
 assert.equal((await f.claim()).kind,'NONE');
 assert.equal((await f.db.query('select count(*)::int n from public.needs')).rows[0].n,1);
});

test('hold added after claim is rechecked and completed result remains immutable',async t=>{
 const f=await fixture(t);await f.task();const j=await f.claim();
 await f.insert('private.retention_holds',{account_id:A,hold_key:'synthetic_hold',active:true,revision:1});
 const r=await f.execute(j);assert.equal(r.status,'BLOCKED');assert.equal(r.code,'HELD');
 await f.db.exec('delete from private.retention_holds');
 assert.equal((await f.execute(j)).code,'HELD');
 assert.equal((await f.db.query('select count(*)::int n from public.needs')).rows[0].n,1);
});

test('source/policy changes and expired lease fail closed without partial deletion',async t=>{
 const f=await fixture(t);await f.task();const j=await f.claim();
 await f.insert('public.need_sensitive',{need_id:N,exact_address:'New scoped value'});
 assert.equal((await f.execute(j)).code,'SOURCE_CHANGED');
 await f.task(uid(721));const next=await f.claim();
 await f.db.query("update private.retention_jobs set lease_until=clock_timestamp()-interval '1 second' where id=$1",[next.jobId]);
 assert.equal((await f.execute(next)).code,'LEASE_EXPIRED');
 await f.task(uid(722));const changed=await f.claim();
 await f.db.query('update private.retention_policy_sets set retention_execution=null where id=$1',[POLICY]);
 assert.equal((await f.execute(changed)).code,'POLICY_CHANGED');
 assert.equal((await f.db.query('select count(*)::int n from public.needs')).rows[0].n,3);
});

test('late DELETE failure rolls back every child row and permits bounded new attempt',async t=>{
 const f=await fixture(t);await f.task();await f.insert('public.need_sensitive',{need_id:N});
 await f.db.exec(`create function private.fixture_reject_delete() returns trigger language plpgsql as $$begin raise exception 'SYNTHETIC_LATE_FAILURE';end$$;
  create trigger fixture_reject_delete before delete on public.needs for each row execute function private.fixture_reject_delete();`);
 const j=await f.claim();assert.equal((await f.execute(j)).code,'EXECUTION_FAILED');
 assert.equal((await f.db.query('select count(*)::int n from public.need_sensitive')).rows[0].n,1);
 await f.db.exec('drop trigger fixture_reject_delete on public.needs');
 await f.db.query("update private.retention_jobs set next_attempt_at=clock_timestamp()-interval '1 second' where id=$1",[j.jobId]);
 const retry=await f.claim();assert.notEqual(retry.attemptId,j.attemptId);
 assert.equal((await f.execute(retry)).status,'SUCCEEDED');
});

test('readiness, explicit policy opt-in and private grants are not bypassed',async t=>{
 const f=await fixture(t);await f.task();
 await f.db.exec("select set_config('test.source_ready','false',false)");
 assert.equal((await f.claim()).code,'SOURCE_NOT_READY');
 await f.db.exec("select set_config('test.source_ready','true',false)");
 await f.db.exec(`update private.retention_policy_sets set retention_execution=retention_execution-'taskRetention';
  update private.retention_policy_sets set retention_execution=(retention_execution-'contentSha256')||jsonb_build_object('contentSha256',encode(sha256(convert_to((retention_execution-'contentSha256')::text,'UTF8')),'hex'));`);
 assert.equal((await f.claim()).kind,'NONE');
 const acl=(await f.db.query("select has_function_privilege('authenticated','private.execute_retention_task(private.retention_jobs)','EXECUTE') ok")).rows[0].ok;
 assert.equal(acl,false);
 assert.equal((await f.db.query("select has_function_privilege('service_role','private.claim_retention_task(uuid,jsonb)','EXECUTE') ok")).rows[0].ok,false);
 await f.db.exec('set role service_role');
 await assert.rejects(()=>f.call('private.claim_retention_task',[A,{}]),/permission denied/);
 await assert.rejects(()=>f.db.exec('update private.retention_jobs set execution_backend_pid=pg_backend_pid(),execution_transaction_id=txid_current()'),/permission denied/);
 await f.db.exec('reset role');
 assert.equal(read('definitions.sql').includes('CREATE OR REPLACE FUNCTION private.retention_ai_source_ready'),false);
 assert.equal(read('forward.sql').includes("set_config('uskoci.retention"),false);
 assert.ok(inventory.every(x=>!['private.owned_media_assets','storage.objects','public.app_profiles','private.work_taxonomy_categories'].includes(x.relation)));
});

test('one existing maintenance owner alternates actual AI and task datasets',async t=>{
 const f=await fixture(t);await f.task();await f.task(uid(741));
 await f.insert('public.ai_conversations',{id:C,account_id:A,purpose:'NEED_INTAKE',status:'OPEN',bound_need_id:null,
  retention_unbound_origin:true});
 await f.insert('public.ai_messages',{account_id:A,conversation_id:C,body:'Abandoned synthetic conversation',role:'USER'});
 await f.db.query("update public.ai_conversations set status='ABANDONED',retention_abandoned_at=clock_timestamp()-interval '31 days' where id=$1",[C]);
 const one=await f.claim();assert.equal(one.dataset,'NEED_TERMINAL_NO_AGREEMENT');assert.equal((await f.execute(one)).status,'SUCCEEDED');
 const two=await f.claim();assert.equal(two.dataset,'AI_ABANDONED_UNBOUND');const erased=await f.execute(two);assert.equal(erased.status,'SUCCEEDED');assert.equal(erased.deletedMessages,1);
 const three=await f.claim();assert.equal(three.dataset,'NEED_TERMINAL_NO_AGREEMENT');assert.equal((await f.execute(three)).status,'SUCCEEDED');
});

test('recipient holds cover opportunity-only, membership-only and journal-only task data',async t=>{
 const f=await fixture(t);
 await f.insert('private.retention_holds',{account_id:B,hold_key:'recipient_retention_hold',active:false,revision:1});
 const worker=await f.insert('public.app_profiles',{id:uid(704),account_id:B,kind:'WORKER'});
 for(const [i,kind] of ['opportunity','membership','journal'].entries()) {
  const id=uid(760+i);await f.task(id);
  if(kind==='opportunity') await f.insert('public.opportunity_deliveries',{need_id:id,worker_account_id:B,worker_profile_id:worker.id,status:'EXPIRED'});
  if(kind==='membership') {
   await f.insert('private.dispatch_publications_v1',{need_id:id,requester_account_id:A});
   await f.insert('private.dispatch_publication_members_v1',{need_id:id,worker_account_id:B,worker_profile_id:worker.id});
  }
  if(kind==='journal') await f.insert('private.dispatch_match_facts_v1',{need_id:id,source_kind:13,entity_key:'["synthetic-deleted-response"]',owner_account_id:B,deleted:true});
  // Hold is added AFTER claim, when the payload belongs only to distribution.
  const j=await f.claim();assert.equal(j.kind,'CLAIMED',kind);
  await f.db.query('update private.retention_holds set active=true where account_id=$1',[B]);
  assert.equal((await f.call('private.retention_task_candidate',[id])).code,'HELD',kind);
  assert.equal((await f.execute(j)).code,'HELD',kind);
  assert.equal((await f.db.query('select count(*)::int n from public.needs where id=$1',[id])).rows[0].n,1,kind);
  await f.db.query('update private.retention_holds set active=false where account_id=$1',[B]);
  await f.db.query("update private.retention_jobs set next_attempt_at=clock_timestamp()-interval '1 second' where id=$1",[j.jobId]);
  const retry=await f.claim();assert.equal((await f.execute(retry)).status,'SUCCEEDED',kind);
 }
});

test('the actual guarded rollback restores 771 definitions and preserves pre-execution task data',async t=>{
 const f=await fixture(t);await f.task();
 await f.db.exec("select set_config('test.source_ready','false',false);update private.retention_policy_sets set retention_execution=null;");
 await f.db.exec(read('rollback.sql'));
 const before=JSON.parse(read('preimage.json'));
 for(const p of before.functions) {
  const args=p.identity_arguments.split(',').filter(Boolean).map(x=>x.trim().split(' ').slice(1).join(' ')).join(',');
  const body=(await f.db.query('select md5(prosrc) hash from pg_proc where oid=$1::regprocedure',[p.name+'('+args+')'])).rows[0].hash;
  assert.equal(body,p.body_md5,p.name);
 }
 assert.equal((await f.db.query("select count(*)::int n from pg_attribute where attrelid='public.needs'::regclass and attname='retention_terminal_at' and not attisdropped")).rows[0].n,0);
 assert.equal((await f.db.query('select count(*)::int n from public.needs where id=$1',[N])).rows[0].n,1);
 await f.db.exec(read('schema.sql'));await f.db.exec(read('definitions.sql'));await f.db.exec(read('backfill.sql'));
 assert.equal((await f.call('private.retention_task_candidate',[N])).kind,'ELIGIBLE');
 const at=(await f.db.query('select retention_terminal_at at from public.needs where id=$1',[N])).rows[0].at;
 assert.ok(Math.abs(Date.now()-at.getTime())<10000);
 assert.equal((await f.claim()).code,'POLICY_NOT_READY');
 await f.insert('private.retention_jobs',{account_id:A,conversation_id:null,need_id:N,dataset:'NEED_TERMINAL_NO_AGREEMENT',
  status:'BLOCKED',attempt_number:1,policy_id:POLICY,policy_sha256:'a'.repeat(64),source_sha256:'b'.repeat(64)});
 await assert.rejects(()=>f.db.exec(read('rollback.sql')),/O10_ROLLBACK_HAS_TASK_STATE/);
 await f.db.exec('rollback');
 assert.equal((await f.db.query('select count(*)::int n from private.retention_jobs where need_id=$1',[N])).rows[0].n,1);
});

test('existing export and closure owners cover task clocks and global cursor ownership after deletion',async t=>{
 const f=await fixture(t);await f.task();
 await f.db.exec(functionSource('private.closure_redaction_relations_v5'));
 // Metadata-only empty platform seam; this does not exercise Storage HTTP.
 await f.db.exec('create schema storage;create table storage.objects(name text,created_at timestamptz,bucket_id text);');
 // Actual source helpers, not a second export projection. Install recursively
 // without overwriting the two candidate definitions being verified.
 const candidate=new Set(['private.data_export_snapshot','private.data_export_dataset_catalog']);
 const installed=new Set(),queue=[...candidate];
 while(queue.length) {
  const name=queue.pop();if(installed.has(name)) continue;installed.add(name);
  const sql=functionSource(name);if(!candidate.has(name)) await f.db.exec(sql);
  for(const dep of sql.matchAll(/\bprivate\.[a-z_0-9]+(?=\()/g)) if(!installed.has(dep[0])) queue.push(dep[0]);
 }
 assert.equal(installed.size,19);
 await f.insert('public.ai_conversations',{id:C,account_id:B,purpose:'NEED_INTAKE',status:'ABANDONED'});
 const at=(await f.db.query('select retention_terminal_at at from public.needs where id=$1',[N])).rows[0].at;
 const global='00000000-0000-0000-0000-000000000000';
 await f.insert('private.retention_scan_cursors',{scope_id:global,conversation_id:C,abandoned_at:at,
  terminal_at:at,need_id:N,last_dataset:'NEED_TERMINAL_NO_AGREEMENT'});
 await f.insert('private.retention_scan_cursors',{scope_id:A,terminal_at:at,need_id:N,last_dataset:'NEED_TERMINAL_NO_AGREEMENT'});
 const catalog=await f.call('private.data_export_dataset_catalog');
 const datasets=catalog.filter(x=>['needs','ownRetentionCursor'].includes(x.key)).map(x=>({...x,mode:'INCLUDE'}));
 assert.ok(datasets.find(x=>x.key==='needs').fields.includes('retentionTerminalAt'));
 const exported=JSON.parse(await f.call('private.data_export_snapshot',[A,uid(789),{delivery:{datasets}},new Date().toISOString()]));
 assert.equal(exported.datasets.needs[0].id,N);
 assert.equal(new Date(exported.datasets.needs[0].retentionTerminalAt).getTime(),at.getTime());
 assert.deepEqual(exported.datasets.ownRetentionCursor,[{
  abandonedAt:null,conversationId:null,terminalAt:exported.datasets.needs[0].retentionTerminalAt,needId:N,lastDataset:'NEED_TERMINAL_NO_AGREEMENT'}]);
 const scope=await f.call('private.closure_redaction_scope_v5',['private.retention_scan_cursors']);
 const scoped=await f.db.query(`select t.scope_id from private.retention_scan_cursors t where (${scope}) order by t.scope_id`,[A]);
 assert.deepEqual(scoped.rows.map(x=>x.scope_id),[global,A]);
 const row=async()=> (await f.db.query('select to_jsonb(t) value from private.retention_scan_cursors t where scope_id=$1',[global])).rows[0].value;
 const applyPatch=async account=> f.call('private.closure_redaction_patch_v5',['private.retention_scan_cursors',await row(),account,uid(790)]);
 assert.deepEqual(await applyPatch(A),{operation:'UPDATE',patch:{terminal_at:null,need_id:null}});
 assert.deepEqual(await applyPatch(B),{operation:'UPDATE',patch:{abandoned_at:null,conversation_id:null}});
 // Actual retention removes the task; the job keeps the ownership witness.
 const j=await f.claim();assert.equal(j.kind,'CLAIMED');assert.equal((await f.execute(j)).status,'SUCCEEDED');
 assert.deepEqual(await applyPatch(A),{operation:'UPDATE',patch:{terminal_at:null,need_id:null}});
 assert.ok((await f.db.query(`select 1 from private.retention_scan_cursors t where t.scope_id=$2 and (${scope})`,[A,global])).rows.length);
 await f.db.query('update private.retention_scan_cursors set terminal_at=null,need_id=null where scope_id=$1',[global]);
 assert.equal(await applyPatch(A),null);
 const kept=await row();assert.equal(kept.conversation_id,C);assert.ok(kept.abandoned_at);
 const own=(await f.db.query('select to_jsonb(t) value from private.retention_scan_cursors t where scope_id=$1',[A])).rows[0].value;
 assert.deepEqual(await f.call('private.closure_redaction_patch_v5',['private.retention_scan_cursors',own,A,uid(790)]),{operation:'DELETE',patch:{}});
});
