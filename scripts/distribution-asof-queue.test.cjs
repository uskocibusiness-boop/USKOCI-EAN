'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {fixture,publish,wave,NEED,OWNER,id}=require('./distribution-asof-queue.fixture.cjs');
const {inventory}=require('./distribution-asof-sources.fixture.cjs');

test('publish only enqueues a witness; background membership/check/delivery is atomic and retries cannot duplicate notifications',async()=>{
 const db=await fixture();
 try{
  await publish(db);
  const initial=(await db.query(`SELECT (SELECT count(*)::int FROM private.dispatch_publications_v1) witnesses,
   (SELECT count(*)::int FROM private.dispatch_schedule) queues,(SELECT count(*)::int FROM private.dispatch_publication_members_v1) members,
   (SELECT count(*)::int FROM public.opportunity_deliveries) deliveries,(SELECT count(*)::int FROM private.fixture_events) events`)).rows[0];
  assert.deepEqual(initial,{witnesses:1,queues:1,members:0,deliveries:0,events:0});
  await db.exec('UPDATE private.fixture_transport SET fail=true');await assert.rejects(wave(db),/FIXTURE_TRANSPORT_FAILED/);
  const rolled=(await db.query(`SELECT cursor_profile_id IS NULL cursor_empty,member_count::int members,task_inputs IS NOT NULL inputs,
   (SELECT count(*)::int FROM private.dispatch_publication_members_v1) durable_members,(SELECT count(*)::int FROM public.opportunity_deliveries) deliveries FROM private.dispatch_publications_v1`)).rows[0];
  assert.deepEqual(rolled,{cursor_empty:true,members:0,inputs:true,durable_members:0,deliveries:0});
  await db.exec('UPDATE private.fixture_transport SET fail=false');const result=await wave(db);
  assert.equal(result.status,'COMPLETE');assert.equal(result.inserted,2);assert.equal(result.audienceScan.more,false);
  const replay=await wave(db);assert.equal(replay.inserted,0);assert.equal(replay.status,'COMPLETE');
  assert.equal((await db.query('SELECT count(*)::int n FROM private.fixture_events')).rows[0].n,2);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_publication_members_v1 WHERE delivery_checked_at IS NOT NULL')).rows[0].n,2);
  const outcomes=(await db.query('SELECT delivery_outcome,delivery_id IS NOT NULL has_delivery FROM private.dispatch_publication_members_v1 ORDER BY worker_profile_id')).rows;
  assert.deepEqual(outcomes,[{delivery_outcome:'DELIVERED',has_delivery:true},{delivery_outcome:'DELIVERED',has_delivery:true}]);
  await db.exec('DELETE FROM private.dispatch_schedule');await db.query('SELECT private.enqueue_dispatch($1)',[NEED]);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_schedule')).rows[0].n,0);
 }finally{await db.close();}
});

test('an empty original-membership technical chunk continues to later profiles without waves, ranking or a recipient ceiling',async()=>{
 const db=await fixture();
 try{
  // Add one complete later-sorting worker by copying only this synthetic
  // fixture's proven provenance rows, then make the early profiles inactive.
  await db.query('INSERT INTO public.app_accounts VALUES($1)',[id(1000)]);
  for(const s of inventory){
   if(![1,2,3,4,5,6,7,8,9,11].includes(inventory.indexOf(s)+1))continue;
   const source=(await db.query(`SELECT to_jsonb(t) value FROM ${s.relation} t WHERE ${s.export_owner}=$1`,[id(10)])).rows;
   for(const r of source){let value=JSON.stringify(r.value);for(const [from,to] of [[10,1000],[11,1001],[12,1002],[13,1003]])value=value.replaceAll(id(from),id(to));
    await db.query(`INSERT INTO ${s.relation} SELECT (jsonb_populate_record(NULL::${s.relation},$1::jsonb)).*`,[value]);}
  }
  await db.query("UPDATE public.app_profiles SET profile_status='DRAFT' WHERE account_id=ANY($1::uuid[])",[[id(10),id(20)]]);
  for(let i=100;i<160;i++){
   await db.query('INSERT INTO public.app_accounts VALUES($1)',[id(i+100)]);
   await db.query("INSERT INTO public.app_profiles(id,account_id,kind,profile_status,radius_km,worker_dispatch_eligible_since) VALUES($1,$2,'WORKER','DRAFT',15,statement_timestamp()-interval '1 day')",[id(i),id(i+100)]);
  }
  await publish(db);const first=await wave(db);
  assert.equal(first.inserted,0);assert.equal(first.status,'SENT');assert.deepEqual(first.audienceScan,{scanned:50,added:0,more:true});
  assert.equal((await db.query("SELECT count(*)::int n FROM public.dispatch_rounds WHERE stop_reason='DISTRIBUTION_COMPLETE'")).rows[0].n,0);
  const final=await wave(db);assert.equal(final.status,'COMPLETE');assert.equal(final.inserted,1);
  const audience=(await db.query('SELECT worker_account_id FROM private.dispatch_publication_members_v1 ORDER BY worker_account_id')).rows.map(r=>r.worker_account_id);
  assert.deepEqual(audience,[id(1000)]);
  await db.exec('DELETE FROM private.dispatch_schedule');
  await db.query("UPDATE public.app_profiles SET profile_status='ACTIVE' WHERE account_id=ANY($1::uuid[])",[[id(10),id(20)]]);
  assert.equal((await db.query('SELECT private.worker_need_match_v1($1,$2) relevant',[NEED,id(11)])).rows[0].relevant,true,'older task is now in current ZA MENE relevance');
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_schedule')).rows[0].n,0,'profile writers never enqueue old publications');
  assert.equal((await wave(db)).inserted,0);assert.equal((await db.query('SELECT count(*)::int n FROM private.fixture_events')).rows[0].n,1);
 }finally{await db.close();}
});

test('original membership includes activation during the publish RPC before its witness and excludes changes after its same-transaction barrier',async()=>{
 const db=await fixture();
 try{
  await db.exec('BEGIN');
  await db.query("UPDATE public.app_profiles SET profile_status='DRAFT' WHERE account_id=ANY($1::uuid[])",[[id(10),id(20)]]);
  // The logical RPC begins before activation; published_at retains that time.
  await db.query("UPDATE public.needs SET published_at=statement_timestamp()-interval '1 second' WHERE id=$1",[NEED]);
  await db.query("UPDATE public.app_profiles SET profile_status='ACTIVE',worker_dispatch_eligible_since=clock_timestamp() WHERE account_id=$1",[id(10)]);
  await db.query("UPDATE public.needs SET status='PUBLISHED' WHERE id=$1",[NEED]);
  await db.query("UPDATE public.app_profiles SET profile_status='ACTIVE',worker_dispatch_eligible_since=clock_timestamp() WHERE account_id=$1",[id(20)]);
  await db.exec('COMMIT');
  const boundary=(await db.query(`SELECT p.worker_dispatch_eligible_since>n.published_at later_than_rpc_start,
   p.worker_dispatch_eligible_since<=w.captured_at before_witness FROM public.app_profiles p CROSS JOIN public.needs n
   JOIN private.dispatch_publications_v1 w ON w.need_id=n.id WHERE p.account_id=$1`,[id(10)])).rows[0];
  assert.deepEqual(boundary,{later_than_rpc_start:true,before_witness:true});
  const result=await wave(db);assert.equal(result.inserted,1);
  assert.deepEqual((await db.query('SELECT worker_account_id FROM private.dispatch_publication_members_v1')).rows.map(r=>r.worker_account_id),[id(10)]);
  assert.equal((await db.query('SELECT private.worker_need_match_v1($1,$2) relevant',[NEED,id(21)])).rows[0].relevant,true,'late activation remains discoverable');
 }finally{await db.close();}
});

test('current opt-out/block/calendar rejection is checked once and does not become a later retroactive push',async()=>{
 const db=await fixture();
 try{
  await publish(db);
  await db.query('UPDATE public.worker_match_preferences SET proactive_notifications=false WHERE worker_account_id=$1',[id(10)]);
  await db.query('INSERT INTO private.account_blocks VALUES($1,$2,true)',[OWNER,id(20)]);
  const result=await wave(db);assert.equal(result.status,'COMPLETE');assert.equal(result.inserted,0);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_publication_members_v1')).rows[0].n,2,'both were originally relevant');
  assert.deepEqual((await db.query('SELECT delivery_outcome,delivery_reason_codes FROM private.dispatch_publication_members_v1 ORDER BY worker_profile_id')).rows,
   [{delivery_outcome:'CURRENTLY_REFUSED',delivery_reason_codes:['PROACTIVE_NOTIFICATIONS_PAUSED']},
    {delivery_outcome:'CURRENTLY_REFUSED',delivery_reason_codes:['ACCOUNT_BLOCKED']}]);
  await db.exec('DELETE FROM private.dispatch_schedule');
  await db.query('UPDATE public.worker_match_preferences SET proactive_notifications=true WHERE worker_account_id=$1',[id(10)]);
  await db.exec('DELETE FROM private.account_blocks');
  assert.equal((await wave(db)).inserted,0);assert.equal((await db.query('SELECT count(*)::int n FROM private.fixture_events')).rows[0].n,0);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_schedule')).rows[0].n,0);
 }finally{await db.close();}
});

test('terminal task closure releases pending snapshot payload without delivering or rebuilding an audience',async()=>{
 const db=await fixture();
 try{
  await publish(db);await db.query('UPDATE public.needs SET remaining_search_closed_at=clock_timestamp() WHERE id=$1',[NEED]);
  const state=(await db.query('SELECT stopped_at IS NOT NULL stopped,task_inputs IS NULL pruned,stop_reason FROM private.dispatch_publications_v1')).rows[0];
  assert.deepEqual(state,{stopped:true,pruned:true,stop_reason:'REMAINING_SEARCH_CLOSED'});
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_schedule')).rows[0].n,0);
  assert.equal((await wave(db)).inserted,0);
 }finally{await db.close();}
});
