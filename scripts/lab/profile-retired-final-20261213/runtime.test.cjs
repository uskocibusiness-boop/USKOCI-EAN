'use strict';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { database } = require('../need-retention-20261213/fixtures/database.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const { digest, identity } = require('../need-retention-20261213/fixtures/catalog-projector.cjs');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const pre = JSON.parse(read('preimage.json'));
const delta = JSON.parse(read('expected-catalog-delta.json'));
const expectedObjects=JSON.parse(read('expected-object-manifest.json'));
const body = name => read(name).replace(/^BEGIN(?: READ ONLY)?;\n/, '').replace(/(?:COMMIT|ROLLBACK);\n$/, '');
let db;
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const A = '00000000-0000-4000-8000-000000004004';
before(async () => {
  db = await database();
  const exec=db.exec.bind(db);db.exec=async sql=>{try{return await exec(sql);}catch(e){throw new Error(`${e.code}: ${e.message}`);}};
  // Existing local fixture surface; no hosted call or secret is involved.
  await db.exec(`CREATE SCHEMA uskoci_lab; CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
    INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
    CREATE SCHEMA cron; CREATE TABLE cron.job(command text);`);
});
after(async () => { if (db) await db.close(); });

test('exact797 preflight and forward preserve real profile rows, guards and R10 redaction', async () => {
  await db.exec('BEGIN');
  try {
    await db.query(`INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data)
      VALUES($1,'profile-retired@fixture.invalid',clock_timestamp(),'{"adult_self_attested_v1":true,"full_name":"Retirement fixture"}')`, [A]);
    // Historical inert values are seeded as DB owner, never through a new
    // user writer. Their exact restoration belongs to transaction rollback.
    await db.query("UPDATE public.app_profiles SET available_now=true,tools=ARRAY['old fixture tool'],vehicles=ARRAY['old fixture vehicle'] WHERE account_id=$1 AND kind='WORKER'",[A]);
    const originalRows=(await db.query('SELECT to_jsonb(p) AS row FROM public.app_profiles p ORDER BY id')).rows;
    await db.query("SELECT set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub:A,role:'authenticated' })]);
    const beforeRows = (await db.query(`SELECT to_jsonb(p)-ARRAY['available_now','available_now_expires_at','tools','vehicles'] AS row
      FROM public.app_profiles p ORDER BY id`)).rows;
    const beforeCapture = await capture(db);
    await db.exec('SAVEPOINT exact797');
    await db.exec(body('forward.sql'));
    assert.deepEqual((await db.query('SELECT to_jsonb(p) AS row FROM public.app_profiles p ORDER BY id')).rows,beforeRows);
    const afterCapture=await capture(db);
    assert.equal(afterCapture.catalog_sections.function_inventory.filter(x=>['public','private','rls_private'].includes(x.schema)).length,795);
    const qualifiedMap=new Map(expectedObjects.sections.function_inventory.objects.map(r=>[r.identity,r.sha256]));
    for(const row of afterCapture.catalog_sections.function_inventory.filter(x=>['public','private','rls_private'].includes(x.schema)))
      assert.equal(digest(row),qualifiedMap.get(identity('function_inventory',row)),'complete expected795 function metadata '+identity('function_inventory',row));
    for (const change of delta.functions) {
      const row=afterCapture.catalog_sections.function_inventory.find(r=>identity('function_inventory',r)===change.identity);
      if (!change.after) assert.equal(row,undefined);
      else assert.deepEqual(row,change.after);
    }
    assert.deepEqual(afterCapture.catalog_sections.application_relations.find(r=>r.schema==='public'&&r.name==='app_profiles'),delta.relation.after);
    for(const section of ['triggers','indexes','constraints','policies']) {
      const rows=afterCapture.catalog_sections[section].filter(r=>r.schema==='public'&&r.relation==='app_profiles'&&!(section==='constraints'&&r.kind==='n'));
      assert.deepEqual(rows,delta.sections[section].after);
    }
    await db.query("SELECT set_config('request.jwt.claims','{}',true)");
    await db.query(`INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data)
      VALUES('00000000-0000-4000-8000-000000004005','after-retirement@fixture.invalid',clock_timestamp(),
      '{"adult_self_attested_v1":true,"full_name":"After retirement"}')`);
    assert.equal(await value("SELECT count(*)::integer AS value FROM public.app_profiles WHERE account_id='00000000-0000-4000-8000-000000004005'"),2);
    await db.query("SELECT set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:A,role:'authenticated'})]);
    const worker=await value("SELECT id AS value FROM public.app_profiles WHERE account_id=$1 AND kind='WORKER'",[A]);
    await db.exec('SAVEPOINT guard_location');
    await assert.rejects(db.query("UPDATE public.app_profiles SET city='Novi Sad' WHERE id=$1",[worker]),/PROFILE_LOCATION_REQUIRES_REVIEW/);
    await db.exec('ROLLBACK TO SAVEPOINT guard_location');
    await db.exec('SAVEPOINT guard_team');
    await assert.rejects(db.query('UPDATE public.app_profiles SET team_capacity=2 WHERE id=$1',[worker]),/PROFILE_CAPACITY_REQUIRES_REVIEW/);
    await db.exec('ROLLBACK TO SAVEPOINT guard_team');
    await db.query("UPDATE public.app_profiles SET display_name='Allowed identity edit' WHERE id=$1",[worker]);
    const profile=await value('SELECT to_jsonb(p) AS value FROM public.app_profiles p WHERE id=$1',[worker]);
    const patch=await value("SELECT private.closure_redaction_patch_v5('public.app_profiles',$1::jsonb,$2,$3) AS value",[JSON.stringify(profile),A,A]);
    assert.equal(patch.operation,'UPDATE');assert.ok(patch.patch);
    for(const key of ['available_now','available_now_expires_at','tools','vehicles']) assert.equal(Object.hasOwn(patch.patch,key),false);
    assert.equal(patch.patch.display_name,'');assert.equal(patch.patch.profile_status,'CLOSED');
    const fields=await value("SELECT private.closure_taxonomy_reset_sections_v1()->'worker_profile' AS value");
    for(const key of ['available_now','available_now_expires_at','tools','vehicles']) assert.equal(fields.includes(key),false);
    assert.ok(fields.includes('skills'));assert.ok(fields.includes('team_capacity'));
    assert.equal(await value('SELECT private.retention_ai_source_ready() AS value'),false);
    await db.exec('ROLLBACK TO SAVEPOINT exact797');
    const restored=await capture(db);
    assert.deepEqual(restored.catalog_sections.application_relations.find(r=>r.schema==='public'&&r.name==='app_profiles'),pre.relation);
    assert.deepEqual(restored.catalog_sections.function_inventory,beforeCapture.catalog_sections.function_inventory);
    assert.deepEqual((await db.query('SELECT to_jsonb(p) AS row FROM public.app_profiles p ORDER BY id')).rows,originalRows);
    assert.deepEqual((await db.query(`SELECT to_jsonb(p)-ARRAY['available_now','available_now_expires_at','tools','vehicles'] AS row FROM public.app_profiles p ORDER BY id`)).rows,beforeRows);
  } finally { await db.exec('ROLLBACK'); }
});

test('preflight rejects target, function drift, a new function caller and an index drift', async()=>{
  for(const [mutation,expected] of [
    ["UPDATE uskoci_lab.environment_marker SET project_ref='leqcwgzvjsxugfgzdmth'",/PROFILE_RETIRE_WRONG_TARGET/],
    ["COMMENT ON FUNCTION private.guard_persistent_availability() IS 'irrelevant metadata'; ALTER FUNCTION private.guard_persistent_availability() COST 101",/PROFILE_RETIRE_SOURCE_DRIFT/],
    ["CREATE OR REPLACE FUNCTION private.worker_ai_source_hash(aid uuid) RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog' AS $$BEGIN PERFORM private.guard_persistent_availability();RETURN '';END$$",/PROFILE_RETIRE_UNEXPECTED_CALLER/],
    ['DROP INDEX public.app_profiles_available_idx',/PROFILE_RETIRE_INDEX_DRIFT/],
  ]) {
    await db.exec('BEGIN');
    try { await db.exec(mutation);await assert.rejects(db.exec(body('preflight.sql')),expected); }
    finally { await db.exec('ROLLBACK'); }
  }
});

test('schema-only rollback returns797 without claiming retired values or physical positions restored',async()=>{
  await db.exec('BEGIN');
  try {
    await db.query(`INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data)
      VALUES($1,'schema-rollback@fixture.invalid',clock_timestamp(),'{"adult_self_attested_v1":true,"full_name":"Schema rollback fixture"}')`,[A]);
    await db.query("UPDATE public.app_profiles SET available_now=true,tools=ARRAY['old fixture tool'],vehicles=ARRAY['old fixture vehicle'] WHERE account_id=$1 AND kind='WORKER'",[A]);
    await db.exec(body('forward.sql'));
    await db.exec('DROP TABLE pg_temp.profile_retire_before');
    await db.exec(body('rollback-schema-only.sql'));
    const actual=await capture(db);
    assert.deepEqual(actual.catalog_sections.application_relations.find(r=>r.schema==='public'&&r.name==='app_profiles'),delta.relation.schemaOnlyRollback);
    for(const f of pre.functions){
      const row=actual.catalog_sections.function_inventory.find(r=>r.schema===f.schema&&r.name===f.name);
      const metadata={...f};delete metadata.definition;assert.deepEqual(row,metadata);
    }
    assert.equal(actual.catalog_sections.function_inventory.filter(x=>['public','private','rls_private'].includes(x.schema)).length,797);
    const retired=await value("SELECT jsonb_build_object('available',available_now,'tools',tools,'vehicles',vehicles) AS value FROM public.app_profiles WHERE account_id=$1 AND kind='WORKER'",[A]);
    assert.deepEqual(retired,{available:false,tools:[],vehicles:[]},'schema-only rollback creates defaults, not old retired data');
  } finally { await db.exec('ROLLBACK'); }
});
