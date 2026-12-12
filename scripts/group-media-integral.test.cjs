'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const ROOT=path.join(__dirname,'lab/group-media-20261211'),RECOVERY=path.join(__dirname,'lab/group-media-recovery-20261211');const pre=JSON.parse(fs.readFileSync(path.join(ROOT,'live-preimage.json'),'utf8'));
const source=name=>pre.find(x=>x.signature.startsWith(name+'(')).definition+';';
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;const R=id(1),W1=id(2),W2=id(3),W3=id(4),OUT=id(5),N=id(10),A1=id(20),A2=id(21),A3=id(22),S=id(90);
const set=(db,who,role='authenticated')=>db.query("select set_config('test.uid',$1,false),set_config('test.role',$2,false)",[who,role]);
async function fixture(){const db=new PGlite();try{await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema private;create schema auth;create schema extensions;create schema storage;
 create function auth.uid() returns uuid language sql as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
 create function auth.role() returns text language sql as $$select coalesce(nullif(current_setting('test.role',true),''),'authenticated')$$;
 create function extensions.digest(b bytea,alg text) returns bytea language sql as $$select sha256(b)$$;
 create table public.app_accounts(id uuid primary key);create table public.needs(id uuid primary key,status text,requester_account_id uuid,title text default 'Zadatak');
 create table public.app_profiles(id uuid primary key,account_id uuid,display_name text);
 create table public.agreements(id uuid primary key,need_id uuid,requester_account_id uuid,worker_account_id uuid,worker_profile_id uuid,status text);
 alter table public.agreements add column requester_profile_id uuid;
 create table public.agreement_messages(id uuid,agreement_id uuid,created_at timestamptz,sender_account_id uuid,body text,voice_asset_id uuid,photo_asset_ids uuid[]);
 create table public.agreement_invalidations_v1(agreement_id uuid primary key,revision bigint not null);
 create table private.group_conversations_v5(id uuid primary key default gen_random_uuid(),need_id uuid unique,requester_account_id uuid,sequence bigint default 0);
 create table private.group_memberships_v5(group_id uuid,agreement_id uuid unique,account_id uuid,profile_id uuid,joined_sequence bigint,ended_sequence bigint,joined_at timestamptz default now(),ended_at timestamptz);
 create table private.group_messages_v5(id uuid primary key default gen_random_uuid(),group_id uuid,sequence bigint,sender_account_id uuid,client_request_id uuid,
  body text not null constraint group_messages_v5_body_check check(char_length(body) between 1 and 2000 and body=btrim(body)),body_sha256 text,created_at timestamptz default clock_timestamp(),unique(sender_account_id,client_request_id));
 create table private.group_message_visibility_v5(message_id uuid,account_id uuid,read_at timestamptz,primary key(message_id,account_id));
 create table private.test_closed(account_id uuid);create table private.test_blocks(a uuid,b uuid);create table private.test_sessions(account_id uuid,session_id uuid);
 create function private.push_session_valid(a uuid,s uuid) returns boolean language sql as $$select exists(select 1 from private.test_sessions where account_id=a and session_id=s)$$;
 create function private.support_auth_v5(expected uuid)returns uuid language plpgsql as $$begin if auth.uid() is distinct from expected or auth.role()<>'authenticated' then raise exception 'AUTH_CONTEXT_CHANGED';end if;return auth.uid();end$$;
 create function private.closure_assert_open(a uuid,b uuid) returns void language plpgsql as $$begin if exists(select 1 from private.test_closed where account_id in(a,b))then raise exception 'ACCOUNT_CLOSING';end if;end$$;
 create function private.closure_account_restricted(a uuid) returns boolean language sql as $$select exists(select 1 from private.test_closed where account_id=a)$$;
 create function private.safety_pair_blocked(a uuid,b uuid) returns boolean language sql as $$select exists(select 1 from private.test_blocks t where(t.a,t.b)in((a,b),(b,a)))$$;
 create function private.safety_pair_key(a uuid,b uuid) returns bigint language sql as $$select 1::bigint$$;
 create function private.closure_account_key(a uuid) returns bigint language sql as $$select 2::bigint$$;
 create function private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb)returns boolean language sql as $$select false$$;
 create table private.closure_executions_v5(account_id uuid,generation uuid,state text,binding jsonb);
 create table private.closure_actions_v5(account_id uuid,generation uuid,kind text,state text,bucket text,object_path text);
 create function private.closure_assert_current_v5(private.closure_executions_v5)returns void language sql as $$select$$;
 create function private.media_evidence_key_v5(uuid)returns bigint language sql as $$select 3::bigint$$;
 create function private.closure_erasure_media_protected_v5(uuid,text)returns boolean language sql as $$select false$$;
 create table private.closure_dataset_catalog_v5(data_class text,relations text[]);insert into private.closure_dataset_catalog_v5 values('MEDIA_OBJECTS','{}');
 create table storage.objects(id uuid default gen_random_uuid(),bucket_id text,name text,last_accessed_at timestamptz);
 insert into public.app_accounts values('${R}'),('${W1}'),('${W2}'),('${W3}'),('${OUT}');
 insert into private.test_sessions select id,'${S}' from public.app_accounts;
 insert into public.needs(id,status,requester_account_id) values('${N}','OPEN','${R}');`);
 await db.exec(source('private.group_member_v5')+source('private.group_can_send_v5')+source('private.group_sync_agreement_v5'));
 await db.exec(fs.readFileSync(path.join(ROOT,'domain.sql'),'utf8'));
 await db.exec(fs.readFileSync(path.join(ROOT,'guards.sql'),'utf8'));
 await db.exec(fs.readFileSync(path.join(RECOVERY,'domain.sql'),'utf8'));
 const add=async(agreement,worker)=>{await db.query('insert into public.agreements(id,need_id,requester_account_id,worker_account_id,worker_profile_id,status) values($1,$2,$3,$4,$4,\'CONFIRMED\')',[agreement,N,R,worker]);await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[agreement]);};
 await add(A1,W1);assert.equal((await db.query('select count(*)::int n from private.group_conversations_v5')).rows[0].n,0);
 await add(A2,W2);const G=(await db.query('select id from private.group_conversations_v5')).rows[0].id;
 async function call(who,key,op,input={}){await set(db,who,'service_role');return(await db.query('select public.rpc_group_media_upload_service_v5($1,$2,$3,$4,$5,$6) r',[who,S,G,key,op,input])).rows[0].r;}
 async function ready(who,key,kind='PHOTO'){
  let t=await call(who,key,'CLAIM',{kind,sha256:'a'.repeat(64),byteSize:100,contentType:kind==='PHOTO'?'image/png':'audio/mp4'});
  const asset=t.receipt.assetId;t=await call(who,key,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,...(kind==='PHOTO'?{width:20,height:20}:{durationMs:2500})});
  t=await call(who,key,'DISPATCH');assert.equal(t.acquired,true);assert.equal((await call(who,key,'DISPATCH')).acquired,false);
  await db.query('insert into storage.objects(bucket_id,name)values($1,$2)',[kind==='PHOTO'?'profile-media':'agreement-voice',t.path]);
  await call(who,key,'SETTLE',{sha256:'b'.repeat(64),outcome:'STORED'});return asset;
 }
 async function send(who,key,asset,body=''){await set(db,who);return(await db.query('select public.rpc_send_group_media_message_v5($1,$2,$3,$4,$5) r',[who,G,key,body,asset])).rows[0].r;}
 async function read(who,message,asset){await set(db,who,'service_role');return(await db.query('select public.rpc_group_media_read_service_v5($1,$2,$3,$4,$5) r',[who,S,G,message,asset])).rows[0].r;}
 return{db,G,add,call,ready,send,read};}catch(e){await db.close();throw e;}
}
test('O27 photos/voice share sequencer, real 1→2 admission, O28 history and 2→1→0 authority',async()=>{
 const f=await fixture(),{db,G}=f;try{
  const photo=await f.ready(W1,id(31)),sent=await f.send(W1,id(31),photo);assert.equal(sent.sequence,'1');assert.equal(sent.mediaAssetId,photo);
  await set(db,R);let inbox=(await db.query('select public.rpc_list_my_conversations_v1($1) r',[R])).rows[0].r;assert.equal(inbox.items.length,1);assert.equal(inbox.items[0].lastMessage.kind,'PHOTO');
  assert.equal((await f.send(W1,id(31),photo)).idempotentReplay,true);await assert.rejects(f.send(W1,id(31),photo,'changed'),/GROUP_MESSAGE_KEY_REUSED/);
  const voice=await f.ready(W2,id(32),'VOICE'),v=await f.send(W2,id(32),voice);assert.equal(v.sequence,'2');assert.equal((await f.read(R,v.messageId,voice)).bucket,'agreement-voice');
  await set(db,R);inbox=(await db.query('select public.rpc_list_my_conversations_v1($1) r',[R])).rows[0].r;assert.equal(inbox.items[0].lastMessage.kind,'VOICE');assert.equal(inbox.items[0].lastMessage.preview,null);
  await assert.rejects(f.read(OUT,v.messageId,voice),/GROUP_NOT_AVAILABLE/);
  await f.add(A3,W3);assert.equal((await f.read(W3,sent.messageId,photo)).assetId,photo); // actual first-admission history grant
  await db.query("update public.agreements set status='CANCELLED' where id=$1",[A3]);await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[A3]);
  await db.query("update public.agreements set status='CANCELLED' where id=$1",[A2]);await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[A2]);
  assert.equal((await f.read(W2,v.messageId,voice)).assetId,voice);await assert.rejects(f.call(W2,id(33),'CLAIM',{kind:'VOICE',sha256:'c'.repeat(64),byteSize:100,contentType:'audio/mp4'}),/GROUP_READ_ONLY/);
  const newer=await f.ready(W1,id(34)),last=await f.send(W1,id(34),newer);await assert.rejects(f.read(W2,last.messageId,newer),/MEDIA_NOT_FOUND/);await assert.rejects(f.read(W3,last.messageId,newer),/MEDIA_NOT_FOUND/);
  await db.query("update public.agreements set status='CANCELLED' where id=$1",[A1]);await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[A1]);
  assert.equal((await f.send(W1,id(34),newer)).idempotentReplay,true);await assert.rejects(f.call(R,id(35),'CLAIM',{kind:'PHOTO',sha256:'c'.repeat(64),byteSize:100,contentType:'image/jpeg'}),/GROUP_READ_ONLY/);
  await set(db,R);const messages=(await db.query('select public.rpc_read_group_messages_v5($1,$2) r',[R,G])).rows[0].r.messages;assert.deepEqual(messages.map(m=>m.media.kind),['PHOTO','VOICE','PHOTO']);
 }finally{await db.close();}
});
test('group media session, ownership, immutable Storage and cancel-before-claim fences',async()=>{
 const f=await fixture(),{db,G}=f;try{
  const acl=(await db.query(`select has_function_privilege('authenticated','public.rpc_group_media_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE') upload,
   has_function_privilege('authenticated','public.rpc_group_media_read_service_v5(uuid,uuid,uuid,uuid,uuid)','EXECUTE') binary,
   has_function_privilege('authenticated','private.group_message_write_v5(uuid,uuid,uuid,text,uuid)','EXECUTE') writer`)).rows[0];assert.deepEqual(acl,{upload:false,binary:false,writer:false});
  await set(db,W1,'service_role');await assert.rejects(db.query("select public.rpc_group_media_upload_service_v5($1,$2,$3,$4,'READ','{}')",[W1,id(91),G,id(41)]),/AUTH_REQUIRED/);
  await f.call(W1,id(42),'CANCEL',{kind:'PHOTO'});const cancel=await f.call(W1,id(42),'CLAIM',{kind:'PHOTO',sha256:'a'.repeat(64),byteSize:100,contentType:'image/jpeg'});assert.equal(cancel.acquired,false);assert.equal(cancel.receipt.state,'CANCELLED');
  const asset=await f.ready(W1,id(43));await assert.rejects(f.send(W2,id(44),asset),/MEDIA_NOT_EDITABLE/);
  await set(db,W1,'service_role');await assert.rejects(db.query('update storage.objects set name=name||\'x\''),/MEDIA_ASSET_IMMUTABLE/);await assert.rejects(db.query('delete from storage.objects'),/MEDIA_ASSET_IMMUTABLE/);
  assert.equal((await f.read(W1,null,asset)).assetId,asset);await assert.rejects(f.read(W2,null,asset),/MEDIA_NOT_FOUND/);
  await db.query('insert into private.test_blocks values($1,$2)',[W1,R]);await assert.rejects(f.send(W1,id(43),asset),/GROUP_READ_ONLY/);
 }finally{await db.close();}
});
test('O29 completed members retain their group authority; block omissions at first admission never backfill later',async()=>{
 const f=await fixture(),{db,G}=f;try{
  const original=await f.ready(W1,id(51)),message=await f.send(W1,id(51),original);
  await db.query('insert into private.test_blocks values($1,$2)',[W3,W1]);await f.add(A3,W3);
  await assert.rejects(f.read(W3,message.messageId,original),/MEDIA_NOT_FOUND/);
  await db.query('delete from private.test_blocks');await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[A3]);
  await assert.rejects(f.read(W3,message.messageId,original),/MEDIA_NOT_FOUND/);
  await db.query("update public.agreements set status='COMPLETED' where id=$1",[A1]);await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[A1]);
  assert.equal((await db.query('select ended_sequence from private.group_memberships_v5 where agreement_id=$1',[A1])).rows[0].ended_sequence,null);
  const after=await f.ready(W1,id(52),'VOICE'),sent=await f.send(W1,id(52),after);assert.equal(sent.sequence,'2');assert.equal((await f.read(W3,sent.messageId,after)).assetId,after);
  await db.query("update public.needs set status='COMPLETED' where id=$1",[N]);
  await assert.rejects(f.call(W1,id(53),'CLAIM',{kind:'VOICE',sha256:'c'.repeat(64),byteSize:100,contentType:'audio/mp4'}),/GROUP_READ_ONLY/);
  assert.equal((await f.send(W1,id(52),after)).idempotentReplay,true);assert.equal((await f.read(W1,sent.messageId,after)).assetId,after);
 }finally{await db.close();}
});
test('dispatch expiry and cancellation serialize a missing first Storage object into a finite rejected attempt',async()=>{
 const f=await fixture(),{db}=f;try{
  async function staged(key){let t=await f.call(W1,key,'CLAIM',{kind:'VOICE',sha256:'a'.repeat(64),byteSize:100,contentType:'audio/mp4'});
   await f.call(W1,key,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,durationMs:2500});return f.call(W1,key,'DISPATCH');}
  const first=await staged(id(61));assert.equal((await f.call(W1,id(61),'EXPIRE')).dispatchState,'DISPATCHING');
  await db.query("update private.group_media_uploads_v5 set dispatch_deadline=clock_timestamp()-interval '1 second' where id=$1",[first.receipt.assetId]);
  await assert.rejects(db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['agreement-voice',first.path]),/MEDIA_ASSET_IMMUTABLE/);
  const expired=await f.call(W1,id(61),'EXPIRE');assert.equal(expired.receipt.state,'FAILED');assert.equal(expired.dispatchOutcome,'REJECTED');assert.equal((await f.call(W1,id(61),'EXPIRE')).dispatchOutcome,'REJECTED');
  await assert.rejects(db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['agreement-voice',first.path]),/MEDIA_ASSET_IMMUTABLE/);
  const second=await staged(id(62));assert.equal((await f.call(W1,id(62),'CANCEL',{kind:'VOICE'})).receipt.state,'CANCELLING');
  assert.equal((await f.call(W1,null,'LIST')).uploads[0].state,'CANCELLING');
  await assert.rejects(db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['agreement-voice',second.path]),/MEDIA_ASSET_IMMUTABLE/);
  const cancelled=await f.call(W1,id(62),'EXPIRE');assert.equal(cancelled.receipt.state,'CANCELLED');assert.equal(cancelled.dispatchState,'SETTLED');assert.equal((await f.call(W1,null,'LIST')).uploads.length,0);
  const third=await staged(id(63));await db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['agreement-voice',third.path]);
  await db.query("update private.group_media_uploads_v5 set dispatch_deadline=clock_timestamp()-interval '1 second' where id=$1",[third.receipt.assetId]);
  assert.equal((await f.call(W1,id(63),'EXPIRE')).receipt.state,'STAGED','metadata existence never proves READY');
  await assert.rejects(f.call(W1,id(63),'SETTLE',{sha256:'b'.repeat(64),outcome:'REJECTED'}),/MEDIA_COMMAND_CONFLICT/);
 }finally{await db.close();}
});
test('new cancel-before-claim tombstones share admission budgets while existing attempts remain cancellable',async()=>{
 const f=await fixture();try{
  for(let n=0;n<6;n++)assert.equal((await f.call(W1,id(70+n),'CANCEL',{kind:'VOICE'})).receipt.state,'CANCELLED');
  await assert.rejects(f.call(W1,id(76),'CANCEL',{kind:'VOICE'}),/MEDIA_RATE_LIMITED/);
  assert.equal((await f.call(W1,id(70),'CANCEL',{kind:'VOICE'})).receipt.state,'CANCELLED');
  assert.equal((await f.call(W1,id(70),'CLAIM',{kind:'VOICE',sha256:'a'.repeat(64),byteSize:100,contentType:'audio/mp4'})).receipt.state,'CANCELLED');
 }finally{await f.db.close();}
});
test('recovery postflight pins exact canonical functions, constraints and indexes and refuses drift',async()=>{
 const f=await fixture(),{db}=f;try{
  const pins=JSON.parse(fs.readFileSync(path.join(RECOVERY,'postflight-pins.json'),'utf8'));
  for(const pin of pins){
   await db.exec(`revoke all on function ${pin.signature} from public,anon,authenticated,service_role`);
   for(const role of pin.acl.matchAll(/(?:\{|,)(authenticated|service_role)=X\/postgres/g))await db.exec(`grant execute on function ${pin.signature} to ${role[1]}`);
  }
  await db.exec('set search_path=public,pg_catalog');
  const actualSchema=(await db.query(fs.readFileSync(path.join(RECOVERY,'schema-readback-query.sql'),'utf8'))).rows[0].jsonb_build_object;
  assert.deepEqual(actualSchema,JSON.parse(fs.readFileSync(path.join(RECOVERY,'schema-postimage.json'),'utf8')));
  const postflight=fs.readFileSync(path.join(RECOVERY,'postflight.sql'),'utf8');await db.exec(postflight);
  await db.exec('drop index private.group_media_uploads_unattached_v5;create index group_media_uploads_unattached_v5 on private.group_media_uploads_v5(account_id) where false');
  await assert.rejects(db.exec(postflight),/GROUP_RECOVERY_POSTIMAGE_SCHEMA_DRIFT/);
  await db.exec("create or replace function private.group_media_document_v5(a private.group_media_uploads_v5)returns jsonb language sql stable set search_path=pg_catalog as $$select '{}'::jsonb$$");
  await assert.rejects(db.exec(postflight),/GROUP_RECOVERY_POSTIMAGE_DRIFT/);
 }finally{await db.close();}
});

test('generated group preflight/readback identities resolve native regprocedure with all argument names removed',async()=>{
 const db=new PGlite();try{
  await db.exec('create schema private;create table private.group_messages_v5(id uuid);create table private.group_conversations_v5(id uuid);create table private.group_media_uploads_v5(id uuid);');
  const pins=JSON.parse(fs.readFileSync(path.join(ROOT,'preflight-pins.json'),'utf8'));
  const post=JSON.parse(fs.readFileSync(path.join(ROOT,'manifest.json'),'utf8')).expectedFunctions;
  assert.equal(pins.find(p=>p.signature.startsWith('private.support_capture_media_v5(')).signature,'private.support_capture_media_v5(uuid,integer,jsonb)');
  assert.ok(pre.some(p=>p.signature==='private.support_capture_media_v5(cid uuid, ver integer, snapshot jsonb)'), 'named source metadata is preserved');
  const signatures=[...new Set([...pins,...post].map(p=>p.signature))];
  for(const signature of signatures){
   await db.exec(`create function ${signature} returns void language sql as $$select$$;`);
   assert.ok((await db.query('select to_regprocedure($1)::text identity',[signature])).rows[0].identity,signature);
   await db.exec(`drop function ${signature};`);
  }
 }finally{await db.close();}
});

test('an expired unknown dispatch resolves only after its SQL fence excludes a late Storage INSERT',async()=>{
 const f=await fixture(),{db,G}=f;try{
  const key=id(51);let t=await f.call(W1,key,'CLAIM',{kind:'PHOTO',sha256:'a'.repeat(64),byteSize:100,contentType:'image/png'});
  t=await f.call(W1,key,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,width:20,height:20});
  t=await f.call(W1,key,'DISPATCH');const objectPath=t.path;
  assert.equal((await f.call(W1,key,'READ')).receipt.state,'STAGED','no speculative timeout rejection before the storage fence');
  await db.query("update private.group_media_uploads_v5 set dispatch_deadline=clock_timestamp()-interval '1 second' where client_request_id=$1",[key]);
  t=await f.call(W1,key,'READ');assert.equal(t.receipt.state,'FAILED');assert.equal(t.dispatchOutcome,'REJECTED');
  await assert.rejects(db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['profile-media',objectPath]),/MEDIA_ASSET_IMMUTABLE/);
  const storedKey=id(52);t=await f.call(W1,storedKey,'CLAIM',{kind:'PHOTO',sha256:'a'.repeat(64),byteSize:100,contentType:'image/png'});
  t=await f.call(W1,storedKey,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,width:20,height:20});t=await f.call(W1,storedKey,'DISPATCH');
  await db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['profile-media',t.path]);
  await db.query("update private.group_media_uploads_v5 set dispatch_deadline=clock_timestamp()-interval '1 second' where client_request_id=$1",[storedKey]);
  t=await f.call(W1,storedKey,'READ');assert.equal(t.receipt.state,'STAGED','already stored bytes require positive Edge digest readback');
  t=await f.call(W1,storedKey,'SETTLE',{sha256:'b'.repeat(64),outcome:'STORED'});assert.equal(t.receipt.state,'READY');
 }finally{await db.close();}
});

test('closure restriction still fences the first group Storage insert before expiry',async()=>{
 const f=await fixture(),{db}=f;try{
  const key=id(81);let t=await f.call(W1,key,'CLAIM',{kind:'PHOTO',sha256:'a'.repeat(64),byteSize:100,contentType:'image/png'});
  t=await f.call(W1,key,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,width:20,height:20});t=await f.call(W1,key,'DISPATCH');
  await db.query('insert into private.test_closed values($1)',[W1]);
  await assert.rejects(db.query('insert into storage.objects(bucket_id,name)values($1,$2)',['profile-media',t.path]),/MEDIA_ASSET_IMMUTABLE/);
  assert.equal((await db.query('select count(*)::int n from storage.objects')).rows[0].n,0);
 }finally{await db.close();}
});
