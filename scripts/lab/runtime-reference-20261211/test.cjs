'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const ts = require('typescript');
const root = path.resolve(__dirname, '../../..');
const capture = JSON.parse(fs.readFileSync(path.join(__dirname,'captured-reference.json')));
const seal = JSON.parse(fs.readFileSync(path.join(__dirname,'target-seal.json')));
const sql = Object.fromEntries(['preflight','forward','rollback','readback'].map(n=>[n,fs.readFileSync(path.join(__dirname,n+'.sql'),'utf8')]));
const quote = value => `'${String(value).replaceAll("'", "''")}'`;
const schemaDir = path.join(root,'supabase/schema/current');
const source = name => {
 const files=fs.readdirSync(schemaDir).filter(n=>n.startsWith(name+'__')&&n.endsWith('.sql'));
 assert.equal(files.length,1,name);
 return fs.readFileSync(path.join(schemaDir,files[0]),'utf8')+';';
};
async function fixture() {
 const db=new PGlite();
 await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema private;create schema uskoci_lab;create schema auth;create schema storage;
 create schema cron;create schema net;set check_function_bodies=false;
 create table uskoci_lab.environment_marker(project_ref text,purpose text);
 insert into uskoci_lab.environment_marker values('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
 create table auth.users(id uuid);create table storage.objects(id uuid);
 create table cron.job(active boolean);create table net.http_request_queue(id bigint);
 create table private.legal_document_versions(is_active boolean);
 create table private.retention_policy_sets(id uuid);create table private.retention_policy_rules(id uuid);
 create table private.closure_erasure_source_v5(id uuid);
 -- These digest stubs only verify unchanged sentinels, not R10 qualification.
 create function private.closure_source_digest_v5() returns text language sql as $$select 'fixture-source'$$;
 create function private.closure_erasure_program_digest_v5() returns text language sql as $$select 'fixture-erasure'$$;
 create function private.closure_schema_digest_v5_139() returns text language sql as $$select 'fixture-schema'$$;
 `);
 for(const table of seal.schemas) {
  const defs=table.columns.map(c=>`${c.name} ${c.type}${c.notnull?' NOT NULL':''}${c.default?' DEFAULT '+c.default:''}`);
  defs.push(...table.constraints.map(c=>`CONSTRAINT ${c.name} ${c.definition}`));
  await db.exec(`CREATE TABLE ${table.table}(${defs.join(',')});
    ALTER TABLE ${table.table} ENABLE ROW LEVEL SECURITY;
    ${table.force_rls?`ALTER TABLE ${table.table} FORCE ROW LEVEL SECURITY;`:''}
    ${table.acl?`GRANT ALL ON TABLE ${table.table} TO postgres;`:''}`);
 }
 const baseline=fs.readFileSync(path.join(root,'scripts/lab/checkpoint-20261211/current-application.sql'),'utf8');
 for(const name of ['location_market_configs','connection_policy_versions','work_taxonomy_control']) {
  const ddl=baseline.match(new RegExp(`CREATE TABLE "private"\\."${name}" \\([\\s\\S]*?\\n\\);`));
  assert(ddl,name);await db.exec(ddl[0]);
 }
 for(const [table,rows] of Object.entries({location_market_configs:capture.lab.markets,
  connection_policy_versions:capture.lab.connection_policy,work_taxonomy_control:capture.lab.taxonomy_control,
  marketplace_config:capture.lab_consumers.marketplace_rows})) {
  await db.exec(`INSERT INTO private.${table} SELECT * FROM jsonb_populate_recordset(NULL::private.${table},${quote(JSON.stringify(rows))});`);
 }
 for(const name of ['private.normalize_location_point','private.normalize_task_geography',
  'private.need_v2_location_ref_valid','private.taxonomy_handoff_valid_v1']) await db.exec(source(name));
 for(const pin of seal.routines) {
  await db.exec(source(pin.signature.split('(')[0]));
  await db.exec(`REVOKE ALL ON FUNCTION ${pin.signature} FROM PUBLIC,anon,authenticated,service_role;
   GRANT EXECUTE ON FUNCTION ${pin.signature} TO postgres;`);
 }
 const start=sql.preflight.indexOf(' IF (SELECT jsonb_agg(jsonb_build_object(')+5;
 const end=sql.preflight.indexOf(' IS DISTINCT FROM',start)-1;
 const actual=(await db.query(sql.preflight.slice(start,end))).rows[0].jsonb_agg;
 assert.deepEqual(actual,seal.schemas,'fixture table metadata matches captured native target');
 const rstart=sql.preflight.indexOf(" IF (SELECT jsonb_agg(jsonb_build_object('signature'")+5;
 const rend=sql.preflight.indexOf(' IS DISTINCT FROM',rstart)-1;
 const ractual=(await db.query(sql.preflight.slice(rstart,rend))).rows[0].jsonb_agg;
 try {assert.deepEqual(ractual,[...seal.routines].sort((a,b)=>a.signature<b.signature?-1:a.signature>b.signature?1:0),'fixture routines match captured target');}
 catch(e){await db.close();throw e;}
 return db;
}
async function rejects(db,statement,message) {
 await assert.rejects(db.exec(statement),message);await db.exec('ROLLBACK;');
}
test('all 24 captured fact definitions match the current complete client contract',()=>{
 const contract=fs.readFileSync(path.join(root,'src/contracts/needFactsV2.ts'),'utf8');
 const js=ts.transpileModule(contract,{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText;
 const m={exports:{}};Function('exports','module',js)(m.exports,m);
 const defs=m.exports.NEED_FACT_V2_DEFINITIONS;
 assert.deepEqual(Object.keys(defs).sort(),capture.dev.need_facts.map(r=>r.fact_key).sort());
 for(const row of capture.dev.need_facts) assert.deepEqual(
  [row.value_type,row.privacy_class,row.required_for_draft],
  [defs[row.fact_key].valueType,defs[row.fact_key].privacyClass,defs[row.fact_key].requiredForDraft],row.fact_key);
 assert.equal(capture.dev.need_facts.filter(r=>r.required_for_draft).length,8);
 assert(!capture.dev.need_facts.some(r=>/deadline|urgency|fastest|availability|teamCapacity/.test(r.fact_key)));
});
test('exact generated SQL applies, validates real typed facts, refuses drift and rolls back',async t=>{
 const db=await fixture();
 try {
  await t.test('read-only preflight accepts exact target table and routine metadata',async()=>{
   await db.exec(sql.preflight);
  });
  await t.test('wrong project and unexpected registry rows are refused before mutation',async()=>{
   await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='leqcwgzvjsxugfgzdmth';");
   await rejects(db,sql.forward,/LAB_RUNTIME_REFERENCE_WRONG_TARGET/);
   await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='fvyqqudqvizjrxaflhex';");
   const one=capture.dev.need_facts.slice(0,1);
   await db.exec(`INSERT INTO private.need_fact_registry SELECT * FROM jsonb_populate_recordset(NULL::private.need_fact_registry,${quote(JSON.stringify(one))});`);
   await rejects(db,sql.forward,/LAB_RUNTIME_REFERENCE_PREIMAGE_MISMATCH/);
   await db.exec('DELETE FROM private.need_fact_registry;');
  });
  await t.test('forward and readback execute actual validators; historical modes remain retired',async()=>{
   await db.exec(sql.forward);
   const read=await db.exec(sql.readback);
   const result=read.flatMap(r=>r.rows??[]).find(r=>r.result)?.result;
   assert.equal(result.fact_count,24);
   assert.deepEqual(result.marketplace_keys,['match_v1_dispatch']);
   await rejects(db,sql.forward,/LAB_RUNTIME_REFERENCE_PREIMAGE_MISMATCH/);
   await assert.rejects(db.query("select private.validate_need_v2_fact('need.price_mode','\"FASTEST\"')"),/V2_PRICE_MODE_RETIRED/);
   await assert.rejects(db.query("select private.validate_need_v2_fact('need.application_deadline','\"2026-12-12T12:00:00Z\"')"),/V2_FACT_KEY_INVALID/);
   await assert.rejects(db.query("select private.validate_need_v2_fact('need.starts_at','\"2026-12-12 12:00\"')"),/V2_FACT_TIMESTAMP_SHAPE_INVALID/);
  });
  await t.test('rollback refuses changed reference metadata and nonempty Auth',async()=>{
   await db.exec("UPDATE private.need_fact_registry SET required_for_draft=false WHERE fact_key='need.title';");
   await rejects(db,sql.rollback,/LAB_RUNTIME_REFERENCE_POSTIMAGE_MISMATCH/);
   await db.exec("UPDATE private.need_fact_registry SET required_for_draft=true WHERE fact_key='need.title'; INSERT INTO auth.users VALUES('10000000-0000-4000-8000-000000000001');");
   await rejects(db,sql.rollback,/LAB_RUNTIME_REFERENCE_REQUIRES_EMPTY_QUIET_LAB/);
   await db.exec('DELETE FROM auth.users;');
  });
  await t.test('rollback restores exact empty preimage; replay preserves existing settings',async()=>{
   await db.exec(sql.rollback);await db.exec(sql.preflight);
   assert.equal((await db.query('select count(*)::int n from private.need_fact_registry')).rows[0].n,0);
   assert.equal((await db.query('select count(*)::int n from private.marketplace_config')).rows[0].n,1);
   await db.exec(sql.forward);await db.exec(sql.readback);await db.exec(sql.rollback);
  });
 } finally {await db.close();}
});
