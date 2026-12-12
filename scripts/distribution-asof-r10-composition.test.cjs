'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {fixture,id,A,B,NEED}=require('./distribution-asof-sources.fixture.cjs');
const base=path.join(__dirname,'lab/distribution-integral-20261211');
const read=name=>fs.readFileSync(path.join(base,name),'utf8');

async function setup(){
 const db=await fixture({seed:false});
 try{
  await db.exec(`CREATE TABLE public.agreements(id uuid,requester_account_id uuid,worker_account_id uuid);
   CREATE TABLE private.retention_holds(account_id uuid,active boolean);
   CREATE TABLE private.dispatch_publications_v1(need_id uuid PRIMARY KEY,requester_account_id uuid NOT NULL,
    audience_completed_at timestamptz,stopped_at timestamptz);
   CREATE TABLE private.dispatch_publication_members_v1(need_id uuid NOT NULL REFERENCES private.dispatch_publications_v1 ON DELETE CASCADE,
    worker_account_id uuid NOT NULL);
  `);
  await db.exec(read('r10-redaction-forward.sql'));
  return db;
 }catch(error){await db.close();throw error;}
}

test('R10 owns M02 relation scopes and deletes personal rows only after original audience settles',async()=>{
 const db=await setup();
 try{
  const relations=(await db.query('select private.closure_redaction_relations_v5() relations')).rows[0].relations;
  for(const name of ['private.dispatch_match_facts_v1','private.dispatch_publications_v1','private.dispatch_publication_members_v1'])
   assert.ok(relations.includes(name),name);
  const scopes=await db.query(`select private.closure_redaction_scope_v5('private.dispatch_match_facts_v1') facts,
   private.closure_redaction_scope_v5('private.dispatch_publications_v1') publications,
   private.closure_redaction_scope_v5('private.dispatch_publication_members_v1') memberships`);
  assert.equal(scopes.rows[0].facts,'t.owner_account_id=$1 or t.peer_account_id=$1');
  assert.equal(scopes.rows[0].publications,'t.requester_account_id=$1');
  assert.equal(scopes.rows[0].memberships,'t.worker_account_id=$1');
  await db.query('INSERT INTO private.dispatch_publications_v1(need_id,requester_account_id) VALUES($1,$2)',[NEED,B]);
  await assert.rejects(db.query(`select private.closure_redaction_patch_v5('private.dispatch_match_facts_v1',
   jsonb_build_object('owner_account_id',$1::uuid),$1::uuid,$2::uuid)`,[A,id(99)]),/ERASURE_PRODUCER_UNSETTLED/);
  await db.query('UPDATE private.dispatch_publications_v1 SET audience_completed_at=now() WHERE need_id=$1',[NEED]);
  const patch=(await db.query(`select private.closure_redaction_patch_v5('private.dispatch_match_facts_v1',
   jsonb_build_object('owner_account_id',$1::uuid),$1::uuid,$2::uuid) value`,[A,id(99)])).rows[0].value;
  assert.deepEqual(patch,{operation:'DELETE',patch:{}});
  await db.query('INSERT INTO private.retention_holds VALUES($1,true)',[A]);
  const held=(await db.query(`select private.closure_redaction_patch_v5('private.dispatch_match_facts_v1',
   jsonb_build_object('owner_account_id',$1::uuid),$1::uuid,$2::uuid) value`,[A,id(99)])).rows[0].value;
  assert.equal(held,null);
 }finally{await db.close();}
});

test('R10 publication erasure preserves a member with a concrete active hold',async()=>{
 const db=await setup();
 try{
  await db.query('INSERT INTO private.dispatch_publications_v1(need_id,requester_account_id,audience_completed_at) VALUES($1,$2,now())',[NEED,B]);
  await db.query('INSERT INTO private.dispatch_publication_members_v1 VALUES($1,$2)',[NEED,A]);
  await db.query('INSERT INTO private.retention_holds VALUES($1,true)',[A]);
  const held=(await db.query(`select private.closure_redaction_patch_v5('private.dispatch_publications_v1',
   jsonb_build_object('need_id',$1::uuid,'requester_account_id',$2::uuid),$2::uuid,$3::uuid) value`,[NEED,B,id(99)])).rows[0].value;
  assert.equal(held,null);
  await db.query('UPDATE private.retention_holds SET active=false WHERE account_id=$1',[A]);
  const released=(await db.query(`select private.closure_redaction_patch_v5('private.dispatch_publications_v1',
   jsonb_build_object('need_id',$1::uuid,'requester_account_id',$2::uuid),$2::uuid,$3::uuid) value`,[NEED,B,id(99)])).rows[0].value;
  assert.deepEqual(released,{operation:'DELETE',patch:{}});
 }finally{await db.close();}
});

test('R10 export catalog, snapshot and policy version cover the same three M02 datasets',()=>{
 const catalog=read('r10-forward.sql'),snapshot=catalog;
 for(const key of ['dispatchMatchingFacts','dispatchOwnPublications','dispatchOwnMemberships']){
  assert.ok(catalog.includes(`"key":"${key}"`),key+' catalog');
  assert.ok(snapshot.includes(`select '${key}'`),key+' snapshot');
 }
 assert.equal((catalog.match(/OWN_ACCOUNT_V5_20/g)||[]).length,2);
 assert.ok(catalog.includes('pg_advisory_xact_lock(hashtextextended(\'uskoci:dispatch-fact-gc:v1\',0))'));
});
