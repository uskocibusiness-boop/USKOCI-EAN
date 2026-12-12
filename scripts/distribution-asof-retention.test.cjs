'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {fixture,read,id,A,B,PROFILE,NEED}=require('./distribution-asof-sources.fixture.cjs');

async function setup(){
 const db=await fixture();
 try{
  await db.exec(`CREATE TABLE private.retention_holds(account_id uuid,active boolean);
   CREATE TABLE private.dispatch_publications_v1(need_id uuid PRIMARY KEY,requester_account_id uuid NOT NULL,
    captured_revision integer NOT NULL,published_at timestamptz NOT NULL,captured_at timestamptz NOT NULL,
    audience_completed_at timestamptz,distribution_completed_at timestamptz,stopped_at timestamptz,
    member_count integer NOT NULL DEFAULT 0);
   CREATE TABLE private.dispatch_publication_members_v1(need_id uuid NOT NULL REFERENCES private.dispatch_publications_v1 ON DELETE CASCADE,
    worker_account_id uuid NOT NULL,worker_profile_id uuid NOT NULL,captured_revision integer NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT statement_timestamp(),delivery_checked_at timestamptz,
    delivery_outcome text,delivery_reason_codes text[] NOT NULL DEFAULT '{}');
   CREATE TABLE private.closure_executions_v5(account_id uuid,generation uuid,state text,
    PRIMARY KEY(account_id,generation));
   CREATE FUNCTION private.closure_erasure_assert_current_v5(e private.closure_executions_v5) RETURNS void
    LANGUAGE plpgsql AS $$BEGIN IF e.state<>'EXECUTING' THEN RAISE EXCEPTION 'CLOSURE_GENERATION_STALE';END IF;END$$;`);
  await db.exec(read('asof-retention.sql'));
  return db;
 }catch(error){await db.close();throw error;}
}
const count=(db)=>db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1').then(r=>r.rows[0].n);

test('bounded GC preserves pending snapshots, held history and latest source facts',async()=>{
 const db=await setup();
 try{
  await db.exec("UPDATE public.app_profiles SET radius_km=40");
  assert.equal(await count(db),15);
  await db.query(`INSERT INTO private.dispatch_publications_v1(need_id,requester_account_id,captured_revision,published_at,captured_at)
   VALUES($1,$2,1,now(),now())`,[NEED,B]);
  assert.deepEqual((await db.query('SELECT private.dispatch_match_fact_gc_v1(10) result')).rows[0].result,
   {status:'PENDING_AUDIENCE',deleted:0});
  await db.query('UPDATE private.dispatch_publications_v1 SET audience_completed_at=now() WHERE need_id=$1',[NEED]);
  await db.query('INSERT INTO private.retention_holds VALUES($1,true)',[A]);
  assert.deepEqual((await db.query('SELECT private.dispatch_match_fact_gc_v1(10) result')).rows[0].result,
   {status:'PRUNED',deleted:0});
  await db.query('UPDATE private.retention_holds SET active=false WHERE account_id=$1',[A]);
  assert.deepEqual((await db.query('SELECT private.dispatch_match_fact_gc_v1(1) result')).rows[0].result,
   {status:'PRUNED',deleted:1});
  assert.equal(await count(db),14);
  assert.equal((await db.query("SELECT payload->>'radius_km' radius FROM private.dispatch_match_facts_v1 WHERE source_kind=1")).rows[0].radius,'40');
  await assert.rejects(db.query('SELECT private.dispatch_match_fact_gc_v1(501)'),/DISPATCH_GC_LIMIT_INVALID/);
 }finally{await db.close();}
});

test('export gives only owned facts, requester aggregate and worker membership',async()=>{
 const db=await setup();
 try{
  await db.query(`INSERT INTO private.dispatch_publications_v1(need_id,requester_account_id,captured_revision,published_at,captured_at,member_count)
   VALUES($1,$2,1,now(),now(),1)`,[NEED,A]);
  await db.query(`INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id,captured_revision)
   VALUES($1,$2,$3,1)`,[NEED,B,PROFILE]);
  const own=(await db.query('SELECT private.dispatch_personal_export_v1($1) value',[A])).rows[0].value;
  const peer=(await db.query('SELECT private.dispatch_personal_export_v1($1) value',[B])).rows[0].value;
  assert.equal(own.matchingFacts.length,14);assert.equal(own.ownPublications.length,1);
  assert.deepEqual(own.ownMemberships,[]);
  assert.deepEqual(peer.matchingFacts,[],'peer relation is not peer-owned export');
  assert.deepEqual(peer.ownPublications,[]);
  assert.equal(peer.ownMemberships.length,1);
  assert.ok(!JSON.stringify(own.ownPublications).includes(B));
 }finally{await db.close();}
});

test('erasure refuses pending audience and hold, then removes owner and peer copies',async()=>{
 const db=await setup();
 try{
  const generation=id(99);
  await db.query('INSERT INTO private.closure_executions_v5 VALUES($1,$2,$3)',[B,generation,'EXECUTING']);
  await db.query(`INSERT INTO private.dispatch_publications_v1(need_id,requester_account_id,captured_revision,published_at,captured_at)
   VALUES($1,$2,1,now(),now())`,[NEED,A]);
  await db.query('INSERT INTO private.dispatch_publication_members_v1(need_id,worker_account_id,worker_profile_id,captured_revision) VALUES($1,$2,$3,1)',[NEED,B,PROFILE]);
  await assert.rejects(db.query('SELECT private.dispatch_personal_erasure_v1($1,$2)',[B,generation]),/ERASURE_PRODUCER_UNSETTLED/);
  await db.query('UPDATE private.dispatch_publications_v1 SET audience_completed_at=now() WHERE need_id=$1',[NEED]);
  await db.query('INSERT INTO private.retention_holds VALUES($1,true)',[B]);
  await assert.rejects(db.query('SELECT private.dispatch_personal_erasure_v1($1,$2)',[B,generation]),/ERASURE_HOLD_ACTIVE/);
  await db.query('UPDATE private.retention_holds SET active=false WHERE account_id=$1',[B]);
  const erased=(await db.query('SELECT private.dispatch_personal_erasure_v1($1,$2) value',[B,generation])).rows[0].value;
  assert.deepEqual(erased,{facts:1,publications:0,memberships:1});
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_publications_v1')).rows[0].n,1);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_match_facts_v1 WHERE peer_account_id=$1',[B])).rows[0].n,0);
 }finally{await db.close();}
});

test('requester erasure removes its publication and linked membership, and can be repeated',async()=>{
 const db=await setup();
 try{
  const generation=id(100);
  await db.query('INSERT INTO private.closure_executions_v5 VALUES($1,$2,$3)',[B,generation,'EXECUTING']);
  await db.query(`INSERT INTO private.dispatch_publications_v1
   (need_id,requester_account_id,captured_revision,published_at,captured_at,audience_completed_at)
   VALUES($1,$2,1,now(),now(),now())`,[NEED,B]);
  await db.query(`INSERT INTO private.dispatch_publication_members_v1
   (need_id,worker_account_id,worker_profile_id,captured_revision) VALUES($1,$2,$3,1)`,[NEED,A,PROFILE]);
  const first=(await db.query('SELECT private.dispatch_personal_erasure_v1($1,$2) value',[B,generation])).rows[0].value;
  assert.equal(first.publications,1);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_publication_members_v1')).rows[0].n,0);
  assert.equal((await db.query('SELECT count(*)::int n FROM private.dispatch_publications_v1')).rows[0].n,0);
  const repeated=(await db.query('SELECT private.dispatch_personal_erasure_v1($1,$2) value',[B,generation])).rows[0].value;
  assert.deepEqual(repeated,{facts:0,publications:0,memberships:0});
 }finally{await db.close();}
});
