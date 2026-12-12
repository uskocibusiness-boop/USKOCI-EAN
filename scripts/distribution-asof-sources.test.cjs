'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {fixture,publish,rows,inventory,id,A,B,PROFILE,REVIEW,NEED}=require('./distribution-asof-sources.fixture.cjs');

test('all 14 actual source triggers journal minimal matching inputs and skip unrelated writes',async()=>{
 const db=await fixture();
 try{
  const all=(await db.query('SELECT source_kind,payload,owner_account_id,peer_account_id,worker_profile_id,need_id FROM private.dispatch_match_facts_v1 ORDER BY source_kind')).rows;
  assert.equal(all.length,14);assert.deepEqual(all.map(r=>r.source_kind),Array.from({length:14},(_,i)=>i+1));
  assert.ok(all.every(r=>r.owner_account_id===A));assert.equal(all[11].peer_account_id,B);
  assert.equal(all[0].worker_profile_id,PROFILE);assert.equal(all[12].need_id,NEED);
  assert.ok(!JSON.stringify(all).includes('NEVER_STORE_THIS'));
  assert.deepEqual(all[3].payload.envelope.profile.workAreas,[{kind:'CITY',sourceRef:'osm:relation:123',latitude:null,longitude:null,radiusKm:null}]);
  assert.deepEqual(Object.keys(all[6].payload.result.items[0]).sort(),['categoryId','handoff','mode']);
  for(const s of inventory)await db.exec(`UPDATE ${s.relation} SET unrelated_document='{"secret":"changed"}'`);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1')).rows[0].n,14);
  const acl=(await db.query(`SELECT bool_and(NOT has_table_privilege(r,'private.dispatch_match_facts_v1','SELECT,INSERT,UPDATE,DELETE')) denied
   FROM unnest(ARRAY['anon','authenticated','service_role']) r`)).rows[0];assert.equal(acl.denied,true);
  assert.equal((await db.query("SELECT relrowsecurity enabled FROM pg_class WHERE oid='private.dispatch_match_facts_v1'::regclass")).rows[0].enabled,true);
 }finally{await db.close();}
});

test('publication reads original versions for every mutable source after later service, territory, consent and suppression changes',async()=>{
 const db=await fixture();
 try{
  await publish(db,'before');const before=[];for(let i=1;i<=14;i++)before.push(await rows(db,i,'before',[A]));
  const updates=["profile_status='DRAFT'","proactive_notifications=false","receipt=jsonb_set(receipt,'{saved}','false')",
   "envelope=jsonb_set(envelope,'{profile,workAreas}','[{\"kind\":\"COUNTRY\"}]')","active=false","excluded=true",
   "result=jsonb_set(result,'{status}','\"REJECTED\"')","bound_at='2026-12-03'","modes=ARRAY['REMOTE']",
   "state='RELEASED'","lineage='REAL_USER'","active=false","status='WITHDRAWN'","need_revision=2"];
  for(let i=0;i<14;i++)await db.exec(`UPDATE ${inventory[i].relation} SET ${updates[i]}`);
  await publish(db,'after');
  for(let i=1;i<=14;i++){
   assert.deepEqual(await rows(db,i,'before',[A]),before[i-1],'original source '+i);
   assert.notDeepEqual(await rows(db,i,'after',[A]),before[i-1],'current source '+i);
  }
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1')).rows[0].n,28);
 }finally{await db.close();}
});

test('source deletes create tombstones while original publication facts remain reconstructible',async()=>{
 const db=await fixture();
 try{
  await publish(db,'before');
  for(const s of inventory)await db.exec(`DELETE FROM ${s.relation}`);
  await publish(db,'after');
  for(let i=1;i<=14;i++){assert.equal((await rows(db,i,'before',[A])).length,1);assert.deepEqual(await rows(db,i,'after',[A]),[]);}
  const facts=(await db.query('SELECT count(*) FILTER(WHERE deleted)::int removed,count(*) FILTER(WHERE payload IS NULL)::int empty FROM private.dispatch_match_facts_v1')).rows[0];
  assert.deepEqual(facts,{removed:14,empty:14});
 }finally{await db.close();}
});

test('historical owner/key/Need changes cannot resurrect another owner\'s stale source row',async()=>{
 const db=await fixture();
 try{
  await publish(db,'before');
  await db.query('UPDATE private.worker_ai_reviews SET account_id=$1',[B]);
  await db.query('UPDATE public.app_profiles SET id=$1',[id(100)]);
  await db.query('UPDATE public.marketplace_responses SET need_id=$1',[id(101)]);
  await publish(db,'after');
  assert.equal((await rows(db,4,'before',[A]))[0].account_id,A);assert.deepEqual(await rows(db,4,'before',[B]),[]);
  assert.deepEqual(await rows(db,4,'after',[A]),[]);assert.equal((await rows(db,4,'after',[B]))[0].account_id,B);
  assert.equal((await rows(db,1,'before',[A]))[0].id,PROFILE);assert.equal((await rows(db,1,'after',[A]))[0].id,id(100));
  assert.equal((await rows(db,13,'before',[A],NEED)).length,1);assert.deepEqual(await rows(db,13,'after',[A],NEED),[]);
  assert.equal((await rows(db,13,'after',[A],id(101))).length,1);
  assert.deepEqual(await rows(db,4,'after',[]),[]);
 }finally{await db.close();}
});

test('recursive AFTER writers journal the current final row, and aborted changes leave no factual version',async()=>{
 const db=await fixture();
 try{
  await db.exec(`CREATE FUNCTION private.fixture_recursive_profile() RETURNS trigger LANGUAGE plpgsql AS $$BEGIN
   IF NEW.radius_km=40 THEN UPDATE public.app_profiles SET radius_km=50 WHERE id=NEW.id; END IF;RETURN NEW;END$$;
   CREATE TRIGGER aa_fixture_recursive_profile AFTER UPDATE ON public.app_profiles FOR EACH ROW EXECUTE FUNCTION private.fixture_recursive_profile();
   UPDATE public.app_profiles SET radius_km=40;`);
  await publish(db,'after');assert.equal((await rows(db,1,'after',[A]))[0].radius_km,50);
  const count=(await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1')).rows[0].n;
  await db.exec("BEGIN;SAVEPOINT declined;UPDATE public.app_profiles SET radius_km=60;ROLLBACK TO declined;COMMIT;BEGIN;DELETE FROM private.worker_ai_reviews;ROLLBACK;");
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1')).rows[0].n,count);
  await publish(db,'retry');assert.equal((await rows(db,4,'retry',[A]))[0].id,REVIEW);
 }finally{await db.close();}
});

test('R10-certified source redaction cannot append personal history after journal erasure',async()=>{
 const db=await fixture();
 try{
  const before=(await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1')).rows[0].n;
  await db.exec("SELECT set_config('uskoci.fixture_closure_certificate','allowed',false)");
  await db.exec("UPDATE public.app_profiles SET profile_status='CLOSED'");
  await db.exec('DELETE FROM private.account_blocks');
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1')).rows[0].n,before);
 }finally{await db.close();}
});
