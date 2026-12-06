'use strict';
// AI-7 (owner, 06.12.2026): (1) the NEED turn context tells the AI which points the person confirmed for the CURRENT place (slot
// names only) and whether the prepared review still matches; (2) one refused request no longer locks JA MOGU. PGlite runs the
// byte-exact DEV bodies from the rollback file, then the package (its own preimage guard), then the rollback. Tables carry only the
// columns these bodies touch; digest, closure and worker document helpers are local substitutes. Not hosted PG17 or PostgREST.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{randomUUID}=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const pkg=load('ai7_turn_state_20261206.sql'),rollback=load('rollback_ai7_turn_state_20261206.sql');
const A='11111111-1111-4111-8111-111111111111';

async function fixture(){
 const db=new PGlite();
 const q=async(sql,args=[])=>(await db.query(sql,args)).rows;
 await db.exec(`create schema private; create schema auth; create schema extensions; create role service_role;
 create function auth.role() returns text language sql stable as $$select nullif(current_setting('request.jwt.claim.role',true),'')$$;
 create function extensions.digest(text,text) returns bytea language sql immutable as $$select sha256(convert_to($1,'UTF8'))$$;
 create function extensions.digest(bytea,text) returns bytea language sql immutable as $$select sha256($1)$$;
 create table public.ai_conversations(id uuid primary key, account_id uuid, status text default 'OPEN', bound_need_id uuid, purpose text,
   fact_schema_version text default 'NEED_FACT_V2', need_edit_base_fingerprint text);
 create table public.ai_messages(id uuid primary key default gen_random_uuid(), account_id uuid, conversation_id uuid, role text, body text,
   safety text, proposed_fact_ids uuid[], sequence_no bigserial);
 create table public.ai_structured_facts(id uuid primary key default gen_random_uuid(), account_id uuid, conversation_id uuid, subject_need_id uuid,
   fact_key text, fact_value jsonb, value_type text default 'OBJECT', display_value text, fact_schema_version text default 'NEED_FACT_V2',
   status text default 'CONFIRMED', source text default 'AI', scope text default 'NEED_DRAFT', confidence numeric, evidence_excerpt text,
   created_at timestamptz default clock_timestamp(), superseded_at timestamptz, superseded_by uuid);
 create function extensions.gen_random_uuid() returns uuid language sql as $$select gen_random_uuid()$$;
 create table private.need_fact_registry(fact_key text primary key, value_type text default 'TEXT');
 insert into private.need_fact_registry(fact_key) values ('need.task_geography'),('need.task_country_code'),('need.exact_address'),('need.resolved_location'),('need.title'),
   ('need.schedule_kind'),('need.starts_at'),('need.ends_at'),('need.price_mode'),('need.price_rsd'),('need.price_basis');
 create function private.validate_need_v2_fact(text,jsonb) returns void language plpgsql as $$begin end$$;
 create table private.ai_task_reviews(conversation_id uuid, source_hash text, expires_at timestamptz);
 create table private.fixture_review_source(cid uuid primary key, src jsonb, fail boolean default false);
 create function private.ai_task_review_source(cid uuid) returns jsonb language plpgsql stable as $$
   declare r private.fixture_review_source; begin select * into r from private.fixture_review_source where fixture_review_source.cid=$1;
   if r.fail then raise exception 'PUBLIC_MEDIA_NOT_READY' using errcode='55000'; end if; return r.src; end $$;
 create table private.worker_ai_sessions(conversation_id uuid primary key, account_id uuid, safety text, revision int default 1);
 create table private.worker_ai_turns(turn_id uuid primary key default gen_random_uuid(), account_id uuid, conversation_id uuid, client_request_id uuid,
   body_hash text, source_revision int, state text, lease_expires_at timestamptz, cancelled_at timestamptz, user_message_id uuid,
   created_at timestamptz default clock_timestamp());
 create function private.closure_assert_open(uuid) returns void language plpgsql as $$begin end$$;
 create function private.worker_ai_turn_document(uuid) returns jsonb language sql as $$select jsonb_build_object('turnId',$1)$$;
 -- As on DEV: a BLOCK/REVIEW session is not editable.
 create function public.rpc_read_worker_ai_context_service(a uuid, c uuid) returns jsonb language plpgsql as $$
   begin if exists(select 1 from private.worker_ai_sessions s where s.conversation_id=c and s.safety in ('BLOCK','REVIEW'))
   then raise exception 'WORKER_AI_NOT_EDITABLE' using errcode='55000'; end if; return '{}'::jsonb; end $$;`);
 // The byte-exact DEV bodies before AI-7 are the rollback file.
 await db.exec(rollback);
 assert.equal((await q(`select md5(pg_get_functiondef('private.ai_need_turn_context(uuid)'::regprocedure)) h`))[0].h,'9e6570afb5518430feb00651dad777c1');
 assert.equal((await q(`select md5(prosrc) h from pg_proc where oid='public.rpc_claim_worker_ai_turn_service(uuid,uuid,uuid,text)'::regprocedure`))[0].h,'87132d4d0b67d205bbeaadfe4fbdc13b');
 const ctx=async c=>(await q('select private.ai_need_turn_context($1) v',[c]))[0].v;
 const fact=(c,k,v,extra={})=>q(`insert into public.ai_structured_facts(conversation_id,fact_key,fact_value,status) values($1,$2,$3,$4)`,[c,k,JSON.stringify(v),extra.status??'CONFIRMED']);
 return {db,q,ctx,fact};
}
const geo={mode:'POINT_TO_POINT',start:{city:'Niš',area:'',label:'Niš'},end:{city:'Novi Sad',area:'',label:'Novi Sad'}};
const resolved=(g,slots)=>({version:1,binding:{taskCountryCode:'RS',geography:g,exactAddress:null},
  points:slots.map(slot=>({slot,latitudeE6:43320000,longitudeE6:21900000,address:'Privatna 7',origin:'MAP'}))});

test('the context names only the slots confirmed for the current place, and the hash fence is unchanged', async()=>{
 const {db,q,ctx,fact}=await fixture(); const c=randomUUID();
 await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'NEED_INTAKE')`,[c,A]);
 await fact(c,'need.task_geography',geo); await fact(c,'need.task_country_code','RS');
 await fact(c,'need.resolved_location',resolved(geo,['start','end']));
 const before=await ctx(c);
 assert.equal(before.context.placeState,undefined,'the DEV body before AI-7 has no placeState');
 await db.exec(pkg);
 const after=await ctx(c);
 assert.equal(after.sha256,before.sha256,'claim/dispatch/complete compare the same hash');
 assert.deepEqual(after.context.activeFacts,before.context.activeFacts);
 assert.deepEqual(after.context.placeState,{confirmedSlots:['end','start'],reviewPrepared:false});
 assert.doesNotMatch(JSON.stringify(after.context),/latitude|longitude|Privatna|43320000/);
 // The place changed after the confirmation: the old confirmation does not count.
 await q(`update public.ai_structured_facts set superseded_at=clock_timestamp() where conversation_id=$1 and fact_key='need.task_geography'`,[c]);
 await fact(c,'need.task_geography',{...geo,end:{city:'Beograd',area:'',label:'Beograd'}});
 assert.deepEqual((await ctx(c)).context.placeState.confirmedSlots,[]);
 // A private exact address that differs from the confirmed binding does not count either.
 const d=randomUUID(); await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'NEED_INTAKE')`,[d,A]);
 await fact(d,'need.task_geography',geo); await fact(d,'need.task_country_code','RS'); await fact(d,'need.exact_address','Glavna 1');
 await fact(d,'need.resolved_location',resolved(geo,['start']));
 assert.deepEqual((await ctx(d)).context.placeState.confirmedSlots,[]);
 // An UNKNOWN confirmation is not a confirmation.
 const e=randomUUID(); await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'NEED_INTAKE')`,[e,A]);
 await fact(e,'need.task_geography',geo); await fact(e,'need.task_country_code','RS');
 await fact(e,'need.resolved_location',resolved(geo,['start']),{status:'UNKNOWN'});
 assert.deepEqual((await ctx(e)).context.placeState.confirmedSlots,[]);
});

test('reviewPrepared is true only for an unexpired review of the current source; an error in the source means false', async()=>{
 const {db,q,ctx,fact}=await fixture(); await db.exec(pkg); const c=randomUUID();
 await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'NEED_INTAKE')`,[c,A]);
 await fact(c,'need.task_geography',geo);
 const src={facts:[1,2]}; await q(`insert into private.fixture_review_source values($1,$2)`,[c,JSON.stringify(src)]);
 const hash=(await q(`select encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') h`,[JSON.stringify(src)]))[0].h;
 assert.equal((await ctx(c)).context.placeState.reviewPrepared,false,'no review');
 await q(`insert into private.ai_task_reviews values($1,$2,clock_timestamp()+interval '10 minutes')`,[c,hash]);
 assert.equal((await ctx(c)).context.placeState.reviewPrepared,true);
 await q(`update private.fixture_review_source set src='{"facts":[3]}' where cid=$1`,[c]);
 assert.equal((await ctx(c)).context.placeState.reviewPrepared,false,'facts moved on: the review is stale');
 await q(`update private.fixture_review_source set src=$2, fail=true where cid=$1`,[c,JSON.stringify(src)]);
 assert.equal((await ctx(c)).context.placeState.reviewPrepared,false,'media not ready');
 await q(`update private.fixture_review_source set fail=false where cid=$1`,[c]);
 await q(`update private.ai_task_reviews set expires_at=clock_timestamp()-interval '1 second' where conversation_id=$1`,[c]);
 assert.equal((await ctx(c)).context.placeState.reviewPrepared,false,'expired');
});

test('JA MOGU: a refused request no longer locks the next message; REVIEW still waits; rollback restores the lock', async()=>{
 const {db,q}=await fixture(); const c=randomUUID(), r=randomUUID();
 await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'PROFILE')`,[c,A]);
 await q(`insert into private.worker_ai_sessions values($1,$2,'BLOCK',4)`,[c,A]);
 await q(`select set_config('request.jwt.claim.role','service_role',false)`);
 const claim=(req,text='Popravljam bicikle')=>q('select public.rpc_claim_worker_ai_turn_service($1,$2,$3,$4) v',[A,c,req,text]);
 await assert.rejects(claim(r),/WORKER_AI_NOT_EDITABLE/,'before AI-7 one refusal locks JA MOGU');
 await db.exec(pkg);
 const out=(await claim(r))[0].v;
 assert.equal(out.acquired,true);
 const s=(await q(`select safety,revision from private.worker_ai_sessions where conversation_id=$1`,[c]))[0];
 assert.deepEqual(s,{safety:'CLARIFY',revision:4},'screened again; the candidate revision is untouched');
 assert.equal((await q(`select source_revision from private.worker_ai_turns where client_request_id=$1`,[r]))[0].source_revision,4);
 // REVIEW is a different decision and still waits.
 await q(`update private.worker_ai_turns set state='SUCCEEDED'`);
 await q(`update private.worker_ai_sessions set safety='REVIEW' where conversation_id=$1`,[c]);
 await assert.rejects(claim(randomUUID()),/WORKER_AI_NOT_EDITABLE/);
 // Only the service role claims.
 await q(`update private.worker_ai_sessions set safety='BLOCK' where conversation_id=$1`,[c]);
 await q(`select set_config('request.jwt.claim.role','authenticated',false)`);
 await assert.rejects(claim(randomUUID()),/SERVICE_ROLE_REQUIRED/);
 assert.equal((await q(`select safety from private.worker_ai_sessions where conversation_id=$1`,[c]))[0].safety,'BLOCK');
 await db.exec(rollback);
 await q(`select set_config('request.jwt.claim.role','service_role',false)`);
 await assert.rejects(claim(randomUUID()),/WORKER_AI_NOT_EDITABLE/);
});

test('the package refuses a DEV body it was not written for', async()=>{
 const {db}=await fixture();
 await db.exec(`create or replace function private.ai_need_turn_context(p_conversation_id uuid) returns jsonb language sql as $$select '{}'::jsonb$$`);
 await assert.rejects(db.exec(pkg),/AI7_PREIMAGE_MISMATCH ai_need_turn_context/);
});

test('a fixed term changed to flexible or "po dogovoru" keeps no stale bound; the clear is narrow; rollback refuses it', async()=>{
 const {db,q}=await fixture(); const c=randomUUID();
 await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'NEED_INTAKE')`,[c,A]);
 const put=(k,v)=>q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value) values($1,$2,$3,$4)`,[A,c,k,JSON.stringify(v)]);
 await put('need.schedule_kind','FIXED_WINDOW'); await put('need.starts_at','2026-12-07T08:00:00+01:00'); await put('need.ends_at','2026-12-07T12:00:00+01:00');
 await put('need.price_rsd',3000);
 const p=(k,v)=>({key:k,value:v,displayValue:String(v),evidence:'po dogovoru',confidence:0.9});
 const apply=(proposals,safety='ALLOW')=>q('select public.rpc_ai_apply_interview_turn_v2_service($1,$2,$3,$4,$5,$6) v',[A,c,'Ipak po dogovoru','U redu.',safety,JSON.stringify(proposals)]);
 const active=async()=>Object.fromEntries((await q(`select fact_key,fact_value from public.ai_structured_facts where conversation_id=$1 and superseded_at is null`,[c])).map(r=>[r.fact_key,r.fact_value]));
 await assert.rejects(apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE')]),/AI_ACTION_UNSUPPORTED/,'the DEV body before AI-7');
 await db.exec(pkg);
 assert.equal((await q(`select md5(pg_get_functiondef('public.rpc_ai_apply_interview_turn_v2_service(uuid,uuid,text,text,text,jsonb)'::regprocedure)) h`))[0].h,'6bea67dfbec75f96a5d3997b94b7855c');
 // Without a new kind in the same turn, twice, with extra keys, or on REVIEW/BLOCK: refused, nothing written.
 await assert.rejects(apply([{action:'CLEAR_SCHEDULE_BOUNDS'}]),/AI_SCHEDULE_CLEAR_INVALID/);
 await assert.rejects(apply([{action:'CLEAR_SCHEDULE_BOUNDS'},{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE')]),/AI_SCHEDULE_CLEAR_INVALID/);
 await assert.rejects(apply([{action:'CLEAR_SCHEDULE_BOUNDS',keep:'need.ends_at'},p('need.schedule_kind','FLEXIBLE')]),/AI_SCHEDULE_CLEAR_INVALID/);
 await assert.rejects(apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE')],'REVIEW'),/AI_SCHEDULE_CLEAR_INVALID/);
 await assert.rejects(apply([{action:'NOPE'},p('need.schedule_kind','FLEXIBLE')]),/AI_ACTION_UNSUPPORTED/);
 assert.equal((await active())['need.starts_at'],'2026-12-07T08:00:00+01:00');
 // A new deadline only: the old start goes, the new end replaces the old one, other facts stay.
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE'),p('need.ends_at','2026-12-11T00:00:00+01:00')]);
 let now=await active();
 assert.equal(now['need.schedule_kind'],'FLEXIBLE'); assert.equal(now['need.starts_at'],undefined);
 assert.equal(now['need.ends_at'],'2026-12-11T00:00:00+01:00'); assert.equal(now['need.price_rsd'],3000);
 // "Po dogovoru": no bound remains.
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FIXED_WINDOW'),p('need.starts_at','2026-12-08T09:00:00+01:00')]);
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE')]);
 now=await active();
 assert.equal(now['need.starts_at'],undefined); assert.equal(now['need.ends_at'],undefined); assert.equal(now['need.price_rsd'],3000);
 // The kind stays FLEXIBLE and the deadline is withdrawn ("rok mi više nije bitan"); a restated start is kept.
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE'),p('need.starts_at','2026-12-08T00:00:00+01:00'),p('need.ends_at','2026-12-11T00:00:00+01:00')]);
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE'),p('need.starts_at','2026-12-08T00:00:00+01:00')]);
 now=await active();
 assert.equal(now['need.schedule_kind'],'FLEXIBLE'); assert.equal(now['need.starts_at'],'2026-12-08T00:00:00+01:00'); assert.equal(now['need.ends_at'],undefined);
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE')]);
 assert.equal((await active())['need.starts_at'],undefined);
 // Another conversation is never touched.
 const o=randomUUID(); await q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value) values($1,$2,'need.starts_at','"x"')`,[A,o]);
 await apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','TOMORROW_FLEXIBLE')]);
 assert.equal((await q(`select count(*)::int n from public.ai_structured_facts where conversation_id=$1 and superseded_at is null`,[o]))[0].n,1);
 // The price action is unchanged next to it.
 await q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value) values($1,$2,'need.price_mode','"FIXED"')`,[A,c]);
 await apply([{action:'INVALIDATE_PRICE',reason:'AMBIGUOUS_CURRENCY'}],'CLARIFY');
 assert.equal((await active())['need.price_rsd'],undefined);
 await db.exec(rollback);
 await assert.rejects(apply([{action:'CLEAR_SCHEDULE_BOUNDS'},p('need.schedule_kind','FLEXIBLE')]),/AI_ACTION_UNSUPPORTED/);
});
