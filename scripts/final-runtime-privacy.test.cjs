'use strict';
// Runs the actual captured and repaired export-policy validators against the
// current catalog and real policy-table constraints. The projection digest
// seam is a local SHA-256 of that catalog; full hosted projection/inventory
// qualification belongs to native-rollback-probe.sql. No source seal or legal
// acceptance is manufactured by this test.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const dir=path.join(__dirname,'lab/final-runtime-20261211');
const read=name=>fs.readFileSync(path.join(dir,name),'utf8');
const pre=JSON.parse(read('lab-preimage.json'));
const oldValidator=pre.functions.find(f=>f.signature==='private.data_export_policy_binding()').definition;
const [policySeed,policyAssertions]=read('policy-probe.sql').split('-- VALIDATOR_ASSERTIONS: same native policy fixture is consumed by local tests.');
test('all composed producer signatures resolve with the actual digest pg_catalog-only search path',async()=>{
 const db=new PGlite();try{
  await db.exec(`create schema private;create table public.notification_preferences(id uuid);
   create table public.needs(id uuid);create table public.app_profiles(id uuid);
   create table private.group_conversations_v5(id uuid);create table private.group_media_uploads_v5(id uuid);
   create table private.group_messages_v5(id uuid);`);
  const cohort=JSON.parse(read('manifest.json')).cohortFunctions;
  assert.equal(cohort.length,38);
  assert.ok(cohort.some(f=>f.signature==='private.notification_preferences_settings(public.notification_preferences)'));
  for(const f of cohort)await db.exec(`create function ${f.signature} returns void language sql as $$select$$;`);
  await db.exec('set search_path=pg_catalog');
  for(const f of cohort)assert.ok((await db.query('select to_regprocedure($1)::text identity',[f.signature])).rows[0].identity,f.signature);
  assert.equal((await db.query("select to_regprocedure('private.notification_preferences_settings(notification_preferences)')::text identity")).rows[0].identity,null,'the previous unqualified composite is not resolvable by the actual digest');
 }finally{await db.close();}
});
async function fixture(){
 const db=new PGlite();
 try{
  await db.exec(`create schema private;create schema extensions;
   create function extensions.digest(b bytea,alg text) returns bytea language sql as $$select sha256(b)$$;`);
  await db.exec(read('validator-fixture.sql'));
  await db.exec(`create function private.data_export_projection_sha_v5() returns text language sql as $$
   select encode(extensions.digest(convert_to(private.data_export_dataset_catalog()::text,'UTF8'),'sha256'),'hex')$$;`);
  await db.exec(oldValidator);
  await db.exec('begin');await db.exec(policySeed);
  return db;
 }catch(e){await db.close();throw e;}
}
test('complete current export catalog replaces the obsolete 81-item gate and retains policy, privacy, field and lifetime rejection controls',async()=>{
 const db=await fixture();try{
  const current=(await db.query('select private.data_export_dataset_catalog() catalog,private.data_export_policy_binding() binding')).rows[0];
  assert.equal(current.catalog.length,pre.catalogCount+1);
  assert.equal(current.catalog.length,76);
  assert.ok(current.catalog.some(d=>d.key==='ownGroupMedia'));
  assert.ok(current.catalog.some(d=>d.key==='aiPinPending'));
  assert.equal(current.binding,null,'captured 81-item validator rejects a complete 76-item current policy');
  await db.exec(read('export-validator.sql'));
  const good=(await db.query('select private.data_export_policy_binding() binding')).rows[0].binding;
  assert.ok(good,'same policy accepted by the repaired exact-current-catalog validator');
  assert.equal(good.delivery.datasets.length,76);
  await db.exec(policyAssertions);
  assert.ok((await db.query('select private.data_export_policy_binding() binding')).rows[0].binding,'all negative controls restore the valid synthetic policy');
  await db.exec('rollback');
  assert.deepEqual((await db.query(`select (select count(*)::int from private.legal_document_versions) legal,
   (select count(*)::int from private.retention_policy_sets) policies,
   (select count(*)::int from private.retention_data_classes) classes`)).rows[0],{legal:0,policies:0,classes:0});
 }finally{await db.close();}
});
test('current catalog identity remains fail-closed for empty catalogs and duplicate or missing dataset keys',async()=>{
 const db=await fixture();try{
  await db.exec(read('export-validator.sql'));
  await db.exec('alter function private.data_export_dataset_catalog() rename to final_test_original_catalog');
  await db.exec('update private.retention_data_classes set required=false,active=false');
  for(const expression of [
   "'[]'::jsonb",
   "private.final_test_original_catalog() || jsonb_build_array(private.final_test_original_catalog()->0)",
   "jsonb_set(private.final_test_original_catalog(),'{0,key}','null'::jsonb)",
  ]){
   await db.exec(`create or replace function private.data_export_dataset_catalog() returns jsonb language sql as $$select ${expression}$$;`);
   // Rebind policy length/digest/content hash, and remove required-class
   // coverage as another rejection reason, to exercise malformed catalogs.
   await db.exec(`update private.retention_policy_sets set export_delivery=jsonb_set(jsonb_set(export_delivery-'contentSha256','{projectionSha256}',to_jsonb(private.data_export_projection_sha_v5())),'{datasets}',
     (select coalesce(jsonb_agg(jsonb_build_object('key',x->>'key','mode','INCLUDE','fields',x->'fields')),'[]'::jsonb) from jsonb_array_elements(private.data_export_dataset_catalog()) x));
    update private.retention_policy_sets set export_delivery=export_delivery||jsonb_build_object('contentSha256',encode(extensions.digest(convert_to(export_delivery::text,'UTF8'),'sha256'),'hex'));`);
   assert.equal((await db.query('select private.data_export_policy_binding() binding')).rows[0].binding,null);
  }
  await db.exec('rollback');
 }finally{await db.close();}
});
