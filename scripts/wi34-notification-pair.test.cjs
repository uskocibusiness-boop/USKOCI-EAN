'use strict';
// WI-34 F-144/F-373: the two notification sets are written in ONE server call (one transaction), never one after the other.
// Real TS through the harness with a recording RPC; the hosted transaction is proven by the DEV readback in the SQL file.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness}=require('./ux-component-harness.cjs');
const root=path.join(__dirname,'..');
const read=f=>fs.readFileSync(path.join(root,f),'utf8');
const A='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const S={in_app_enabled:true,push_enabled:false,opportunities_enabled:true,responses_enabled:true,dogovor_enabled:true,execution_enabled:true,
 recovery_enabled:true,account_enabled:true,quiet_hours_enabled:false,quiet_start:null,quiet_end:null,quiet_timezone:'Europe/Belgrade'};
const row=(role,revision,settings)=>({userId:A,exists:true,roleContext:role,revision,updatedAt:'2026-12-06T10:00:00Z',settings});
function service(reply){
 const calls=[];
 const h=createHarness({'src/data/supabaseClient.ts':{supabaseKlijent:()=>({})}});
 const svc=h.load('src/data/notificationPreferencesClientService.ts').createNotificationPreferencesService(async(name,args)=>{calls.push({name,args});return reply(args);});
 return {svc,calls};
}

test('both sets go in one call with their own revisions',async()=>{
 const on={...S,push_enabled:true};
 const {svc,calls}=service(()=>({data:{REQUESTER:row('REQUESTER',4,on),WORKER:row('WORKER',8,on)},error:null}));
 const out=await svc.saveBoth(A,{REQUESTER:{settings:on,expectedRevision:3},WORKER:{settings:on,expectedRevision:7}});
 assert.equal(calls.length,1);
 assert.equal(calls[0].name,'rpc_set_notification_preferences_pair_v1');
 assert.equal(calls[0].args.p_requester_revision,3);assert.equal(calls[0].args.p_worker_revision,7);
 assert.equal(out.REQUESTER.revision,4);assert.equal(out.WORKER.revision,8);
});

test('one changed set sends the other as null and a reply for an unasked set is refused',async()=>{
 const on={...S,push_enabled:true};
 const {svc,calls}=service(()=>({data:{REQUESTER:null,WORKER:row('WORKER',2,on)},error:null}));
 await svc.saveBoth(A,{WORKER:{settings:on,expectedRevision:1}});
 assert.equal(calls[0].args.p_requester_settings,null);assert.equal(calls[0].args.p_requester_revision,null);
 const bad=service(()=>({data:{REQUESTER:row('REQUESTER',2,on),WORKER:row('WORKER',2,on)},error:null}));
 await assert.rejects(bad.svc.saveBoth(A,{WORKER:{settings:on,expectedRevision:1}}),e=>e.code==='INVALID_RESPONSE');
});

test('a conflict on either set is one conflict; a reply with the wrong revision is refused',async()=>{
 const {svc}=service(()=>({data:null,error:{code:'PT409'}}));
 await assert.rejects(svc.saveBoth(A,{REQUESTER:{settings:S,expectedRevision:1},WORKER:{settings:S,expectedRevision:1}}),e=>e.code==='CONFLICT');
 const stale=service(()=>({data:{REQUESTER:row('REQUESTER',5,S),WORKER:null},error:null}));
 await assert.rejects(stale.svc.saveBoth(A,{REQUESTER:{settings:S,expectedRevision:1}}),e=>e.code==='INVALID_RESPONSE');
 await assert.rejects(stale.svc.saveBoth(A,{}),e=>e.code==='INVALID_SETTINGS');
});

test('the retired urgency override is absent from writes and rejected in stale responses',async()=>{
 const stale={...S,urgent_overrides_quiet_hours:true};
 const {svc,calls}=service(()=>({data:{REQUESTER:row('REQUESTER',2,S),WORKER:null},error:null}));
 await svc.saveBoth(A,{REQUESTER:{settings:S,expectedRevision:1}});
 assert.equal(Object.hasOwn(calls[0].args.p_requester_settings,'urgent_overrides_quiet_hours'),false);
 await assert.rejects(svc.saveBoth(A,{REQUESTER:{settings:stale,expectedRevision:1}}),e=>e.code==='INVALID_SETTINGS');
 const old=service(()=>({data:row('REQUESTER',1,stale),error:null}));
 await assert.rejects(old.svc.read(A,'REQUESTER'),e=>e.code==='INVALID_RESPONSE');
});

test('the screen and the DEV auto-enrollment no longer write the sets one by one',()=>{
 for(const f of ['src/ui/notifications/PushPreferences.tsx','src/ui/notifications/DevAutoPushEnrollment.tsx']){
  const s=read(f);
  assert.doesNotMatch(s,/notificationPreferencesClientService\.save\(/,f);
  assert.match(s,/notificationPreferencesClientService\.saveBoth\(/,f);
 }
});

test('the SQL package reuses the single writer, keeps anon out and never touches the old RPC',()=>{
 const sql=read('scripts/sql/wi34_notification_preferences_pair_20261206.sql');
 assert.match(sql,/security invoker set search_path = ''/);
 assert.match(sql,/public\.rpc_set_notification_preferences\(p_expected_user_id, 'REQUESTER'[\s\S]*public\.rpc_set_notification_preferences\(p_expected_user_id, 'WORKER'/);
 assert.match(sql,/revoke all on function public\.rpc_set_notification_preferences_pair_v1\(uuid,jsonb,bigint,jsonb,bigint\) from public, anon;/);
 assert.doesNotMatch(sql,/^\s*(create or replace|alter|drop)\b/im);
 assert.match(sql,/d07d80e3c9f689482fb2edf6b95587b4[\s\S]*d07d80e3c9f689482fb2edf6b95587b4/);
 assert.match(read('scripts/sql/wi34_notification_preferences_pair_20261206_rollback.sql'),/drop function if exists public\.rpc_set_notification_preferences_pair_v1/);
});
