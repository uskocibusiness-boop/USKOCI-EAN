'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {fixture,NEED,OWNER,WORKER,PROFILE,ABSENT}=require('./distribution-batch-fit.fixture.cjs');
async function compare(db,label,nid=NEED,pid=PROFILE){
 const result=await db.query(`SELECT first_refusal,
  private.worker_need_fit_before_m02($1,$2,first_refusal) old_fit,
  private.worker_need_fit_v1($1,$2,first_refusal) new_fit
  FROM (VALUES(false),(true)) v(first_refusal)`,[nid,pid]);
 for(const row of result.rows) assert.deepEqual(row.new_fit,row.old_fit,`${label}, firstRefusal=${row.first_refusal}`);
 const admitted=(await db.query(`SELECT private.dispatch_cheap_before_m02($1,$2)
  AND coalesce((private.match_detail_without_calendar($1,$2)->>'dispatchEligible')::boolean,false) before,
  private.dispatch_current_candidate_admitted_v2($1,$2) after`,[nid,pid])).rows[0];
 assert.equal(admitted.after,admitted.before,`${label}, original cheap AND detail versus shared batch current gate`);
}

test('one batch fit preserves canonical scalar JSON including first-refusal precedence across 160 scope/geography/hard/time combinations',async()=>{
 const db=await fixture();
 try{
  let checked=0;
  for(const mode of ['STATIONARY','REMOTE']) for(const scopes of [
   ['EXACT','NO_SAFE_MATCH'],['NO_SAFE_MATCH','EXACT'],['INHERITED_STANDARD','EXACT'],['NO_SAFE_MATCH','NO_SAFE_MATCH']
  ]) for(const geo of [true,false]) for(const condition of ['normal','blocked','world','identity','calendar','draft','own','combined','null_geo','tier2']){
   await db.query('UPDATE public.needs SET execution_location_mode=$1,requester_account_id=$2,verified_identity_required=$3',
    [mode,condition==='own'?WORKER:OWNER,condition==='identity'||condition==='combined']);
   await db.query('UPDATE public.app_profiles SET profile_status=$1',[condition==='draft'?'DRAFT':'ACTIVE']);
   await db.query(`UPDATE private.fixture SET on_tier=$1,remote_tier=$2,geo_area=$3,blocked=$4,
    same_world=$5,identity_ok=$6,time_tier=$7`,[...scopes,condition==='null_geo'?null:geo,
    condition==='blocked'||condition==='combined',condition!=='world'&&condition!=='combined',
    condition!=='identity'&&condition!=='combined',condition==='calendar'?null:condition==='tier2'?2:1]);
   await compare(db,JSON.stringify({mode,scopes,geo,condition}));checked++;
  }
  assert.equal(checked,160);
  await compare(db,'missing need',ABSENT);
  await compare(db,'missing profile',NEED,ABSENT);
  await db.exec("UPDATE public.app_profiles SET kind='REQUESTER'");
  await compare(db,'wrong profile kind');
 }finally{await db.close();}
});

test('batch current gates use exact response revision, historical withdrawal, account identity, opt-in and immutable publication clock',async()=>{
 const db=await fixture();
 try{
  const current=async()=>{const r=await db.query(`SELECT dispatch_current FROM private.worker_need_fit_batch_v1($1,NULL)`,[NEED]);return r.rows[0]?.dispatch_current;};
  assert.equal(await current(),true);
  await db.exec(`INSERT INTO public.opportunity_deliveries(worker_account_id,need_id,need_revision) VALUES('${WORKER}','${NEED}',2)`);
  assert.equal(await current(),true,'another revision delivery is not this-revision suppression');
  await db.exec('UPDATE public.opportunity_deliveries SET need_revision=1');
  assert.equal(await current(),false);await db.exec('DELETE FROM public.opportunity_deliveries');
  await db.exec(`INSERT INTO public.marketplace_responses VALUES('${ABSENT}','${NEED}','${WORKER}','SUBMITTED',now(),2,'OFFER')`);
  assert.equal(await current(),true);await db.exec('UPDATE public.marketplace_responses SET submitted_against_need_revision=1');
  assert.equal(await current(),false);await db.exec("UPDATE public.marketplace_responses SET status='WITHDRAWN',submitted_against_need_revision=0");
  assert.equal(await current(),false);await db.exec('DELETE FROM public.marketplace_responses');
  await db.exec(`INSERT INTO public.worker_match_preferences(worker_profile_id,proactive_notifications) VALUES('${PROFILE}',false)`);
  assert.equal(await current(),false);await db.exec('UPDATE public.worker_match_preferences SET proactive_notifications=true');
  assert.equal(await current(),true);await db.exec("UPDATE public.app_profiles SET worker_dispatch_eligible_since='2026-12-11 12:00:00+00'");
  assert.equal(await current(),false,'same timestamp is not prior publication eligibility');
  await db.exec('UPDATE public.app_profiles SET worker_dispatch_eligible_since=NULL');assert.equal(await current(),false);
 }finally{await db.close();}
});
