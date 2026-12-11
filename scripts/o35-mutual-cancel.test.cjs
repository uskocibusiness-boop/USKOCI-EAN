'use strict';
// O-35 (owner, 06.12.2026): a Dogovor ends by agreement when the other side accepts within 48 hours; it does not count against the
// worker's reliability. PGlite runs the package together with the byte-exact DEV bodies of the one cancellation writer
// (rpc_cancel_agreement 2/3-arg), agreement_terms_current_v1, agreement_cancellation_facts_v1 and the pre-O-35 work_trust_counts_v1.
// Tables carry only the columns those bodies touch; notification/safety/closure helpers are local substitutes. Not hosted PG17,
// RLS/PostgREST or Android.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{randomUUID}=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const pkg=load('o35_mutual_cancel_20261206.sql'),rollback=load('rollback_o35_mutual_cancel_20261206.sql');
const pre=JSON.parse(load('o35_mutual_cancel_dev_preimage_20261206.json'));
const W='11111111-1111-4111-8111-111111111111',R='22222222-2222-4222-8222-222222222222',X='33333333-3333-4333-8333-333333333333',P='44444444-4444-4444-8444-444444444444';

async function fixture({withPackage=true}={}){
 const db=new PGlite();
 const q=async(sql,args=[])=>(await db.query(sql,args)).rows;
 const v=async(sql,args=[])=>(await q(sql,args))[0]?.value;
 await db.exec(`create schema private; create schema auth; create role anon; create role authenticated; create role service_role;
 create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 create table public.app_profiles(id uuid primary key, account_id uuid, kind text);
 create table public.needs(id uuid primary key, status text, required_slots int, remaining_search_closed_at timestamptz);
 create table public.agreements(id uuid primary key, need_id uuid references public.needs, requester_account_id uuid, worker_account_id uuid,
   worker_profile_id uuid, status text check (status in ('CONFIRMED','SUPERSEDED','CANCELLED','COMPLETED')), current_version int,
   selection_id uuid, selected_response_id uuid, updated_at timestamptz default statement_timestamp());
 create table public.agreement_change_proposals(agreement_id uuid, status text, responded_at timestamptz);
 create table public.agreement_execution(agreement_id uuid references public.agreements on delete cascade, agreement_version int, state text);
 create table public.need_selections(id uuid, need_id uuid, status text, covered_slots int);
 create table public.marketplace_responses(id uuid, status text, selected_at timestamptz);
 create table public.access_grants(agreement_id uuid, status text, revoked_at timestamptz);
 create table public.user_activity_events(id uuid primary key default gen_random_uuid(), recipient_user_id uuid, recipient_role text, event_type text,
   entity_type text, entity_id uuid, entity_version int, payload jsonb, dedupe_key text unique, created_at timestamptz default statement_timestamp());
 create table public.notification_deliveries(event_id uuid, state text, dedupe_key text unique);
 create table public.agreement_messages(id uuid primary key default gen_random_uuid(), agreement_id uuid references public.agreements on delete cascade,
   agreement_version int, sender_account_id uuid, body text, created_at timestamptz default statement_timestamp());
 create table private.fixture_blocks(a uuid, b uuid); create table private.fixture_closing(a uuid);
 create function private.safety_pair_blocked(x uuid,y uuid) returns boolean language sql stable as $$select exists(select 1 from private.fixture_blocks where (a,b) in ((x,y),(y,x)))$$;
 create function private.closure_account_restricted(x uuid) returns boolean language sql stable as $$select exists(select 1 from private.fixture_closing where a=x)$$;
 create function public.fn_is_party(p_agreement_id uuid, p_uid uuid) returns boolean language sql stable as $$
   select exists (select 1 from public.agreements a where a.id = p_agreement_id and (a.requester_account_id = p_uid or a.worker_account_id = p_uid))$$;
 create function private.emit_event(p_recipient uuid,p_role text,p_type text,p_entity text,p_id uuid,p_version int,p_title text,p_body text,p_key text,
   p_urgency text default 'NORMAL',p_payload jsonb default '{}',p_expires timestamptz default null) returns uuid language plpgsql as $$
   declare e uuid; begin insert into public.user_activity_events(recipient_user_id,recipient_role,event_type,entity_type,entity_id,entity_version,payload,dedupe_key)
   values(p_recipient,p_role,p_type,p_entity,p_id,p_version,jsonb_build_object('title',p_title,'body',p_body),p_key) on conflict (dedupe_key) do nothing returning id into e;
   if e is not null then insert into public.notification_deliveries values(e,'CREATED',p_key||':in_app'),(e,'CREATED',p_key||':push'); end if; return e; end $$;
 create function private.sync_need_completion(uuid) returns boolean language sql as $$select false$$;
 create function public.fn_need_covered_slots(uuid) returns int language sql as $$select 0$$;
 create function private.enqueue_dispatch(uuid,timestamptz) returns void language plpgsql as $$begin end$$;
 create function private.data_export_policy_binding() returns text language sql as $$select null::text$$;
 create function private.closure_binding_v5() returns text language sql as $$select null::text$$;
 create function private.closure_erasure_binding_v5() returns text language sql as $$select null::text$$;
 create function private.retention_execution_binding() returns text language sql as $$select null::text$$;
 create function private.retention_ai_source_ready() returns boolean language sql as $$select false$$;`);
 await db.exec("set check_function_bodies=off");
 for(const f of pre.functions){await db.exec(f.definition);assert.equal(await v('select md5(prosrc) as value from pg_proc where oid=to_regprocedure($1)',[f.signature]),f.prosrc_md5,f.signature);}
 await db.exec(`revoke all on function private.work_trust_counts_v1(uuid) from public;`);
 await q(`insert into public.app_profiles values($1,$2,'WORKER')`,[P,W]);
 if(withPackage) await db.exec(pkg);
 const actor=id=>q("select set_config('request.jwt.claim.sub',$1,false)",[id??'']);
 const agreement=async(state='CONFIRMED')=>{const n=randomUUID(),a=randomUUID();
  await q(`insert into public.needs values($1,'ACTIVE',1,null)`,[n]);
  await q(`insert into public.agreements(id,need_id,requester_account_id,worker_account_id,worker_profile_id,status,current_version) values($1,$2,$3,$4,$5,'CONFIRMED',1)`,[a,n,R,W,P]);
  await q(`insert into public.agreement_execution values($1,1,$2)`,[a,state]);return a;};
 const propose=(a,note=null,key=randomUUID(),version=1)=>v('select public.rpc_propose_mutual_cancel_v1($1,$2,$3,$4) as value',[a,version,note,key]);
 const respond=(id,accept)=>v('select public.rpc_respond_mutual_cancel_v1($1,$2) as value',[id,accept]);
 const withdraw=id=>v('select public.rpc_withdraw_mutual_cancel_v1($1) as value',[id]);
 const read=a=>v('select public.rpc_agreement_mutual_cancel_v1($1) as value',[a]);
 const trust=()=>v('select private.work_trust_counts_v1($1) as value',[P]);
 const status=a=>v('select status as value from public.agreements where id=$1',[a]);
 const cancel=(a,reason)=>v('select public.rpc_cancel_agreement($1,$2,1) as value',[a,reason]);
 return {db,q,v,actor,agreement,propose,respond,withdraw,read,trust,status,cancel};
}
const err=(code,sqlstate)=>e=>{assert.equal(e.message,code);if(sqlstate)assert.equal(e.code,sqlstate);return true;};

test('O-35 preimage: a cancellation by the worker counts against reliability (what a mutual end must not do)',async()=>{
 const f=await fixture({withPackage:false});try{
  const a=await f.agreement();await f.actor(W);await f.cancel(a,'Ne mogu.');
  assert.equal((await f.trust()).cancelledByWorker,1);assert.equal((await f.trust()).qualifying,1);
 }finally{await f.db.close();}
});

test('accepted: the Dogovor is cancelled by the one writer, final, and not counted against the worker',async()=>{
 const f=await fixture();try{
  const a=await f.agreement();await f.actor(W);
  const p=await f.propose(a,'Bolest u porodici.');
  assert.equal(p.status,'PENDING');assert.equal(p.proposedByMe,true);assert.equal(p.note,'Bolest u porodici.');
  assert.equal(new Date(p.expiresAt)-new Date(p.createdAt),48*3600e3);
  const ev=await f.q("select recipient_user_id,recipient_role,event_type,payload from public.user_activity_events where dedupe_key like 'agreement-mutual-cancel:%'");
  assert.deepEqual(ev.map(e=>[e.recipient_user_id,e.recipient_role,e.event_type,e.payload.title]),[[R,'REQUESTER','EXECUTION_STATE_CHANGED','Predlog za sporazumni prekid']]);
  await assert.rejects(f.respond(p.proposalId,true),err('NOT_RESPONDER','42501'),'the proposer cannot answer');
  await f.actor(R);const seen=await f.read(a);assert.equal(seen.latest.status,'PENDING');assert.equal(seen.latest.proposedByMe,false);assert.equal(seen.canPropose,false);
  const done=await f.respond(p.proposalId,true);assert.equal(done.status,'ACCEPTED');
  assert.equal(await f.status(a),'CANCELLED');
  assert.equal((await f.respond(p.proposalId,true)).status,'ACCEPTED','an exact replay answers the same');
  assert.equal((await f.respond(p.proposalId,false)).status,'ACCEPTED','a different late answer reads the settled state');
  const t=await f.trust();
  assert.equal(t.cancelledByWorker,0);assert.equal(t.cancelledByRequester,0);assert.equal(t.cancelledSideUnknown,0);assert.equal(t.cancelledMutually,1);assert.equal(t.qualifying,0);
  const msgs=(await f.q('select sender_account_id,body from public.agreement_messages where agreement_id=$1 order by created_at,body',[a])).map(m=>[m.sender_account_id,m.body]);
  assert.deepEqual(msgs,[[W,'Predlažem sporazumni prekid Dogovora. Napomena: Bolest u porodici.'],[R,'Otkazujem Dogovor. Razlog: Sporazumni prekid, na predlog druge strane.']]);
  assert.equal((await f.read(a)).canPropose,false);
 }finally{await f.db.close();}
});

test('declined: the Dogovor stays, the proposer is told, and a new proposal may follow; withdraw stops the undelivered notice',async()=>{
 const f=await fixture();try{
  const a=await f.agreement();await f.actor(R);const p=await f.propose(a);assert.equal(p.note,null);
  await f.actor(W);assert.equal((await f.respond(p.proposalId,false)).status,'DECLINED');
  assert.equal(await f.status(a),'CONFIRMED');
  assert.equal(await f.v("select recipient_user_id as value from public.user_activity_events where dedupe_key=$1",['agreement-mutual-cancel-declined:'+p.proposalId]),R);
  await f.actor(R);const again=await f.propose(a);assert.equal(again.status,'PENDING');
  await assert.rejects(f.propose(a),err('MUTUAL_CANCEL_PENDING','P0001'),'one open proposal per Dogovor');
  await f.actor(W);await assert.rejects(f.withdraw(again.proposalId),err('NOT_PROPOSER','42501'));
  await f.actor(R);assert.equal((await f.withdraw(again.proposalId)).status,'WITHDRAWN');
  assert.deepEqual((await f.q("select state from public.notification_deliveries where dedupe_key like $1 order by dedupe_key",['agreement-mutual-cancel:'+again.proposalId+'%'])).map(r=>r.state),['EXPIRED','EXPIRED']);
  await f.actor(W);assert.equal((await f.respond(again.proposalId,true)).status,'WITHDRAWN','a withdrawn proposal cannot be accepted');
  assert.equal(await f.status(a),'CONFIRMED');
 }finally{await f.db.close();}
});

test('48 hours, terms, "done" and one-sided cancellation settle an open proposal; nothing is cancelled by it',async()=>{
 const f=await fixture();try{
  const a=await f.agreement();await f.actor(W);const p=await f.propose(a);
  await f.q("update private.agreement_mutual_cancellations_v1 set created_at=created_at-interval '49 hours',expires_at=expires_at-interval '49 hours' where id=$1",[p.proposalId]);
  await f.actor(R);assert.equal((await f.read(a)).latest.status,'EXPIRED');assert.equal((await f.read(a)).canPropose,true);
  assert.equal((await f.respond(p.proposalId,true)).status,'EXPIRED');assert.equal(await f.status(a),'CONFIRMED');
  // Terms moved after the proposal.
  await f.actor(W);const p2=await f.propose(a);await f.q('update public.agreements set current_version=2 where id=$1',[a]);await f.q('update public.agreement_execution set agreement_version=2 where agreement_id=$1',[a]);
  await f.actor(R);assert.equal((await f.respond(p2.proposalId,true)).status,'SUPERSEDED');assert.equal(await f.status(a),'CONFIRMED');
  // The worker said the work is done: no mutual proposal, and an open one is superseded.
  const b=await f.agreement('AWAITING_REQUESTER');await f.actor(W);await assert.rejects(f.propose(b),err('MUTUAL_CANCEL_NOT_ALLOWED','P0001'));
  // A one-sided cancellation while a proposal is open: the proposal reads superseded and cannot be answered into anything.
  const c=await f.agreement();await f.actor(W);const p3=await f.propose(c);await f.actor(R);await f.cancel(c,'Promena plana.');
  assert.equal((await f.read(c)).latest.status,'SUPERSEDED');assert.equal((await f.respond(p3.proposalId,true)).status,'SUPERSEDED');
  assert.equal((await f.trust()).cancelledByRequester,1);assert.equal((await f.trust()).cancelledMutually,0);
 }finally{await f.db.close();}
});

test('blocked or closing pair, strangers, keys and limits',async()=>{
 const f=await fixture();try{
  const a=await f.agreement();await f.q('insert into private.fixture_blocks values($1,$2)',[R,W]);
  await f.actor(W);await assert.rejects(f.propose(a),err('MUTUAL_CANCEL_UNAVAILABLE','P0001'));assert.equal((await f.read(a)).canPropose,false);
  await f.q('delete from private.fixture_blocks');
  await f.actor(X);await assert.rejects(f.propose(a),err('NOT_PARTY','42501'));assert.equal(await f.read(a),null,'a stranger learns nothing');
  await f.actor(W);await assert.rejects(f.propose(a,'x'.repeat(501)),err('NOTE_TOO_LONG','22023'));
  await assert.rejects(f.propose(a,null,randomUUID(),2),e=>e.message==='STALE_REVIEW_REQUIRED');
  const key=randomUUID();const p=await f.propose(a,null,key);assert.equal((await f.propose(a,null,key)).proposalId,p.proposalId,'replay');
  const b=await f.agreement();await assert.rejects(f.propose(b,null,key),err('MUTUAL_CANCEL_KEY_REUSED','P0001'));
  await f.actor(X);await assert.rejects(f.respond(p.proposalId,true),err('MUTUAL_CANCEL_NOT_FOUND','P0002'));
  await f.actor('');await assert.rejects(f.read(a),err('AUTH_REQUIRED'));
  assert.equal(await f.v("select has_table_privilege('authenticated','private.agreement_mutual_cancellations_v1','select') as value"),false);
  for(const s of ['rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)','rpc_respond_mutual_cancel_v1(uuid,boolean)','rpc_withdraw_mutual_cancel_v1(uuid)','rpc_agreement_mutual_cancel_v1(uuid)']){
   assert.equal(await f.v(`select has_function_privilege('anon','public.${s}','execute') as value`),false,s);
   assert.equal(await f.v(`select has_function_privilege('authenticated','public.${s}','execute') as value`),true,s);
  }
 }finally{await f.db.close();}
});

test('O-35 unilateral reason exception is limited to blocked or closing pairs and rolls back exactly',async()=>{
 const f=await fixture();try{
  const forward=load('o35_unilateral_reason_exception_20261211.candidate.sql');
  const reverse=load('o35_unilateral_reason_exception_20261211.rollback.sql');
  const hashes=()=>f.q(`select oid::regprocedure::text as signature,md5(prosrc) as hash,to_jsonb(pg_proc)-'prosrc' as attrs
    from pg_proc where oid in (to_regprocedure('public.rpc_cancel_agreement(uuid,text)'),
      to_regprocedure('public.rpc_agreement_mutual_cancel_v1(uuid)')) order by 1`);
  const before=await hashes();await f.db.exec(forward);const after=await hashes();
  assert.deepEqual(after.map(x=>x.attrs),before.map(x=>x.attrs),'writer and reader keep ACL, owner and security attributes');
  assert.equal(after.filter((x,i)=>x.hash!==before[i].hash).length,2);
  await f.actor(W);
  const normal=await f.agreement();
  assert.equal((await f.read(normal)).reasonRequired,true);
  await assert.rejects(f.cancel(normal,''),err('REASON_REQUIRED','P0001'));
  assert.equal(await f.status(normal),'CONFIRMED');
  const blocked=await f.agreement();await f.q('insert into private.fixture_blocks values($1,$2)',[R,W]);
  assert.equal((await f.read(blocked)).reasonRequired,false);
  await f.cancel(blocked,'');
  assert.equal(await f.status(blocked),'CANCELLED');
  assert.equal((await f.q('select id from public.agreement_messages where agreement_id=$1',[blocked])).length,0);
  await f.q('delete from private.fixture_blocks');
  const closing=await f.agreement();await f.q('insert into private.fixture_closing values($1)',[R]);
  assert.equal((await f.read(closing)).reasonRequired,false);
  await f.cancel(closing,null);
  assert.equal(await f.status(closing),'CANCELLED');
  assert.equal((await f.q('select id from public.agreement_messages where agreement_id=$1',[closing])).length,0);
  await f.q('delete from private.fixture_closing');
  const raced=await f.agreement();await f.q('insert into private.fixture_blocks values($1,$2)',[R,W]);
  assert.equal((await f.read(raced)).reasonRequired,false);
  await f.q('delete from private.fixture_blocks');
  await assert.rejects(f.cancel(raced,''),err('REASON_REQUIRED','P0001'),'writer rechecks under its locks');
  assert.equal(await f.status(raced),'CONFIRMED');
  const stated=await f.agreement();await f.cancel(stated,'Razlog ostaje sačuvan.');
  assert.deepEqual((await f.q('select body from public.agreement_messages where agreement_id=$1',[stated])).map(x=>x.body),
    ['Otkazujem Dogovor. Razlog: Razlog ostaje sačuvan.']);
  await assert.rejects(f.db.exec(forward),err('O35_REASON_PREIMAGE_MISMATCH','55000'));
  await f.db.exec('rollback');
  await f.db.exec(reverse);assert.deepEqual(await hashes(),before);
  await assert.rejects(f.cancel(await f.agreement(),''),err('REASON_REQUIRED','P0001'));
 }finally{await f.db.close();}
});

test('package text and rollback: preflight pins, writer untouched, rollback restores the preimage',async()=>{
 assert.match(pkg,/O35_PREFLIGHT_GATES_OPEN/);
 for(const f of pre.functions) assert.ok(pkg.includes(`is distinct from '${f.prosrc_md5}'`),f.signature);
 assert.doesNotMatch(pkg,/create or replace function public\.rpc_cancel_agreement/i);
 const f=await fixture();try{
  const post=await f.v("select md5(prosrc) as value from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')");
  assert.ok(rollback.includes(`is distinct from '${post}'`),'rollback pins the post body '+post);
  await f.db.exec(rollback);
  assert.equal(await f.v("select to_regclass('private.agreement_mutual_cancellations_v1')::text as value"),null);
  assert.equal(await f.v("select md5(prosrc) as value from pg_proc where oid=to_regprocedure('private.work_trust_counts_v1(uuid)')"),pre.functions.find(x=>x.signature==='private.work_trust_counts_v1(uuid)').prosrc_md5);
  assert.equal(await f.v("select count(*)::int as value from pg_proc where proname ~ 'mutual_cancel'"),0);
 }finally{await f.db.close();}
});

test('O35 exact replay candidate binds all command facts and reverses only the existing writer body',async()=>{
 const f=await fixture();try{
  const forward=load('o35_exact_proposal_replay.candidate.sql'),reverse=load('rollback_o35_exact_proposal_replay.candidate.sql');
  const metadata=()=>f.q("select oid::regprocedure::text as signature, md5(prosrc) as hash, to_jsonb(pg_proc)-'prosrc' as attrs from pg_proc where proname ~ 'mutual_cancel' order by 1");
  const before=await metadata();
  await f.db.exec(forward);
  const after=await metadata();
  assert.deepEqual(after.map(x=>x.attrs),before.map(x=>x.attrs));
  assert.deepEqual(after.filter((x,i)=>x.hash!==before[i].hash).map(x=>x.signature),['rpc_propose_mutual_cancel_v1(uuid,integer,text,uuid)']);
  const a=await f.agreement(),b=await f.agreement(),key=randomUUID();
  await f.actor(W);
  const p=await f.propose(a,'  Dogovorena napomena.  ',key);
  const state=()=>f.q("select (select count(*) from private.agreement_mutual_cancellations_v1)::int as proposals,(select count(*) from public.agreement_messages)::int as messages,(select count(*) from public.user_activity_events)::int as events,(select count(*) from public.notification_deliveries)::int as deliveries");
  const stable=await state();
  assert.equal((await f.propose(a,'Dogovorena napomena.',key)).proposalId,p.proposalId);
  for(const [agreement,note,version] of [[a,'Druga napomena.',1],[a,null,1],[a,'Dogovorena napomena.',2],[b,'Dogovorena napomena.',1]])
   await assert.rejects(f.propose(agreement,note,key,version),err('MUTUAL_CANCEL_KEY_REUSED','P0001'));
  assert.deepEqual(await state(),stable);
  await f.q('update public.agreements set current_version=2 where id=$1',[a]);
  await f.q('update public.agreement_execution set agreement_version=2 where agreement_id=$1',[a]);
  assert.equal((await f.propose(a,'Dogovorena napomena.',key,1)).status,'SUPERSEDED','exact historical replay is read-only, not a new proposal');
  await f.q("update public.agreement_messages set body='Sadržaj uklonjen pri zatvaranju naloga.' where agreement_id=$1",[a]);
  for(const note of [null,'Dogovorena napomena.'])await assert.rejects(f.propose(a,note,key,1),err('MUTUAL_CANCEL_KEY_REUSED','P0001'));
  assert.equal((await f.read(a)).latest.note,null,'readback never reconstructs erased text');
  assert.deepEqual(await state(),stable);
  const emptyKey=randomUUID(),empty=await f.propose(b,null,emptyKey);
  assert.equal((await f.propose(b,'  ',emptyKey)).proposalId,empty.proposalId);
  await assert.rejects(f.propose(b,'Nova napomena.',emptyKey),err('MUTUAL_CANCEL_KEY_REUSED','P0001'));
  await assert.rejects(f.db.exec(forward),err('O35_REPLAY_PREIMAGE_MISMATCH'));
  await f.db.exec(reverse);
  assert.deepEqual(await metadata(),before);
  await assert.rejects(f.db.exec(reverse),err('O35_REPLAY_ROLLBACK_PREIMAGE_MISMATCH'));
 }finally{await f.db.close();}
});
