'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {fixture,NEED,id}=require('./distribution-asof-context.fixture.cjs');

test('full shared geography/time input context compiles against real source types and preserves current output',async()=>{
 const db=await fixture({publication:false});
 try{
  const pairs=(await db.query(`SELECT p.id,
   to_jsonb(private.worker_need_geo_before_m02(n,p)) geo_before,to_jsonb(private.worker_need_geo_area_v1(n,p)) geo_after,
   private.worker_need_time_tier_before_m02(n.id,p.id) time_before,private.worker_need_time_tier_v1(n.id,p.id) time_after,
   private.worker_need_fit_before_m02(n.id,p.id,false) fit_before,private.worker_need_fit_v1(n.id,p.id,false) fit_after
   FROM public.needs n CROSS JOIN public.app_profiles p WHERE n.id=$1`,[NEED])).rows;
  assert.equal(pairs.length,3);for(const p of pairs){assert.deepEqual(p.geo_after,p.geo_before);assert.equal(p.time_after,p.time_before);assert.deepEqual(p.fit_after,p.fit_before);}
  for(const kind of ['FIXED_WINDOW','FLEXIBLE','TODAY_FLEXIBLE','TOMORROW_FLEXIBLE','WEEK_FLEXIBLE','REMOTE_ANYTIME','UNKNOWN']){
   for(const interval of ['open','partial','covered','instant','expired']){
    await db.query(`UPDATE public.needs SET schedule_kind=$1,starts_at=statement_timestamp()+interval '1 hour',
     ends_at=CASE $2 WHEN 'instant' THEN NULL WHEN 'expired' THEN statement_timestamp()-interval '1 minute' ELSE statement_timestamp()+interval '3 hours' END`,[kind,interval]);
    await db.exec('DELETE FROM private.worker_calendar_events');
    if(['partial','covered'].includes(interval))await db.query(`INSERT INTO private.worker_calendar_events(id,worker_profile_id,worker_account_id,agreement_id,state,starts_at,ends_at)
     SELECT $1,p.id,p.account_id,$2,'BLOCKING',n.starts_at,CASE $3 WHEN 'covered' THEN n.ends_at ELSE n.starts_at+interval '30 minutes' END
     FROM public.app_profiles p CROSS JOIN public.needs n WHERE p.id=$4 AND n.id=$5`,[id(900),id(901),interval,id(11),NEED]);
    const pair=(await db.query('SELECT private.worker_need_time_tier_before_m02($1,$2) before,private.worker_need_time_tier_v1($1,$2) after',[NEED,id(11)])).rows[0];
    assert.equal(pair.after,pair.before,kind+'/'+interval);
   }
  }
 }finally{await db.close();}
});

test('one lightweight publication captures no members and the background uses frozen actual provenance/area/calendar/consent facts',async()=>{
 const db=await fixture();
 try{
  assert.equal((await db.query('SELECT private.capture_dispatch_publication_v1($1) created',[NEED])).rows[0].created,true);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_publication_members_v1')).rows[0].n,0);
  const original=(await db.query('SELECT pid,uid,fit,dispatch_original FROM private.worker_need_fit_asof_batch_v1($1,$2) ORDER BY pid',[NEED,[id(11),id(21),id(31)]])).rows;
  assert.deepEqual(original.map(r=>r.dispatch_original),[true,true,false]);
  for(const p of original){const current=(await db.query('SELECT private.worker_need_fit_v1($1,$2,false) fit',[NEED,p.pid])).rows[0].fit;assert.deepEqual(p.fit,current);}
  await db.query("UPDATE private.taxonomy_confirmed_worker_modes_v1 SET active=false WHERE worker_account_id=$1",[id(10)]);
  await db.query('UPDATE public.worker_match_preferences SET proactive_notifications=false WHERE worker_account_id=$1',[id(20)]);
  await db.query("UPDATE private.worker_ai_reviews SET envelope='{\"profile\":{\"workAreas\":[{\"kind\":\"CITY\",\"sourceRef\":\"osm:relation:999\"}]}}' WHERE account_id=$1",[id(10)]);
  assert.deepEqual((await db.query('SELECT pid,uid,fit,dispatch_original FROM private.worker_need_fit_asof_batch_v1($1,$2) ORDER BY pid',[NEED,[id(11),id(21),id(31)]])).rows,original);
  assert.equal((await db.query('SELECT (private.worker_need_fit_v1($1,$2,false)->>\'matches\')::boolean ok',[NEED,id(11)])).rows[0].ok,false);
  const first=(await db.query('SELECT private.prepare_dispatch_audience_chunk_v1($1,1) value',[NEED])).rows[0].value;
  assert.deepEqual(first,{scanned:1,added:1,more:true});
  const second=(await db.query('SELECT private.prepare_dispatch_audience_chunk_v1($1,1) value',[NEED])).rows[0].value;
  assert.deepEqual(second,{scanned:1,added:1,more:true});
  const third=(await db.query('SELECT private.prepare_dispatch_audience_chunk_v1($1,1) value',[NEED])).rows[0].value;
  assert.deepEqual(third,{scanned:1,added:0,more:false});
  const state=(await db.query('SELECT member_count::int members,scanned_profiles::int scanned,task_inputs IS NULL pruned,audience_completed_at IS NOT NULL complete FROM private.dispatch_publications_v1')).rows[0];
  assert.deepEqual(state,{members:2,scanned:3,pruned:true,complete:true});
  assert.deepEqual((await db.query('SELECT private.prepare_dispatch_audience_chunk_v1($1,1) value',[NEED])).rows[0].value,{scanned:0,added:0,more:false});
  assert.equal((await db.query('SELECT private.capture_dispatch_publication_v1($1) created',[NEED])).rows[0].created,false);
 }finally{await db.close();}
});
