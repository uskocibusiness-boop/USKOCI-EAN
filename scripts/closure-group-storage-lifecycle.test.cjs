'use strict';
// Actual captured/repaired start, claim and dispatch routines and actual media
// protection predicate. Technical seal/session/relational execution are explicit
// local seams. This proves Storage scheduling/hold recovery, not complete R10.
const {test}=require('node:test');const assert=require('node:assert/strict');
const fs=require('node:fs');const path=require('node:path');const{createHash}=require('node:crypto');const{PGlite}=require('@electric-sql/pglite');
const dir=path.join(__dirname,'lab/final-runtime-20261211');
const pre=JSON.parse(fs.readFileSync(path.join(dir,'lifecycle-preimage.json'),'utf8'));
const source=name=>pre.functions.find(f=>f.signature.split('(')[0]===name).definition+';';
const closureNames=['public.rpc_start_account_closure_execution','public.rpc_claim_account_closure_action_service'];
const hash=(algorithm,value)=>createHash(algorithm).update(value).digest('hex');
function closureDefinitions(text){
 const found=[...text.matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;/g)]
  .filter(match=>closureNames.includes(match[1]));
 assert.deepEqual(found.map(match=>match[1]).sort(),[...closureNames].sort());
 return found.map(match=>match[0]).join('\n');
}
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const A=id(1),B=id(2),R=id(3),H='a'.repeat(64);
const voice=`${A}/group-voice-v5/${id(10)}/${H}.m4a`,photo=`${A}/group-photo-v5/${id(11)}/${H}.jpg`;
const exportBase=`${A}/${id(80)}/${id(81)}.json`,foreignExportBase=`${B}/${id(82)}/${id(83)}.json`;
async function fixture(patched=true,closureSource=null){
 const db=new PGlite();try{
  await db.exec(`create schema private;create schema auth;create schema storage;
   create schema extensions;create function extensions.digest(b text,alg text)returns bytea language sql as $$select sha256(convert_to(b,'UTF8'))$$;
   create function auth.uid()returns uuid language sql as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
   create function auth.role()returns text language sql as $$select current_setting('test.role',true)$$;
   create function private.support_auth_v5(a uuid)returns uuid language plpgsql as $$begin if a is distinct from auth.uid() then raise exception 'AUTH_CONTEXT_CHANGED';end if;return a;end$$;
   create table private.account_closure_requests(account_id uuid,id uuid,revision int,state text,updated_at timestamptz);
   create table private.closure_executions_v5(account_id uuid primary key,request_id uuid,generation uuid default gen_random_uuid() unique,policy_id uuid,policy_sha256 text,binding jsonb,requested_at timestamptz default now(),state text default 'EXECUTING',last_checked_at timestamptz,receipt jsonb);
   create table private.closure_start_commands_v5(account_id uuid,client_request_id uuid,input_sha256 text,receipt jsonb);
   create table private.closure_actions_v5(id uuid default gen_random_uuid() primary key,generation uuid,account_id uuid,kind text,bucket text,object_path text,attempt_id uuid default gen_random_uuid(),state text default 'PENDING',dispatched_at timestamptz,verified_at timestamptz,evidence text,unique(generation,bucket,object_path),check((state='PENDING')=(dispatched_at is null)));
   create table private.closure_redaction_steps_v5(action_id uuid,account_id uuid,generation uuid,ordinal bigint,relation_name text,state text default 'PENDING');
   create table private.closure_scope_sources_v5(account_id uuid,generation uuid,agreement_id uuid,source_kind text,source_id text,scope_author uuid);
   create table public.agreements(id uuid,requester_account_id uuid,worker_account_id uuid);
   create table public.agreement_versions(agreement_id uuid,version int,terms jsonb);
   create table public.agreement_change_proposals(id uuid,agreement_id uuid,base_version int,proposed_terms jsonb,proposed_by_account_id uuid);
   create table storage.objects(bucket_id text,name text,owner_id text);
   create table private.owned_media_assets(id uuid,account_id uuid,storage_path text,conversation_id uuid);
   create table private.agreement_photo_uploads_v5(id uuid,account_id uuid,storage_path text);
   create table private.agreement_voice_uploads_v1(id uuid,account_id uuid,storage_path text);
   create table private.group_media_uploads_v5(id uuid,account_id uuid,kind text,storage_path text);
   create table private.data_export_artifacts(account_id uuid,object_path text,part_sha256 text[]);
   create table private.retention_holds(account_id uuid,active boolean,conversation_id uuid);
   create table private.media_evidence_gaps_v5(account_id uuid);
   create table private.agreement_media_snapshots_v5(account_id uuid,state text);
   create table private.media_evidence_refs_v5(account_id uuid,asset_id uuid);
   create function private.closure_erasure_lock_v5(uuid)returns void language sql as $$select$$;
   create function private.closure_erasure_scope_author_v5(uuid,int)returns uuid language sql as $$select null::uuid$$;
   create function private.closure_erasure_hard_blockers_v5(uuid)returns text[] language sql as $$select '{}'::text[]$$;
   create function private.closure_erasure_exceptions_v5(uuid)returns text[] language sql as $$select '{}'::text[]$$;
   create function private.closure_erasure_progress_v5(private.closure_executions_v5)returns jsonb language sql as $$select '{}'::jsonb$$;
   create function private.closure_redaction_relations_v5()returns text[] language sql as $$select array['private.group_media_uploads_v5']$$;
   create function private.closure_erasure_binding_v5()returns jsonb language sql as $$select jsonb_build_object('adapterVersion','OWNER_AF_D22_EVENT_ERASURE_V1','sha256',repeat('b',64))$$;
   create function private.closure_account_restricted(a uuid)returns boolean language sql as $$select exists(select 1 from private.closure_executions_v5 where account_id=a)$$;
   create function private.closure_erasure_assert_current_v5(private.closure_executions_v5)returns void language sql as $$select$$;
   create function private.closure_assert_current_v5(private.closure_executions_v5)returns void language sql as $$select$$;
   create function private.closure_erasure_refresh_steps_v5(private.closure_executions_v5)returns void language sql as $$select$$;
   insert into private.account_closure_requests values('${A}','${R}',1,'NOT_READY',now());
   insert into private.group_media_uploads_v5 values('${id(10)}','${A}','VOICE','${voice}'),('${id(11)}','${A}','PHOTO','${photo}');
   insert into storage.objects values('agreement-voice','${voice}','${A}'),('profile-media','${photo}','${A}'),('profile-media','${B}/foreign.jpg','${B}');
   insert into private.media_evidence_refs_v5 values('${A}','${id(10)}');
   select set_config('test.uid','${A}',false),set_config('test.role','authenticated',false);`);
  await db.exec(source('private.closure_erasure_media_protected_v5')+source('private.closure_action_document_v5')+source('private.closure_auth_dispatched_v5'));
  await db.exec(patched?fs.readFileSync(path.join(dir,'lifecycle/definitions.sql'),'utf8'):
   source('public.rpc_start_account_closure_execution')+source('public.rpc_claim_account_closure_action_service')+source('public.rpc_dispatch_account_closure_action_service'));
  if(closureSource!==null)await db.exec(closureDefinitions(closureSource));
  const start=async()=> (await db.query('select public.rpc_start_account_closure_execution($1,$2,1,$3,$4) v',[A,R,id(4),'b'.repeat(64)])).rows[0].v;
  const claim=async g=>{await db.exec("select set_config('test.role','service_role',false)");return(await db.query('select public.rpc_claim_account_closure_action_service($1,$2) v',[A,g])).rows[0].v;};
  return{db,start,claim};
 }catch(e){await db.close();throw e;}
}
async function multipartArtifacts(db){
 // Deliberately absent Storage metadata for part 1: its deletion path must be
 // discovered from the immutable artifact manifest, including after restart.
 await db.query('insert into private.data_export_artifacts values($1,$2,$3),($4,$5,$3)',[A,exportBase,[H,'b'.repeat(64)],B,foreignExportBase]);
 await db.query('insert into storage.objects values($1,$2,$3),($1,$4,$5)',[
  'data-export-artifacts',exportBase,A,foreignExportBase,B]);
}
test('captured closure incorrectly queues protected group voice; repaired start leaves both media bucket holds intact',async()=>{
 for(const patched of [false,true]){
  const f=await fixture(patched);try{
   const receipt=await f.start();
   const actions=(await f.db.query("select bucket,object_path from private.closure_actions_v5 where kind='STORAGE_DELETE' order by bucket")).rows;
   assert.equal(actions.some(a=>a.object_path===voice),!patched);
   assert.equal(actions.filter(a=>a.object_path===photo).length,1);
   assert.equal(actions.some(a=>a.object_path.startsWith(B+'/')),false);
   assert.equal((await f.start()).generation,receipt.generation,'exact start replay is preserved');
  }finally{await f.db.close();}
 }
});
test('resolved scoped group voice evidence is scheduled once before relational work resumes',async()=>{
 const f=await fixture();try{
  const receipt=await f.start();
  // Existing photo deletion has completed; the only remaining object is held.
  await f.db.exec(`delete from storage.objects where name='${photo}';update private.closure_actions_v5 set state='VERIFIED',dispatched_at=now(),verified_at=now(),evidence='STORAGE_OBJECT_ABSENT' where object_path='${photo}';`);
  assert.equal((await f.claim(receipt.generation)).kind,'RELATIONAL_REDACT');
  await f.db.exec('delete from private.media_evidence_refs_v5');
  const first=await f.claim(receipt.generation),again=await f.claim(receipt.generation);
  assert.equal(first.kind,'STORAGE_DELETE');assert.equal(first.bucket,'agreement-voice');assert.equal(first.objectPath,voice);
  assert.equal(again.actionId,first.actionId);assert.equal(again.attemptId,first.attemptId);
  assert.equal((await f.db.query('select count(*)::int n from private.closure_actions_v5 where object_path=$1',[voice])).rows[0].n,1);
 }finally{await f.db.close();}
});
test('dispatch refuses protected group voice before recording any destructive admission',async()=>{
 const f=await fixture();try{
  const receipt=await f.start();
  const a=(await f.db.query(`insert into private.closure_actions_v5(generation,account_id,kind,bucket,object_path) values($1,$2,'STORAGE_DELETE','agreement-voice',$3) returning id,attempt_id`,[receipt.generation,A,voice])).rows[0];
  await f.db.exec("select set_config('test.role','service_role',false)");
  const dispatch=()=>f.db.query('select public.rpc_dispatch_account_closure_action_service($1,$2,$3,$4) v',[A,receipt.generation,a.id,a.attempt_id]);
  await assert.rejects(dispatch(),e=>e.message==='CLOSURE_SCOPED_EXCEPTION');
  assert.equal((await f.db.query('select state from private.closure_actions_v5 where id=$1',[a.id])).rows[0].state,'PENDING');
  await f.db.exec('delete from private.media_evidence_refs_v5');
  assert.equal((await dispatch()).rows[0].v.admitted,true);
  assert.equal((await dispatch()).rows[0].v.admitted,false);
 }finally{await f.db.close();}
});
test('exact native candidate 49138590337 starts multipart closure but claim reproduces 42703 before any dispatch',async t=>{
 const archived=fs.readFileSync(path.join(__dirname,'lab/fresh-install-20261211/ci/run-49138590337/isolated-candidate-application.sql'));
 assert.equal(hash('sha256',archived),'ada7aa6ea73562b6085d6782ebee8485e2d3ef3b7e0f19e0e4c17dcbfaf412b8');
 const old=closureDefinitions(archived.toString('utf8'));
 const claimBody=old.match(/FUNCTION public\.rpc_claim_account_closure_action_service\([\s\S]*?AS \$function\$([\s\S]*?)\$function\$/)[1];
 assert.equal(hash('md5',claimBody),'07bb86e336f7da12bb3c41522833b57f');
 const f=await fixture(true,old);try{
  await multipartArtifacts(f.db);const started=await f.start();
  const queued=(await f.db.query("select object_path from private.closure_actions_v5 where bucket='data-export-artifacts' order by object_path")).rows.map(row=>row.object_path);
  assert.deepEqual(queued,[exportBase,exportBase+'.1.part']);
  await assert.rejects(f.claim(started.generation),error=>{
   assert.equal(error.code,'42703');assert.equal(error.message,'record "a" has no field "part_sha256"');
   t.diagnostic('Exact archived claim reproduced SQLSTATE 42703: record "a" has no field "part_sha256"');return true;
  });
  assert.equal((await f.db.query("select count(*)::int n from private.closure_actions_v5 where state<>'PENDING'")).rows[0].n,0);
 }finally{await f.db.close();}
});
test('current multipart start and claim preserve each owned path, idempotent replay and scoped hold recovery',async()=>{
 const current=fs.readFileSync(path.join(__dirname,'lab/export-parts-20261213/definitions.sql'),'utf8');
 const f=await fixture(true,current);try{
  await multipartArtifacts(f.db);
  const started=await f.start(),replayed=await f.start();
  assert.equal(started.state,'EXECUTING');assert.equal(replayed.generation,started.generation);assert.equal(replayed.idempotentReplay,true);
  const storageActions=async()=> (await f.db.query("select bucket,object_path,state from private.closure_actions_v5 where kind='STORAGE_DELETE' order by bucket,object_path")).rows;
  assert.deepEqual(await storageActions(),[
   {bucket:'data-export-artifacts',object_path:exportBase,state:'PENDING'},
   {bucket:'data-export-artifacts',object_path:exportBase+'.1.part',state:'PENDING'},
   {bucket:'profile-media',object_path:photo,state:'PENDING'},
  ]);
  const claimSQL='select public.rpc_claim_account_closure_action_service($1,$2) v';
  await assert.rejects(f.db.query(claimSQL,[A,started.generation]),error=>error.code==='42501'&&error.message==='SERVICE_ROLE_REQUIRED');
  await f.db.exec("select set_config('test.role','service_role',false)");
  await assert.rejects(f.db.query(claimSQL,[B,started.generation]),error=>error.code==='PT409'&&error.message==='CLOSURE_GENERATION_STALE');
  const seen=[];
  for(let index=0;index<3;index++){
   const action=await f.claim(started.generation),again=await f.claim(started.generation);
   assert.equal(action.kind,'STORAGE_DELETE');assert.equal(action.state,'PENDING');
   assert.equal(again.actionId,action.actionId);assert.equal(again.attemptId,action.attemptId);assert.equal(again.objectPath,action.objectPath);
   assert.ok([exportBase,exportBase+'.1.part',photo].includes(action.objectPath));seen.push(action.objectPath);
   // Explicit fixture seam: acknowledge verified same-path absence so the
   // actual claim function must select the next action, never a duplicate.
   await f.db.query('delete from storage.objects where bucket_id=$1 and name=$2',[action.bucket,action.objectPath]);
   await f.db.query("update private.closure_actions_v5 set state='VERIFIED',dispatched_at=now(),verified_at=now(),evidence='STORAGE_OBJECT_ABSENT' where id=$1",[action.actionId]);
  }
  assert.deepEqual(seen.sort(),[exportBase,exportBase+'.1.part',photo].sort());
  assert.equal((await f.claim(started.generation)).kind,'RELATIONAL_REDACT');
  assert.equal((await storageActions()).length,3,'verified actions keep their unique identity on every refresh');
  assert.equal((await f.db.query('select count(*)::int n from storage.objects where name=$1',[voice])).rows[0].n,1);
  assert.equal((await f.db.query('select count(*)::int n from storage.objects where name=$1',[foreignExportBase])).rows[0].n,1);
  await f.db.exec('delete from private.media_evidence_refs_v5');
  const resolved=await f.claim(started.generation),again=await f.claim(started.generation);
  assert.equal(resolved.kind,'STORAGE_DELETE');assert.equal(resolved.bucket,'agreement-voice');assert.equal(resolved.objectPath,voice);
  assert.equal(again.actionId,resolved.actionId);assert.equal(again.attemptId,resolved.attemptId);
  const final=await storageActions();assert.equal(final.length,4);assert.equal(final.filter(row=>row.state==='VERIFIED').length,3);
  assert.equal(final.filter(row=>row.object_path===voice).length,1);assert.equal(final.some(row=>row.object_path.startsWith(B+'/')),false);
 }finally{await f.db.close();}
});
