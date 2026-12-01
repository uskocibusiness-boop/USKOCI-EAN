'use strict';
// Actual current signed Save, batch and binder on the older synthetic worker
// fixture. No hosted Auth, physical device, concurrency or Edge-provider proof.
const test=require('node:test'),fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),{randomUUID}=require('node:crypto');
const {fixture}=require('./worker-draft-activation-fixture.cjs');
const pre=require('./sql/worker_provider_capacity_release_20261130.preimage.json');
const read=n=>fs.readFileSync(path.join(__dirname,'sql','worker_provider_capacity_'+n+'_candidate.sql'),'utf8');
test('signed BOTH profile activation, late-binding rollback and exact replay',async()=>{const f=await fixture();try{
const service='Časovi stranih jezika',categoryId='00000000-0000-4000-8000-000000000802';
const ps=['ON_SITE','REMOTE'].map(mode=>({service,categoryId,action:'REUSE_EXISTING',mode,reason:'Synthetic existing two-mode service',...(mode==='REMOTE'?{handoff:{required:false}}:{})}));
const d=await f.savedDraft({proposals:ps});await f.install();
const r=await f.prepare(d.reopened.conversationId);assert.equal(r.canAccept,true);assert.equal(r.classificationState,'READY');
await f.db.exec(`set check_function_bodies=off;
create table private.provider_capacity_declarations_v1(account_id uuid not null,revision int not null check(revision>0),capacity text not null check(capacity in ('PRIVATE','BUSINESS')),client_request_id uuid not null,declared_at timestamptz not null default clock_timestamp(),category_id uuid,previous_revision int check(previous_revision>=0 and previous_revision<revision),primary key(account_id,revision),unique(account_id,client_request_id));

create table private.response_application_snapshots(response_id uuid,response_version int,worker_profile_id uuid,provider_capacity text,provider_capacity_revision int,provider_capacity_category_id uuid);
`);
const staged=fs.readFileSync(path.join(__dirname,'../supabase/migrations/20261129155908_provider_capacity_per_service_staged.sql'),'utf8');
await f.db.exec(staged.slice(staged.indexOf('CREATE FUNCTION private.provider_service_categories_v1('),staged.indexOf('CREATE FUNCTION private.provider_service_capacity_snapshot_v1(')));
for(const fn of pre.functions.filter(x=>!['private.closure_redaction_patch_v5','private.data_export_dataset_catalog','private.data_export_snapshot','private.data_export_policy_binding'].some(n=>x.signature.startsWith(n+'(')))){await f.db.exec(fn.definition);assert.equal(await f.value('select md5(prosrc) as value from pg_proc where oid=to_regprocedure($1)',[fn.signature]),fn.body_md5);}
await f.db.exec(read('binding'));await f.db.exec(read('interview'));
const sql=read('eligibility');await f.db.exec(sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1('),sql.indexOf('-- Keep the legacy owner-only reader')));
await f.db.exec('set check_function_bodies=on');
await assert.rejects(f.save(r),/WORKER_CAPACITY_REVIEW_REQUIRED/);
const incomplete=await f.prepare(r.conversationId,r.revision,true);assert.equal(incomplete.canAccept,false);assert.equal(incomplete.reviewedProviderCapacities[0].capacity,'UNKNOWN');
await f.db.query('update private.worker_ai_sessions set provider_capacity_draft=$2::jsonb where conversation_id=$1',[r.conversationId,JSON.stringify([{service,categoryId,capacity:'PRIVATE',previousRevision:0}])]);
const review=await f.prepare(r.conversationId,r.revision,true);assert.equal(review.canAccept,true);assert.deepEqual(review.reviewedProviderCapacities,[{service,categoryId,capacity:'PRIVATE',previousRevision:0}]);
const before=async()=>f.value(`select jsonb_build_object('profile',(select to_jsonb(p) from public.app_profiles p where id=$2),'conversation',(select to_jsonb(c) from public.ai_conversations c where id=$3),'saves',(select count(*) from private.worker_ai_saves where account_id=$1),'bindings',(select count(*) from private.work_taxonomy_worker_bindings_v1 where owner_account_id=$1),'batches',(select count(*) from private.work_taxonomy_review_batches_v1 where owner_account_id=$1),'declarations',(select count(*) from private.provider_capacity_declarations_v1 where account_id=$1),'modes',(select count(*) from private.taxonomy_confirmed_worker_modes_v1 where worker_account_id=$1 and active),'catalog',(select catalog_version from private.work_taxonomy_control where singleton)) as value`,[d.account,d.profile,r.conversationId]);
const initial=await before();
await f.db.exec(`create function private.fixture_fail_binding() returns trigger language plpgsql as $$begin raise exception 'FIXTURE_LATE_BINDING_FAILURE';end$$; create trigger fixture_fail_binding after insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.fixture_fail_binding();`);
const request=randomUUID();await assert.rejects(f.save(review,request),/FIXTURE_LATE_BINDING_FAILURE/);assert.deepEqual(await before(),initial);
await f.db.exec('drop trigger fixture_fail_binding on private.work_taxonomy_worker_bindings_v1;drop function private.fixture_fail_binding()');
const saved=await f.save(review,request);assert.equal(saved.profileStatus,'ACTIVE');
const cap=await f.value('select private.provider_service_capacity_snapshot_v1($1,$2) as value',[d.account,categoryId]);assert.equal(cap.capacity,'PRIVATE');assert.deepEqual(await f.save(review,request),saved);const after=await before();assert.equal(after.declarations,1);assert.equal(after.modes,2);assert.equal(after.saves,initial.saves+1);
}finally{await f.db.close()}});
