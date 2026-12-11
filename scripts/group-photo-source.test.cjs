'use strict';
// SOURCE_ONLY SQL proof. The first statement is an intentional deploy fence.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const REQ=id(1),W1=id(2),W2=id(3),G=id(10),N=id(11),A1=id(20),A2=id(21),K=id(30);
const source=fs.readFileSync(path.join(__dirname,'sql/group_photo_v5_20261211.candidate.sql'),'utf8');
const candidate=source.replace(/do \$source_only\$ begin[\s\S]*?end \$source_only\$;/,'');
const rollbackSource=fs.readFileSync(path.join(__dirname,'sql/group_photo_v5_20261211.rollback.sql'),'utf8');
const rollback=rollbackSource.replace(/do \$source_only\$ begin[\s\S]*?end \$source_only\$;/,'');
async function fixture(){
 const db=new PGlite();
 await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema private;create schema auth;create schema extensions;
 create function auth.uid() returns uuid language sql as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
 create function auth.role() returns text language sql as $$select coalesce(nullif(current_setting('test.role',true),''),'authenticated')$$;
 create function extensions.digest(b bytea,alg text) returns bytea language sql as $$select sha256(b)$$;
 create table public.app_accounts(id uuid primary key);create table public.needs(id uuid primary key,status text);
 create table public.agreements(id uuid primary key,requester_account_id uuid,worker_account_id uuid,status text);
 create table public.agreement_invalidations_v1(agreement_id uuid primary key,revision bigint not null);
 create table private.group_conversations_v5(id uuid primary key,need_id uuid,requester_account_id uuid,sequence bigint default 0);
 create table private.group_memberships_v5(group_id uuid,agreement_id uuid,account_id uuid,joined_sequence bigint,ended_sequence bigint);
 create table private.group_messages_v5(id uuid primary key default gen_random_uuid(),group_id uuid,sequence bigint,sender_account_id uuid,
 client_request_id uuid,body text not null constraint group_messages_v5_body_check check(char_length(body) between 1 and 2000 and body=btrim(body)),
 body_sha256 text,created_at timestamptz default clock_timestamp(),unique(sender_account_id,client_request_id));
 create table private.group_message_visibility_v5(message_id uuid,account_id uuid,read_at timestamptz,primary key(message_id,account_id));
 create function private.group_member_v5(g private.group_conversations_v5,u uuid) returns boolean language sql as $$
 select u=g.requester_account_id or exists(select 1 from private.group_memberships_v5 m where m.group_id=g.id and m.account_id=u)$$;
 create function private.group_can_send_v5(g private.group_conversations_v5,u uuid) returns boolean language sql as $$
 select private.group_member_v5(g,u) and exists(select 1 from public.needs n where n.id=g.need_id and n.status='OPEN')$$;
 create function private.push_session_valid(a uuid,s uuid) returns boolean language sql as $$select a is not null and s is not null$$;
 create function private.closure_assert_open(a uuid,b uuid) returns void language sql as $$select$$;
 create function private.closure_account_restricted(a uuid) returns boolean language sql as $$select false$$;
 create function private.safety_pair_blocked(a uuid,b uuid) returns boolean language sql as $$select false$$;
 create function private.safety_pair_key(a uuid,b uuid) returns bigint language sql as $$select 1::bigint$$;
 create function private.closure_account_key(a uuid) returns bigint language sql as $$select 2::bigint$$;
 create function private.group_message_receipt_v5(m private.group_messages_v5,replayed boolean) returns jsonb language sql as $$
 select jsonb_build_object('messageId',m.id,'idempotentReplay',replayed)$$;
 insert into public.app_accounts values('${REQ}'),('${W1}'),('${W2}');
 insert into public.needs values('${N}','OPEN');
 insert into private.group_conversations_v5 values('${G}','${N}','${REQ}',0);
 insert into public.agreements values('${A1}','${REQ}','${W1}','CONFIRMED'),('${A2}','${REQ}','${W2}','CONFIRMED');
 insert into private.group_memberships_v5 values('${G}','${A1}','${W1}',1,null);`);
 return db;
}
const setting=(db,who,role)=>db.query("select set_config('test.uid',$1,false),set_config('test.role',$2,false)",[who,role]);
test('MB-07 photo SQL is fenced, compiles in PGlite, and grants media only to message-visible members',async()=>{
 assert.match(source,/GROUP_PHOTO_SOURCE_ONLY/);
 const db=await fixture();
 try{
  await db.exec(candidate);
  const acl=(await db.query(`select
   has_function_privilege('authenticated','private.group_message_write_v5(uuid,uuid,uuid,text,uuid)','EXECUTE') helper,
   has_function_privilege('authenticated','public.rpc_group_photo_upload_service_v5(uuid,uuid,uuid,uuid,text,jsonb)','EXECUTE') admission,
   has_function_privilege('authenticated','public.rpc_group_photo_read_service_v5(uuid,uuid,uuid,uuid,uuid)','EXECUTE') binary_read`)).rows[0];
  assert.deepEqual(acl,{helper:false,admission:false,binary_read:false});
  await setting(db,W1,'service_role');
  const call=async(op,input={})=>(await db.query('select public.rpc_group_photo_upload_service_v5($1,$2,$3,$4,$5,$6) r',[W1,id(99),G,K,op,input])).rows[0].r;
  const claim=await call('CLAIM',{sha256:'a'.repeat(64),byteSize:100,contentType:'image/png'});
  assert.equal(claim.receipt.state,'PROCESSING');
  await call('STAGE',{attemptId:claim.attemptId,sha256:'b'.repeat(64),width:20,height:20,byteSize:80});
  await call('DISPATCH');await call('SETTLE',{sha256:'b'.repeat(64),outcome:'STORED'});
  await setting(db,W1,'authenticated');
  const sent=(await db.query('select public.rpc_send_group_photo_message_v5($1,$2,$3,$4,$5) r',[W1,G,id(31),'',claim.receipt.assetId])).rows[0].r;
  assert.equal(sent.idempotentReplay,false);
  assert.equal((await db.query('select public.rpc_send_group_photo_message_v5($1,$2,$3,$4,$5) r',[W1,G,id(31),'',claim.receipt.assetId])).rows[0].r.idempotentReplay,true);
  await setting(db,REQ,'authenticated');
  const visible=(await db.query('select public.rpc_read_group_messages_v5($1,$2) r',[REQ,G])).rows[0].r;
  assert.equal(visible.messages.length,1);
  assert.equal(visible.messages[0].photo.assetId,claim.receipt.assetId);
  await setting(db,REQ,'service_role');
  const read=(await db.query('select public.rpc_group_photo_read_service_v5($1,$2,$3,$4,$5) r',[REQ,id(99),G,sent.messageId,claim.receipt.assetId])).rows[0].r;
  assert.equal(read.path,`${W1}/group-v5/${claim.receipt.assetId}/${'b'.repeat(64)}.jpg`);
  await db.exec(`insert into private.group_memberships_v5 values('${G}','${A2}','${W2}',2,null)`);
  await setting(db,W2,'authenticated');
  assert.equal((await db.query('select public.rpc_read_group_messages_v5($1,$2) r',[W2,G])).rows[0].r.messages.length,0);
  await setting(db,W2,'service_role');
  await assert.rejects(db.query('select public.rpc_group_photo_read_service_v5($1,$2,$3,$4,$5)',[W2,id(99),G,sent.messageId,claim.receipt.assetId]),/MEDIA_NOT_FOUND/);
 }finally{await db.close();}
});
test('MB-07 empty source package rolls back to the original text contract',async()=>{
 assert.match(rollbackSource,/GROUP_PHOTO_ROLLBACK_SOURCE_ONLY/);
 const db=await fixture();
 try{
  await db.exec(candidate);
  await db.exec(rollback);
  const tables=(await db.query("select count(*)::int n from pg_class where relnamespace='private'::regnamespace and relname='group_photo_uploads_v5'")).rows[0].n;
  assert.equal(tables,0);
  await setting(db,W1,'authenticated');
  const sent=(await db.query('select public.rpc_send_group_message_v5($1,$2,$3,$4) r',[W1,G,id(40),'Tekst'])).rows[0].r;
  assert.equal(sent.idempotentReplay,false);
  await setting(db,REQ,'authenticated');
  const read=(await db.query('select public.rpc_read_group_messages_v5($1,$2) r',[REQ,G])).rows[0].r;
  assert.equal(read.messages[0].body,'Tekst');
  assert.equal(Object.hasOwn(read.messages[0],'photo'),false);
 }finally{await db.close();}
});
