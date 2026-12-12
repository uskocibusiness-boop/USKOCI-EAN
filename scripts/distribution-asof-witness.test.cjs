'use strict';
// PostgreSQL-native MVCC primitives in PGlite. This is a factual-witness proof,
// not yet an installed journal, a full matcher proof, or two-session native SQL.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {PGlite}=require('@electric-sql/pglite');
const fs=require('node:fs');
const path=require('node:path');
async function fixture(){
 const db=new PGlite();
 await db.exec(`CREATE SEQUENCE fact_order CACHE 1;
 CREATE TABLE facts(entity text NOT NULL,key text NOT NULL,seq bigint PRIMARY KEY DEFAULT nextval('fact_order'),
  writer xid8 NOT NULL DEFAULT pg_current_xact_id(),payload jsonb,tombstone boolean NOT NULL DEFAULT false);
 CREATE INDEX facts_key_order ON facts(entity,key,seq DESC);
 CREATE TABLE publications(id text PRIMARY KEY,barrier bigint NOT NULL DEFAULT nextval('fact_order'),
  snapshot pg_snapshot NOT NULL DEFAULT pg_current_snapshot(),writer xid8 NOT NULL DEFAULT pg_current_xact_id());
 CREATE FUNCTION asof_publication(p text) RETURNS TABLE(entity text,key text,payload jsonb)
 LANGUAGE sql STABLE AS $$
  WITH selected AS(SELECT DISTINCT ON(f.entity,f.key) f.entity,f.key,f.payload,f.tombstone
   FROM facts f CROSS JOIN publications p WHERE p.id=$1 AND f.seq<p.barrier
    AND (f.writer=p.writer OR pg_visible_in_snapshot(f.writer,p.snapshot)) ORDER BY f.entity,f.key,f.seq DESC)
  SELECT entity,key,payload FROM selected WHERE NOT tombstone $$;`);
 return db;
}
const values=async(db,p)=>(await db.query('SELECT entity,key,payload FROM asof_publication($1) ORDER BY entity,key',[p])).rows;

test('publication witness keeps original service/area/opt-in/calendar/block/lineage versions after later commits',async()=>{
 const db=await fixture();
 try{
  await db.exec(`INSERT INTO facts(entity,key,payload) VALUES
   ('services','A','{"active":true}'),('services','B','{"active":false}'),
   ('areas','A','{"sourceRef":"osm:relation:10"}'),('optIn','A','true'),
   ('calendar','A','[]'),('block','requester:A','false'),('lineage','A','"REAL_USER"');`);
  await db.exec("INSERT INTO publications(id) VALUES('original')");
  const original=await values(db,'original');
  await db.exec(`INSERT INTO facts(entity,key,payload) VALUES
   ('services','A','{"active":false}'),('services','B','{"active":true}'),
   ('areas','A','{"sourceRef":"osm:relation:20"}'),('optIn','A','false'),
   ('calendar','A','["blocking"]'),('block','requester:A','true'),('lineage','A','"DEV_ACCEPTANCE_QA"');
   INSERT INTO publications(id) VALUES('later');`);
  assert.deepEqual(await values(db,'original'),original);
  assert.equal((await values(db,'original')).find(v=>v.entity==='services'&&v.key==='B').payload.active,false);
  assert.equal((await values(db,'later')).find(v=>v.entity==='services'&&v.key==='B').payload.active,true);
  assert.notDeepEqual(await values(db,'later'),original);
 }finally{await db.close();}
});

test('same-transaction publication includes earlier own facts and excludes later own commands with the sequence barrier',async()=>{
 const db=await fixture();
 try{
  await db.exec(`BEGIN;
   INSERT INTO facts(entity,key,payload) VALUES('services','A','{"active":false}');
   INSERT INTO publications(id) VALUES('inside');
   INSERT INTO facts(entity,key,payload) VALUES('services','A','{"active":true}');
   COMMIT;`);
  assert.deepEqual(await values(db,'inside'),[{entity:'services',key:'A',payload:{active:false}}]);
  await db.exec("INSERT INTO publications(id) VALUES('after')");
  assert.deepEqual(await values(db,'after'),[{entity:'services',key:'A',payload:{active:true}}]);
 }finally{await db.close();}
});

test('row deletion tombstones and transaction/savepoint rollback preserve the factual preimage without commit-status guessing',async()=>{
 const db=await fixture();
 try{
  await db.exec("INSERT INTO facts(entity,key,payload) VALUES('services','A','true');INSERT INTO publications(id) VALUES('before');");
  await db.exec(`BEGIN;SAVEPOINT rejected;
   INSERT INTO facts(entity,key,payload) VALUES('services','A','false');ROLLBACK TO rejected;COMMIT;
   BEGIN;INSERT INTO facts(entity,key,payload) VALUES('services','A','false');ROLLBACK;`);
  assert.equal((await db.query('SELECT count(*)::int n FROM facts')).rows[0].n,1);
  await db.exec("INSERT INTO facts(entity,key,tombstone) VALUES('services','A',true);INSERT INTO publications(id) VALUES('after');");
  assert.deepEqual(await values(db,'before'),[{entity:'services',key:'A',payload:true}]);
  assert.deepEqual(await values(db,'after'),[]);
 }finally{await db.close();}
});

test('an explicit in-progress xid is excluded even when its sequence was allocated before publication',async()=>{
 const db=await fixture();
 try{
  await db.exec("INSERT INTO facts(entity,key,payload) VALUES('services','A','false')");
  await db.exec("INSERT INTO facts(entity,key,payload) VALUES('services','A','true')");
  const late=(await db.query("SELECT writer::text xid FROM facts ORDER BY seq DESC LIMIT 1")).rows[0].xid;
  // This models the documented concurrent transaction visibility boundary.
  // Actual two-session commit ordering must still be qualified on native LAB.
  await db.query(`INSERT INTO publications(id,snapshot) VALUES('modeled_concurrent',
   ($1||':'||(($1::numeric)+1)::text||':'||$1)::pg_snapshot)`,[late]);
  assert.deepEqual(await values(db,'modeled_concurrent'),[{entity:'services',key:'A',payload:false}]);
  const counterexample=(await db.query(`SELECT payload FROM facts f CROSS JOIN publications p
   WHERE p.id='modeled_concurrent' AND f.seq<p.barrier ORDER BY f.seq DESC LIMIT 1`)).rows[0].payload;
  assert.equal(counterexample,true,'sequence or first-activation time alone would admit the late commit');
 }finally{await db.close();}
});

test('native two-session probe source is isolated and rejects a sequential writer-before-publication negative control',async()=>{
 const db=new PGlite();
 const read=name=>fs.readFileSync(path.join(__dirname,'lab/distribution-integral-20261211/concurrency-proof',name),'utf8');
 try{
  await db.exec(`CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;
   CREATE SCHEMA uskoci_lab;CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
   INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');`);
  await db.exec(read('setup.sql'));
  await db.exec(read('session-writer.sql').replace('SELECT pg_sleep(15);','SELECT pg_sleep(0);'));
  await db.exec("INSERT INTO uskoci_m02_concurrency_probe.publication(id) VALUES('publication')");
  await assert.rejects(db.exec(read('readback.sql')),/M02_REAL_CONCURRENT_VISIBILITY_FAILED/);
  await db.exec('ROLLBACK');
  await db.exec(read('cleanup.sql'));
  assert.equal((await db.query("SELECT to_regnamespace('uskoci_m02_concurrency_probe') IS NULL gone")).rows[0].gone,true);
 }finally{await db.close();}
});
