'use strict';
// Real candidate SQL and production Edge closure state machine. The fixture
// replaces policy/catalog admission and external HTTP only; no network calls.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),ts=require('typescript');
const {PGlite}=require('@electric-sql/pglite');
const {fixture,A,B,uid,crossing}=require('./export-parts-fixture.cjs');
const root=path.resolve(__dirname,'..'),dir=path.join(root,'scripts/lab/privacy-lifecycle-recovery-20261214');
const read=p=>fs.readFileSync(path.join(dir,p),'utf8').replace(/\r\n/g,'\n');
const pre=JSON.parse(read('preimage.json'));
const blocks=[...read('definitions.sql').matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?\$function\$;/g)];
const candidate=n=>blocks.find(m=>m[1]===n)[0];
const original=n=>pre.functions.find(f=>f.signature.startsWith(n+'(')).definition.trimEnd()+';';
function load(file){
 const code=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
 const module={exports:{}};new Function('require','module','exports',code)(p=>p.endsWith('.ts')?load(path.resolve(path.dirname(file),p)):require(path.resolve(path.dirname(file),p)),module,module.exports);return module.exports;
}
const {executeClosureStep}=load(path.join(root,'supabase/functions/uskoci-account-closure-worker/closure.ts'));
const GEN=uid(801),REQ=uid(802),AUTH=uid(803),ATT=uid(804),REL=uid(805);
async function closure(t,apply=true){
 const db=new PGlite();t.after(()=>db.close());
 await db.exec(`create schema private;create schema auth;create schema storage;create role service_role;
 create function auth.role() returns text language sql stable as $$select current_setting('test.role',true)$$;
 create function private.closure_account_key(u uuid) returns bigint language sql immutable as $$select hashtextextended(u::text,0)$$;
 create table private.closure_executions_v5(account_id uuid primary key,generation uuid unique,request_id uuid,binding jsonb,state text,receipt jsonb,last_checked_at timestamptz);
 create table private.closure_actions_v5(id uuid primary key default gen_random_uuid(),generation uuid,account_id uuid,kind text,bucket text,object_path text,
 attempt_id uuid default gen_random_uuid(),state text default 'PENDING',dispatched_at timestamptz,verified_at timestamptz,evidence text,
 unique(generation,bucket,object_path),check((state='PENDING')=(dispatched_at is null)));
 create table private.closure_redaction_steps_v5(generation uuid,state text);
 create table storage.objects(bucket_id text,name text,owner_id text);
 create table auth.users(id uuid primary key,deleted_at timestamptz,encrypted_password text,raw_user_meta_data jsonb,raw_app_meta_data jsonb,
 confirmation_token text,recovery_token text,email_change_token_current text,email_change_token_new text,phone_change_token text);
 create table auth.sessions(user_id uuid);create table auth.mfa_factors(user_id uuid);create table auth.refresh_tokens(user_id text,revoked boolean);
 create table auth.one_time_tokens(user_id uuid);create table auth.webauthn_credentials(user_id uuid);create table auth.identities(user_id uuid,identity_data jsonb);
 create table private.owned_media_assets(account_id uuid,storage_path text);create table private.agreement_photo_uploads_v5(account_id uuid,storage_path text);
 create table private.agreement_voice_uploads_v1(account_id uuid,storage_path text);create table private.group_media_uploads_v5(account_id uuid,storage_path text,kind text);
 create table private.data_export_artifacts(account_id uuid,object_path text,part_sha256 text[]);
 create function private.closure_erasure_lock_v5(u uuid) returns void language sql as $$select pg_advisory_xact_lock(private.closure_account_key(u))$$;
 create function private.closure_assert_current_v5(e private.closure_executions_v5) returns void language plpgsql as $$begin
 if current_setting('test.policy',true)='changed' then raise exception 'CLOSURE_POLICY_CHANGED';end if;end$$;
 create function private.closure_erasure_assert_current_v5(e private.closure_executions_v5) returns void language sql as $$select private.closure_assert_current_v5(e)$$;
 create function private.closure_auth_dispatched_v5(u uuid) returns boolean language sql as $$select exists(select 1 from private.closure_actions_v5 where account_id=u and kind='AUTH_IDENTITY_ERASE' and state<>'PENDING')$$;
 create function private.closure_erasure_media_protected_v5(u uuid,p text) returns boolean language sql as $$select false$$;
 create function private.closure_erasure_refresh_steps_v5(e private.closure_executions_v5) returns void language sql as $$select$$;
 create function private.closure_erasure_exceptions_v5(u uuid) returns text[] language sql as $$select case when current_setting('test.exception',true)='held' then ARRAY['SCOPED_EVIDENCE_REVIEW_REQUIRED'] else '{}'::text[] end$$;
 create function private.closure_erasure_progress_v5(e private.closure_executions_v5) returns jsonb language sql as $$select '{}'::jsonb$$;
 create function private.closure_action_document_v5(a private.closure_actions_v5,e private.closure_executions_v5) returns jsonb language sql as $$
 select jsonb_build_object('accountId',a.account_id,'requestId',e.request_id,'generation',a.generation,'actionId',a.id,'attemptId',a.attempt_id,
 'kind',a.kind,'state',a.state,'bucket',a.bucket,'objectPath',a.object_path,'policySha256',repeat('a',64))$$;
 insert into private.closure_executions_v5 values('${A}','${GEN}','${REQ}','{"adapterVersion":"OWNER_AF_D22_EVENT_ERASURE_V1"}','EXECUTING',null,null);
 insert into private.closure_actions_v5(id,generation,account_id,kind,attempt_id,state,dispatched_at) values
 ('${REL}','${GEN}','${A}','RELATIONAL_REDACT','${uid(806)}','VERIFIED',clock_timestamp()),
 ('${AUTH}','${GEN}','${A}','AUTH_IDENTITY_ERASE','${ATT}','PENDING',null);
 insert into auth.users(id,raw_user_meta_data,raw_app_meta_data) values('${A}','{}','{}');
 select set_config('test.role','service_role',false);`);
 for(const n of ['rpc_claim_account_closure_action_service','rpc_dispatch_account_closure_action_service','rpc_complete_account_closure_action_service'])await db.exec(original(n));
 if(apply)await db.exec(candidate('public.rpc_claim_account_closure_action_service'));
 const call=async(n,args)=>(await db.query('select public.'+n+'('+args.map((_,i)=>'$'+(i+1)).join(',')+') result',args)).rows[0].result;
 let loseAdmission=false,unknownRead=false,deletes=0;
 const transport={signal:new AbortController().signal,rpc:async(n,args)=>{const v=await call(n,Object.values(args));if(n==='rpc_dispatch_account_closure_action_service'&&loseAdmission){loseAdmission=false;throw Error('lost admission response before DELETE');}return v;},
 request:async(p,init)=>{assert.equal(p,'/auth/v1/admin/users/'+A);
  if(init.method==='DELETE'){deletes++;assert.deepEqual(JSON.parse(init.body),{should_soft_delete:true});await db.query('update auth.users set deleted_at=clock_timestamp(),raw_user_meta_data=\'{}\',raw_app_meta_data=\'{}\' where id=$1',[A]);return new Response('{}');}
  assert.equal(init.method,'GET');if(unknownRead)return new Response('{}',{status:503});
  const u=(await db.query('select id,deleted_at,raw_user_meta_data user_metadata,raw_app_meta_data app_metadata from auth.users where id=$1',[A])).rows[0];return new Response(JSON.stringify(u??{}),{status:u?200:404});}};
 const row=async()=>(await db.query('select * from private.closure_actions_v5 where id=$1',[AUTH])).rows[0];
 return {db,call,transport,row,step:()=>executeClosureStep(transport,A,GEN),lose:()=>{loseAdmission=true;},unknown:()=>{unknownRead=true;},deletes:()=>deletes,
  age:()=>db.query("update private.closure_actions_v5 set dispatched_at=clock_timestamp()-interval '16 minutes' where id=$1",[AUTH])};
}

test('lost admission before DELETE reproduces the preimage stall; candidate recovers only after the lease and fences the old attempt',async t=>{
 const f=await closure(t,false);f.lose();await assert.rejects(f.step(),/lost admission/);await f.age();
 for(let i=0;i<2;i++)assert.equal((await f.step()).code,'CLOSURE_OUTCOME_UNKNOWN');assert.equal(f.deletes(),0);
 await f.db.exec(candidate('public.rpc_claim_account_closure_action_service'));
 await f.db.query('update private.closure_actions_v5 set dispatched_at=clock_timestamp() where id=$1',[AUTH]);
 assert.equal((await f.step()).code,'CLOSURE_OUTCOME_UNKNOWN');assert.equal(f.deletes(),0);
 await f.age();assert.equal((await f.step()).kind,'STEP_VERIFIED');assert.equal(f.deletes(),1);assert.notEqual((await f.row()).attempt_id,ATT);
 await assert.rejects(f.call('rpc_complete_account_closure_action_service',[A,GEN,AUTH,ATT,'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED']),/CLOSURE_ATTEMPT_STALE/);
});

test('missing or erased Auth subjects never authorize a resend; an erased subject still reconciles without another DELETE',async t=>{
 const f=await closure(t);f.lose();await assert.rejects(f.step(),/lost admission/);await f.age();
 await f.db.query('delete from auth.users where id=$1',[A]);
 assert.equal((await f.step()).code,'CLOSURE_OUTCOME_UNKNOWN');assert.equal((await f.row()).attempt_id,ATT);assert.equal(f.deletes(),0);
 await f.db.query("insert into auth.users(id,deleted_at,raw_user_meta_data,raw_app_meta_data) values($1,clock_timestamp(),'{}','{}')",[A]);
 assert.equal((await f.step()).kind,'STEP_VERIFIED');assert.equal((await f.row()).attempt_id,ATT);assert.equal(f.deletes(),0);
});

test('re-admission still requires current policy, same generation, service role and clean relational/storage prerequisites',async t=>{
 const f=await closure(t);f.lose();await assert.rejects(f.step(),/lost admission/);await f.age();
 await f.db.exec("select set_config('test.policy','changed',false)");await assert.rejects(f.step(),/CLOSURE_POLICY_CHANGED/);assert.equal((await f.row()).attempt_id,ATT);
 await f.db.exec("select set_config('test.policy','',false),set_config('test.role','authenticated',false)");await assert.rejects(f.step(),/SERVICE_ROLE_REQUIRED/);
 await f.db.exec("select set_config('test.role','service_role',false)");
 await assert.rejects(f.call('rpc_claim_account_closure_action_service',[A,uid(999)]),/CLOSURE_GENERATION_STALE/);
 await f.db.query("update private.closure_actions_v5 set state='DISPATCHED' where id=$1",[REL]);
 const a=await f.call('rpc_claim_account_closure_action_service',[A,GEN]);assert.equal(a.kind,'RELATIONAL_REDACT');
 const auth=await f.row();await assert.rejects(f.call('rpc_dispatch_account_closure_action_service',[A,GEN,AUTH,auth.attempt_id]),/CLOSURE_RELATIONAL_NOT_CLEAN/);assert.equal(f.deletes(),0);
});

test('unknown post-DELETE reads never become completion or an immediate resend',async t=>{
 const f=await closure(t);f.unknown();assert.equal((await f.step()).code,'CLOSURE_OUTCOME_UNKNOWN');
 await f.age();assert.equal((await f.step()).code,'CLOSURE_OUTCOME_UNKNOWN');assert.equal(f.deletes(),1);assert.equal((await f.row()).state,'DISPATCHED');
});

async function exported(t){
 const f=await fixture(t);
 await f.db.exec(`create function private.retention_assert_media_path_available(p text) returns void language sql as $$select$$;`+original('private.retention_storage_write_fence')+
 `revoke all on function private.retention_storage_write_fence() from public;create trigger retention_storage_write_fence before insert or update on storage.objects for each row execute function private.retention_storage_write_fence();`);
 for(const n of ['private.retention_storage_write_fence','public.rpc_claim_data_export_cleanup','public.rpc_complete_data_export_cleanup'])await f.db.exec(candidate(n));
 const request=await f.request(),part=await f.claim(request.receiptId);
 const put=p=>f.db.query('insert into storage.objects values($1,$2)',['data-export-artifacts',p]);
 const expire=async()=>{await f.call('private.revoke_data_export_receipt',[request.receiptId,A]);await f.db.query("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 minute',cleanup_not_before=clock_timestamp()-interval '1 minute' where id=$1",[part.artifactGeneration]);};
 const cleanup=()=>f.call('public.rpc_claim_data_export_cleanup',[request.receiptId,A]);
 const settle=(claim,deleted)=>f.call('public.rpc_complete_data_export_cleanup',[request.receiptId,part.artifactGeneration,claim.cleanupAttemptId,deleted]);
 return {...f,part,request,put,expire,cleanup,settle};
}

test('verified export absence becomes terminal and idempotent, without repeated cleanup or audit; late uploads and renames fail',async t=>{
 const f=await exported(t);await f.put(f.part.objectPath);
 await assert.rejects(f.db.query("update storage.objects set name=name||'.moved'"),/EXPORT_ARTIFACT_PATH_IMMUTABLE/);
 await f.expire();const claim=await f.cleanup();
 await assert.rejects(f.settle(claim,true),/EXPORT_CLEANUP_OBJECT_PRESENT/);
 await f.db.exec('delete from storage.objects');await f.settle(claim,true);const first=await f.artifact();
 assert.equal(first.cleanup_deleted,true);assert.equal(first.cleanup_next_at,null);assert.ok(first.deleted_at);
 const count=async()=>(await f.db.query("select count(*)::int n from private.export_test_events where event_type='DATA_EXPORT_ARTIFACT_DELETED'")).rows[0].n;
 assert.equal(await count(),1);await f.settle(claim,true);assert.equal(await count(),1);
 for(let i=0;i<3;i++)assert.equal((await f.cleanup()).kind,'NONE');
 await assert.rejects(f.put(f.part.objectPath),/EXPORT_ATTEMPT_STALE/);assert.equal(await count(),1);
});

test('cleanup retries uncertain outcomes with the existing cadence; legacy successful polls get one final fenced pass',async t=>{
 const f=await exported(t);await f.expire();const claim=await f.cleanup();await f.settle(claim,false);
 assert.equal((await f.artifact()).cleanup_deleted,false);assert.ok((await f.artifact()).cleanup_next_at);assert.equal((await f.cleanup()).kind,'NONE');
 await f.db.exec("update private.data_export_artifacts set cleanup_deleted=true,deleted_at=clock_timestamp(),cleanup_next_at=clock_timestamp()-interval '1 minute'");
 const last=await f.cleanup();assert.equal(last.kind,'CLAIMED');await f.settle(last,true);assert.equal((await f.cleanup()).kind,'NONE');
});

test('producer commits require the live exact generation and bounded multipart path; expired leases fail even before cleanup',async t=>{
 const f=await exported(t);await assert.rejects(f.put(f.part.objectPath+'.1.part'),/EXPORT_ATTEMPT_STALE/);
 await assert.rejects(f.put(f.part.objectPath.replace(A,B)),/DATA_EXPORT_REQUEST_NOT_FOUND/);
 await f.db.exec("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 second'");
 await assert.rejects(f.put(f.part.objectPath),/EXPORT_ATTEMPT_STALE/);
 await f.db.query('insert into storage.objects values($1,$2)',['profile-media',A+'/other.jpg']);
 await f.db.query('insert into storage.objects values($1,$2)',['agreement-voice',A+'/other.m4a']);
});

test('multipart cleanup checks every immutable expected path',async t=>{
 const f=await fixture(t);await f.source(crossing());const req=await f.request(),part=await f.claim(req.receiptId);
 for(const n of ['public.rpc_claim_data_export_cleanup','public.rpc_complete_data_export_cleanup'])await f.db.exec(candidate(n));
 await f.call('private.revoke_data_export_receipt',[req.receiptId,A]);await f.db.exec("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 minute',cleanup_not_before=clock_timestamp()-interval '1 minute'");
 const claim=await f.call('public.rpc_claim_data_export_cleanup',[req.receiptId,A]);assert.equal(claim.partCount,2);
 await f.db.query('insert into storage.objects values($1,$2)',['data-export-artifacts',part.objectPath+'.1.part']);
 await assert.rejects(f.call('public.rpc_complete_data_export_cleanup',[req.receiptId,part.artifactGeneration,claim.cleanupAttemptId,true]),/EXPORT_CLEANUP_OBJECT_PRESENT/);
 await f.db.exec('delete from storage.objects');await f.call('public.rpc_complete_data_export_cleanup',[req.receiptId,part.artifactGeneration,claim.cleanupAttemptId,true]);
 assert.equal((await f.call('public.rpc_claim_data_export_cleanup',[req.receiptId,A])).kind,'NONE');
});

test('existing scheduler is idle for terminal cleanup, and the candidate/rollback preserve captured body hashes and ACLs',async t=>{
 const f=await exported(t);await f.expire();await f.settle(await f.cleanup(),true);
 await f.db.exec(`create schema vault;create schema net;create table vault.decrypted_secrets(name text,decrypted_secret text);
 insert into vault.decrypted_secrets values('uskoci_edge_base_url','https://abcdefghijklmnopqrst.supabase.co'),('uskoci_edge_worker_key','synthetic-worker-key');
 create table public.notification_deliveries(channel text,push_started_at timestamptz,state text);
 create table public.notification_push_attempts(transport_state text,outcome text,error_code text,lease_id uuid,lease_until timestamptz,ticket_received_at timestamptz);
 create table private.closure_executions_v5(state text);create table private.retention_storage_actions(state text);
 create table private.test_calls(url text);create function net.http_post(url text,body jsonb,headers jsonb,timeout_milliseconds integer) returns bigint language sql as $$insert into private.test_calls values(url) returning 1::bigint$$;
 create function private.closure_erasure_binding_v5() returns jsonb language sql as $$select null::jsonb$$;
 create function private.retention_need_binding() returns jsonb language sql as $$select null::jsonb$$;
 create function private.retention_agreement_binding() returns jsonb language sql as $$select null::jsonb$$;
 create function private.retention_upload_binding() returns jsonb language sql as $$select null::jsonb$$;
 create function private.retention_ai_source_ready() returns boolean language sql as $$select true$$;`);
 await f.db.exec(original('private.edge_worker_tick_v5'));await f.db.exec(candidate('private.edge_worker_tick_v5'));
 assert.equal((await f.call('private.edge_worker_tick_v5')).workers.DATA_EXPORT,'IDLE');
 assert.equal((await f.db.query('select count(*)::int n from private.test_calls')).rows[0].n,0);
 const hashes=JSON.parse(read('manifest.json')).changedFunctions.filter(x=>/data_export_cleanup|storage_write_fence|edge_worker_tick/.test(x.signature));
 for(const h of hashes){const row=(await f.db.query('select md5(prosrc) hash from pg_proc where oid=$1::regprocedure',[h.signature])).rows[0];assert.equal(row.hash,h.postBodyMd5);}
 const aclBefore=(await f.db.query("select proacl::text acl from pg_proc where oid='private.retention_storage_write_fence()'::regprocedure")).rows[0].acl;
 for(const n of ['private.retention_storage_write_fence','rpc_claim_data_export_cleanup','rpc_complete_data_export_cleanup','private.edge_worker_tick_v5'])await f.db.exec(original(n));
 for(const h of hashes){const row=(await f.db.query('select md5(prosrc) hash from pg_proc where oid=$1::regprocedure',[h.signature])).rows[0];assert.equal(row.hash,h.preBodyMd5);}
 assert.equal((await f.db.query("select proacl::text acl from pg_proc where oid='private.retention_storage_write_fence()'::regprocedure")).rows[0].acl,aclBefore);
 assert.equal((await f.artifact()).cleanup_deleted,true,'rollback preserves ledger outcomes');
 assert.equal((await f.cleanup()).kind,'CLAIMED','old polling semantics restored exactly');
});
