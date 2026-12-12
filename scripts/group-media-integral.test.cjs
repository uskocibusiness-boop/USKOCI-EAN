'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const ROOT=path.join(__dirname,'lab/group-media-20261211');const pre=JSON.parse(fs.readFileSync(path.join(ROOT,'live-preimage.json'),'utf8'));
const source=name=>pre.find(x=>x.signature.startsWith(name+'(')).definition+';';
const id=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;const R=id(1),W1=id(2),W2=id(3),W3=id(4),OUT=id(5),N=id(10),A1=id(20),A2=id(21),A3=id(22),S=id(90);
const set=(db,who,role='authenticated')=>db.query("select set_config('test.uid',$1,false),set_config('test.role',$2,false)",[who,role]);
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
async function fixture(){const db=new PGlite();try{await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema private;create schema auth;create schema extensions;create schema storage;
 create function auth.uid() returns uuid language sql as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
 create function auth.role() returns text language sql as $$select coalesce(nullif(current_setting('test.role',true),''),'authenticated')$$;
 create function extensions.digest(b bytea,alg text) returns bytea language sql as $$select sha256(b)$$;
 create table public.app_accounts(id uuid primary key);create table public.needs(id uuid primary key,status text,requester_account_id uuid);
 create table public.agreements(id uuid primary key,need_id uuid,requester_account_id uuid,worker_account_id uuid,worker_profile_id uuid,status text);
 create table public.agreement_invalidations_v1(agreement_id uuid primary key,revision bigint not null);
 create table private.group_conversations_v5(id uuid primary key default gen_random_uuid(),need_id uuid unique,requester_account_id uuid,sequence bigint default 0);
 create table private.group_memberships_v5(group_id uuid,agreement_id uuid unique,account_id uuid,profile_id uuid,joined_sequence bigint,ended_sequence bigint,joined_at timestamptz default now(),ended_at timestamptz);
 create table private.group_messages_v5(id uuid primary key default gen_random_uuid(),group_id uuid,sequence bigint,sender_account_id uuid,client_request_id uuid,
  body text not null constraint group_messages_v5_body_check check(char_length(body) between 1 and 2000 and body=btrim(body)),body_sha256 text,created_at timestamptz default clock_timestamp(),unique(sender_account_id,client_request_id));
 create table private.group_message_visibility_v5(message_id uuid,account_id uuid,read_at timestamptz,primary key(message_id,account_id));
 create table private.test_closed(account_id uuid);create table private.test_blocks(a uuid,b uuid);create table private.test_sessions(account_id uuid,session_id uuid);
 create function private.push_session_valid(a uuid,s uuid) returns boolean language sql as $$select exists(select 1 from private.test_sessions where account_id=a and session_id=s)$$;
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
 insert into public.needs values('${N}','OPEN','${R}');`);
 await db.exec(source('private.group_member_v5')+source('private.group_can_send_v5')+source('private.group_sync_agreement_v5'));
 await db.exec(fs.readFileSync(path.join(ROOT,'domain.sql'),'utf8'));
 await db.exec(fs.readFileSync(path.join(ROOT,'guards.sql'),'utf8'));
 const add=async(agreement,worker)=>{await db.query('insert into public.agreements values($1,$2,$3,$4,$4,\'CONFIRMED\')',[agreement,N,R,worker]);await db.query('select private.group_sync_agreement_v5(a) from public.agreements a where id=$1',[agreement]);};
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
  assert.equal((await f.send(W1,id(31),photo)).idempotentReplay,true);await assert.rejects(f.send(W1,id(31),photo,'changed'),/GROUP_MESSAGE_KEY_REUSED/);
  const voice=await f.ready(W2,id(32),'VOICE'),v=await f.send(W2,id(32),voice);assert.equal(v.sequence,'2');assert.equal((await f.read(R,v.messageId,voice)).bucket,'agreement-voice');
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

test('an interrupted group CLAIM expires before a late STAGE and releases its active slot',async()=>{
 const f=await fixture(),{db}=f;try{
  for(const kind of ['PHOTO','VOICE']){
   const key=id(kind==='PHOTO'?61:62),input={kind,sha256:'a'.repeat(64),byteSize:100,contentType:kind==='PHOTO'?'image/png':'audio/mp4'};
   let t=await f.call(W1,key,'CLAIM',input);assert.equal(t.receipt.state,'PROCESSING');assert.equal(t.acquired,true);
   assert.equal((await f.call(W1,key,'READ')).receipt.state,'PROCESSING','a live upload remains recoverable');
   await db.query("update private.group_media_uploads_v5 set admitted_at=clock_timestamp()-interval '61 seconds' where client_request_id=$1",[key]);
   t=await f.call(W1,key,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,...(kind==='PHOTO'?{width:20,height:20}:{durationMs:2500})});
   assert.equal(t.receipt.state,'FAILED','late Edge processing receives a terminal receipt');assert.equal(t.path,null);
   assert.equal((await f.call(W1,key,'READ')).receipt.state,'FAILED');
   t=await f.call(W1,key,'CLAIM',input);assert.equal(t.acquired,false);assert.equal(t.receipt.state,'FAILED','same key never restarts an expired upload');
   await assert.rejects(f.call(W1,key,'STAGE',{attemptId:t.attemptId,sha256:'b'.repeat(64),byteSize:80,...(kind==='PHOTO'?{width:20,height:20}:{durationMs:2500})}),/MEDIA_COMMAND_CONFLICT/);
   const fresh=await f.call(W1,id(kind==='PHOTO'?63:64),'CLAIM',input);assert.equal(fresh.acquired,true,'new command can use the freed slot');
  }
 }finally{await db.close();}
});

test('group PHOTO and VOICE cross real SQL admission, codecs, Storage rows and Edge Request/Response',async()=>{
 const crypto=require('node:crypto');
 const magick=require('@imagemagick/magick-wasm');
 const {handleGroupMedia}=await import('../supabase/functions/_shared/groupMediaTransport.mjs');
 const {sanitizeImage,configureImageLimits}=await import('../supabase/functions/_shared/mediaImageSanitizer.mjs');
 const {inspectVoiceM4a}=await import('../supabase/functions/_shared/voiceM4a.mjs');
 const {png}=require('./lab/final-runtime-20261211/lifecycle/local-http-media.cjs');
 await magick.initializeImageMagick(fs.readFileSync(require.resolve('@imagemagick/magick-wasm/magick.wasm')));
 configureImageLimits(magick);
 const f=await fixture(),stored=new Map();
 const digest=async b=>crypto.createHash('sha256').update(b).digest('hex');
 const bytes=async req=>new Uint8Array(await req.arrayBuffer());
 const parse=b=>JSON.parse(new TextDecoder().decode(b));
 const reply=(status,body)=>new Response(JSON.stringify(body),{status,headers:{'content-type':'application/json'}});
 const refuse=(code,status=400)=>Object.assign(new Error(code),{status});
 try{
  for(const [kind,key,payload,type] of [
   ['PHOTO',id(71),png(),'image/png'],
   ['VOICE',id(72),fs.readFileSync(path.join(__dirname,'fixtures/voice-m4a/v5_android_mdta_synthetic.m4a')),'audio/mp4'],
  ]){
   const owner=W1,request=()=>new Request('https://isolated.invalid/functions/v1/uskoci-media',{method:'POST',headers:{
    'x-media-target':f.G,'x-media-request-id':key,'x-media-scope':kind,'content-type':type},body:new Uint8Array(payload)});
   const ctx={accountId:owner,sessionId:S,operation:'group-media-upload',signal:new AbortController().signal,cors:{'Cache-Control':'no-store'},
    bytes,parse,digest,reply,refuse,reauthorize:()=>{},admission:()=>({acquire:async()=>()=>{}}),
    sanitize:(input,contentType)=>sanitizeImage(input,contentType,magick),inspectVoice:inspectVoiceM4a,
    rpc:async(name,args)=>{
     assert.equal(args.p_group_id,f.G);assert.equal(args.p_session_id,S);
     if(name==='rpc_group_media_upload_service_v5')return f.call(args.p_account_id,args.p_client_request_id,args.p_operation,args.p_input);
     if(name==='rpc_group_media_read_service_v5')return f.read(args.p_account_id,args.p_message_id,args.p_asset_id);
     throw Error('UNEXPECTED_GROUP_RPC');
    },
    writeObject:async(bucket,objectPath,mime,data)=>{
     assert.equal(bucket,kind==='PHOTO'?'profile-media':'agreement-voice');assert.equal(mime,kind==='PHOTO'?'image/jpeg':'audio/mp4');
     await f.db.query('insert into storage.objects(bucket_id,name) values($1,$2)',[bucket,objectPath]);
     stored.set(`${bucket}/${objectPath}`,new Uint8Array(data));return new Response('',{status:200});
    },
    readObject:async(bucket,objectPath,sha,size,mime)=>{
     const row=(await f.db.query('select count(*)::int n from storage.objects where bucket_id=$1 and name=$2',[bucket,objectPath])).rows[0];
     const b=stored.get(`${bucket}/${objectPath}`);assert.equal(row.n,1);assert.ok(b);assert.equal(b.length,size);assert.equal(await digest(b),sha);
     assert.equal(mime,kind==='PHOTO'?'image/jpeg':'audio/mp4');return new Uint8Array(b);
    }};
   const upload=await handleGroupMedia(request(),ctx),receipt=await upload.json();
   assert.equal(upload.status,200);assert.equal(receipt.state,'READY');assert.equal(receipt.media.kind,kind);
   const storedEntry=[...stored].find(([objectPath])=>objectPath.includes(`/${receipt.assetId}/`));
   assert.ok(storedEntry);assert.equal(receipt.media.byteSize,storedEntry[1].length);
   if(kind==='PHOTO'){
    assert.equal(receipt.media.contentType,'image/jpeg');assert.equal(receipt.media.width,24);assert.equal(receipt.media.height,24);
    assert.deepEqual([...storedEntry[1].subarray(0,3)],[255,216,255]);
   }else{assert.equal(receipt.media.contentType,'audio/mp4');assert.ok(receipt.media.durationMs>=300);}
   const replay=await(await handleGroupMedia(request(),ctx)).json();assert.equal(replay.assetId,receipt.assetId);
   assert.equal((await f.db.query('select count(*)::int n from storage.objects')).rows[0].n,stored.size,'replay creates no second Storage object');
   const sent=await f.send(owner,key,receipt.assetId);assert.equal(sent.mediaAssetId,receipt.assetId);
   const readRequest=()=>new Request('https://isolated.invalid/functions/v1/uskoci-media',{method:'POST',headers:{'content-type':'application/json'},
    body:JSON.stringify({groupId:f.G,assetId:receipt.assetId,messageId:sent.messageId})});
   const read=await handleGroupMedia(readRequest(),{...ctx,accountId:R,operation:'group-media-read'});
   assert.equal(read.status,200);assert.equal(read.headers.get('content-type'),kind==='PHOTO'?'image/jpeg':'audio/mp4');
   assert.deepEqual(new Uint8Array(await read.arrayBuffer()),storedEntry[1]);
   await assert.rejects(handleGroupMedia(readRequest(),{...ctx,accountId:OUT,operation:'group-media-read'}),/GROUP_NOT_AVAILABLE/);
  }
 }finally{await f.db.close();}
});
