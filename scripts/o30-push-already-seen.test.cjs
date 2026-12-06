'use strict';
// O-30 (owner, 06.12.2026): no push for a notification the person already saw in the app. The exact DEV preimage of
// private.push_suppression and the R10 package body run on PGlite with the columns they read. Not hosted, not Android.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const pkg=load('o30_push_already_seen_20261206.sql'),rollback=load('rollback_o30_push_already_seen_20261206.sql');
const fn=sql=>sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION private.push_suppression'),sql.indexOf('end $function$\n;')+'end $function$\n;'.length);
const prosrc=sql=>{const f=fn(sql);return f.slice(f.indexOf('AS $function$')+'AS $function$'.length,f.lastIndexOf('$function$'));};
const md5=t=>crypto.createHash('md5').update(t,'utf8').digest('hex');
const U='00000000-0000-4000-8000-000000000001';
async function db(){
 const d=new PGlite();
 await d.exec(`create schema private;
 create function private.data_export_policy_binding() returns text language sql as $$select null::text$$;
 create function private.closure_binding_v5() returns text language sql as $$select null::text$$;
 create function private.closure_erasure_binding_v5() returns text language sql as $$select null::text$$;
 create function private.retention_execution_binding() returns text language sql as $$select null::text$$;
 create function private.retention_ai_source_ready() returns boolean language sql as $$select false$$;
 create table public.user_activity_events(id uuid primary key default gen_random_uuid(), recipient_user_id uuid, recipient_role text,
  event_type text, entity_type text, entity_id uuid, entity_version int, read_at timestamptz);
 create table public.notification_deliveries(id uuid primary key default gen_random_uuid(), event_id uuid, recipient_user_id uuid,
  recipient_role text, channel text, state text, expires_at timestamptz);
 create table public.marketplace_responses(need_id uuid, worker_account_id uuid, submitted_against_need_revision int, response_kind text,
  status text, created_at timestamptz, id uuid);
 create function private.push_preference_suppression_v1(uuid,text,text,timestamptz) returns text language sql as $$select null::text$$;`);
 await d.exec(fn(rollback));
 await d.exec(`revoke all on function private.push_suppression(public.notification_deliveries) from public`);
 return d;
}
async function why(d,read){
 const e=(await d.query(`insert into public.user_activity_events(recipient_user_id,recipient_role,event_type,entity_type,read_at) values($1,'WORKER','MESSAGE_RECEIVED','AGREEMENT',$2) returning id`,[U,read])).rows[0].id;
 const x=(await d.query(`insert into public.notification_deliveries(event_id,recipient_user_id,recipient_role,channel,state,expires_at) values($1,$2,'WORKER','PUSH','QUEUED',now()+interval '1 hour') returning id`,[e,U])).rows[0].id;
 return (await d.query('select private.push_suppression(x) r from public.notification_deliveries x where id=$1',[x])).rows[0].r;
}
test('preimage: an already seen notification is still pushed (the defect)',async()=>{
 const d=await db();try{assert.equal(await why(d,new Date().toISOString()),null);assert.equal(await why(d,null),null);}finally{await d.close();}
});
test('package: a seen notification is suppressed as ALREADY_SEEN; an unseen one still goes',async()=>{
 const d=await db();try{
 await d.exec(pkg);
 assert.equal(await why(d,new Date().toISOString()),'ALREADY_SEEN');
 assert.equal(await why(d,null),null);
 }finally{await d.close();}
});
test('package md5s match the DEV preimage and the expected post-image; rollback restores it',async()=>{
 assert.equal(md5(prosrc(rollback)),'ad236177b89b8dbf872ec642be8385e8');
 assert.equal(md5(prosrc(pkg)),'7db451ec7743d79272d764d74737f0bf');
 assert.match(pkg,/IS DISTINCT FROM 'ad236177b89b8dbf872ec642be8385e8'/);assert.match(pkg,/IS DISTINCT FROM '7db451ec7743d79272d764d74737f0bf'/);
 assert.doesNotMatch(pkg,/^\s*(grant|revoke|alter|drop|create trigger)\b/im);
 const d=await db();try{
 await d.exec(pkg);await assert.rejects(d.exec(pkg),/R10_RESEAL_PREIMAGE_DRIFT/,'a second run stops');
 await d.exec(rollback);assert.equal(await why(d,new Date().toISOString()),null);
 await assert.rejects(d.exec(rollback),/R10_ROLLBACK_UNEXPECTED_LIVE_BODY/);
 }finally{await d.close();}
});
