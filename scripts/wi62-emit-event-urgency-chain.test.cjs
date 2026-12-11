'use strict';
// Current-snapshot caller inventory and a runtime check of the retired urgency
// semantics. This is deliberately not an R10 digest or a promotion proof.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');

const root=path.join(__dirname,'..');
const schema=path.join(root,'supabase/schema/current');
const manifest=JSON.parse(fs.readFileSync(path.join(schema,'manifest.json'),'utf8'));
const read=file=>fs.readFileSync(path.join(schema,file),'utf8');
const md5=s=>crypto.createHash('md5').update(s).digest('hex');
const entry=name=>manifest.entries.find(e=>e.schema+'.'+e.name===name);
const emit=entry('private.emit_event');
const helper=entry('private.push_preference_suppression_v1');
const callers=manifest.entries.filter(e=>e.file?.endsWith('.sql') && e.name!=='emit_event'
  && read(e.file).includes('private.emit_event('));
const sourceDigest=read(entry('private.closure_source_digest_v5').file);
const erasureDigest=read(entry('private.closure_erasure_program_digest_v5').file);
const indexed=(source,e)=>source.includes(e.schema+'.'+e.name+'(');
const original=read(emit.file);

test('all current emit_event callers are manifest-captured and expose the R10 intersection',()=>{
 assert.equal(callers.length,28);
 assert.equal(callers.reduce((n,e)=>n+read(e.file).split('private.emit_event(').length-1,0),30);
 for(const e of [emit,helper,...callers]) assert.equal(md5(read(e.file)),e.md5,e.file);
 assert.deepEqual(callers.filter(e=>indexed(sourceDigest,e)).map(e=>e.schema+'.'+e.name).sort(),[
  'public.rpc_send_agreement_photo_message_v5','public.rpc_send_agreement_voice_message_v1']);
 assert.deepEqual(callers.filter(e=>indexed(erasureDigest,e)).map(e=>e.schema+'.'+e.name).sort(),[
  'public.rpc_decline_response','public.rpc_send_agreement_photo_message_v5','public.rpc_send_agreement_voice_message_v1']);
 assert.match(original,/p_urgency := 'NORMAL';/);
 assert.match(original,/p_entity_version, p_urgency, p_payload/);
 for(const e of callers) assert.doesNotMatch(read(e.file),/\bHITNO\b/,e.file);
 assert.match(read(entry('private.dispatch_next_wave').file),/p_urgency\s*=>\s*'NORMAL'/);
 const copy=fs.readFileSync(path.join(root,'scripts/sql/notification_copy_direct_20261210.candidate.sql'),'utf8');
 assert.match(copy,/CREATE OR REPLACE FUNCTION private\.emit_event\(/);
 assert.match(copy,/p_urgency text DEFAULT 'NORMAL'/);
});

test('exact current emit_event body stores NORMAL and quiet hours suppress PUSH despite HITNO input',async()=>{
 const db=new PGlite();
 try{
  await db.exec(`create schema private;
    create table public.notification_preferences(user_id uuid,role_context text,in_app_enabled boolean not null default true,
      push_enabled boolean not null default false,opportunities_enabled boolean not null default true,
      responses_enabled boolean not null default true,dogovor_enabled boolean not null default true,
      execution_enabled boolean not null default true,recovery_enabled boolean not null default true,
      account_enabled boolean not null default true,quiet_hours_enabled boolean not null default false,
      quiet_start time,quiet_end time,quiet_timezone text not null default 'Europe/Belgrade');
    create table public.user_activity_events(id uuid primary key default gen_random_uuid(),recipient_user_id uuid,
      recipient_role text,event_type text,entity_type text,entity_id uuid,entity_version integer,
      urgency text,payload jsonb,dedupe_key text unique);
    create table public.notification_deliveries(id uuid primary key default gen_random_uuid(),event_id uuid,
      recipient_user_id uuid,recipient_role text,channel text,priority text,state text,suppression_reason text,
      title text,body text,dedupe_key text unique,expires_at timestamptz);
    create function private.category_of_event(text) returns text language sql immutable as $$select 'dogovor'$$;
    create function private.notification_copy_v5(text) returns text language sql immutable as $$select $1$$;`);
  await db.exec(read(helper.file)+';');
  await db.exec(original+';');
  for(const e of [helper,emit]){
    const identity=e.schema+'.'+e.name+'('+e.identity.slice(e.identity.indexOf('(')+1).replace(/\b\w+\s+(?=(?:uuid|text|jsonb|integer|timestamp with time zone))/g,'');
    const actual=(await db.query('select md5(pg_get_functiondef($1::regprocedure)) h',[identity])).rows[0].h;
    assert.equal(actual,e.md5,e.file);
  }
  const user='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  await db.exec(`insert into public.notification_preferences(user_id,role_context,push_enabled,
    quiet_hours_enabled,quiet_start,quiet_end) values ('${user}','WORKER',true,true,'00:00','23:59')`);
  await db.query(`select private.emit_event(p_recipient=>$1,p_role=>'WORKER',p_event_type=>'MESSAGE_RECEIVED',
    p_entity_type=>'AGREEMENT',p_entity_id=>null,p_entity_version=>1,p_title=>'title',p_body=>'body',
    p_dedupe_key=>'urgent-probe',p_urgency=>'HITNO',p_payload=>'{}'::jsonb,p_expires_at=>null)`,[user]);
  const event=(await db.query(`select urgency from public.user_activity_events where dedupe_key='urgent-probe'`)).rows[0];
  const deliveries=(await db.query(`select channel,priority,state,suppression_reason from public.notification_deliveries
    where event_id=(select id from public.user_activity_events where dedupe_key='urgent-probe') order by channel`)).rows;
  assert.equal(event.urgency,'NORMAL');
  assert.deepEqual(deliveries,[
    {channel:'IN_APP',priority:'NORMAL',state:'CREATED',suppression_reason:null},
    {channel:'PUSH',priority:'NORMAL',state:'SUPPRESSED',suppression_reason:'QUIET_HOURS'},
  ]);
 }finally{await db.close();}
});
