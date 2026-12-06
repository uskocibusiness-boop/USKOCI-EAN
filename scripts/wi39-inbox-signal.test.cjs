'use strict';
// WI-39: a new inbox event sends one empty private hint to its recipient only; a failed send never fails the write.
// PGlite with stub realtime/auth schemas; hosted Realtime delivery and Android are not proven here.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const pkg=load('wi39_inbox_signal_20261206.sql'),rollback=load('rollback_wi39_inbox_signal_20261206.sql');
const A='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',B='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
async function db(){
 const d=new PGlite();
 await d.exec(`create role anon; create role authenticated;
 create schema private; create schema realtime; create schema auth;
 create function private.data_export_policy_binding() returns text language sql as $$select null::text$$;
 create function private.closure_binding_v5() returns text language sql as $$select null::text$$;
 create function private.closure_erasure_binding_v5() returns text language sql as $$select null::text$$;
 create function private.retention_execution_binding() returns text language sql as $$select null::text$$;
 create function private.retention_ai_source_ready() returns boolean language sql as $$select false$$;
 create table realtime.messages(topic text, extension text, event text, payload jsonb, private boolean);
 alter table realtime.messages enable row level security;
 create table realtime.fail(on_ boolean); insert into realtime.fail values(false);
 create function realtime.send(payload jsonb, event text, topic text, private boolean) returns void language plpgsql as $$
 begin if (select on_ from realtime.fail) then raise exception 'REALTIME_DOWN'; end if;
 insert into realtime.messages values(topic,'broadcast',event,payload||jsonb_build_object('id',gen_random_uuid()),private); end $$; -- like hosted realtime.send
 create function realtime.topic() returns text language sql as $$select current_setting('realtime.topic',true)$$;
 create function auth.uid() returns uuid language sql as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
 create table public.user_activity_events(id uuid primary key default gen_random_uuid(), recipient_user_id uuid not null, recipient_role text,
  event_type text, title text, dedupe_key text unique);`);
 return d;
}
const emit=(d,who,key)=>d.query(`insert into public.user_activity_events(recipient_user_id,recipient_role,event_type,title,dedupe_key) values($1,'WORKER','X','Tajni naslov',$2) on conflict (dedupe_key) do nothing`,[who,key]);
const sent=async d=>(await d.query("select topic,event,payload-'id' as payload,private,array(select jsonb_object_keys(payload)) as keys from realtime.messages order by topic")).rows;

test('a new event sends one empty private hint on the recipient topic; a duplicate sends nothing',async()=>{
 const d=await db();try{
 await d.exec(pkg);
 await emit(d,A,'k1');await emit(d,A,'k1');await emit(d,B,'k2');
 assert.deepEqual(await sent(d),[{topic:'inbox:'+A,event:'changed',payload:{},private:true,keys:['id']},{topic:'inbox:'+B,event:'changed',payload:{},private:true,keys:['id']}]);
 assert.doesNotMatch(JSON.stringify(await sent(d)),/Tajni|WORKER|X/,'the wire carries no event content');
 }finally{await d.close();}
});
test('a failed send never fails the event write',async()=>{
 const d=await db();try{
 await d.exec(pkg);await d.exec('update realtime.fail set on_=true');
 await emit(d,A,'k1');
 assert.equal((await d.query('select count(*)::int c from public.user_activity_events')).rows[0].c,1);
 assert.equal((await sent(d)).length,0);
 }finally{await d.close();}
});
test('only the recipient may join its topic; nobody else, and anon never',async()=>{
 // Hosted Realtime authorizes a private join by evaluating the realtime.messages SELECT policy with realtime.topic() set to
 // the channel being joined; the stub reproduces that check, not the socket.
 const d=await db();try{
 await d.exec(pkg);await emit(d,A,'k1');
 await d.exec('grant usage on schema realtime, auth to authenticated, anon; grant select on realtime.messages to authenticated, anon;');
 const join=async(role,sub,topic)=>{await d.exec(`set role ${role}; select set_config('request.jwt.claim.sub','${sub}',false); select set_config('realtime.topic','${topic}',false);`);
  const r=(await d.query('select exists(select 1 from realtime.messages) ok')).rows[0].ok;await d.exec('reset role');return r;};
 assert.equal(await join('authenticated',A,'inbox:'+A),true);
 assert.equal(await join('authenticated',B,'inbox:'+A),false,'another account cannot join');
 assert.equal(await join('authenticated',A,'agreement:'+A),false,'no other topic is opened');
 assert.equal(await join('anon','','inbox:'+A),false);
 }finally{await d.close();}
});
test('preflight refuses a second run; rollback returns to the preimage',async()=>{
 const d=await db();try{
 await d.exec(pkg);await assert.rejects(d.exec(pkg),/WI39_PREFLIGHT_UNEXPECTED_STATE/);
 await d.exec(rollback);
 assert.equal((await d.query("select count(*)::int c from pg_trigger where tgrelid='public.user_activity_events'::regclass and not tgisinternal")).rows[0].c,0);
 assert.equal((await d.query("select count(*)::int c from pg_policy where polrelid='realtime.messages'::regclass")).rows[0].c,0);
 await d.exec(pkg);
 }finally{await d.close();}
});
test('package text: gates checked, no grant to clients, no change to sealed bodies',()=>{
 assert.match(pkg,/retention_ai_source_ready\(\)/);assert.match(pkg,/WI39_POSTFLIGHT_MISMATCH/);
 assert.doesNotMatch(pkg,/^\s*grant\b/im);assert.doesNotMatch(pkg,/create or replace/i);
 assert.match(pkg,/'\{\}'::jsonb, 'changed'/);
});
