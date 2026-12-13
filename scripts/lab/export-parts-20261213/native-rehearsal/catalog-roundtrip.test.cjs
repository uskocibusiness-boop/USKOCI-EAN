'use strict';
// Targeted PostgreSQL-catalog semantics only; PGlite is never native evidence.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {execFileSync} = require('node:child_process');
const {PGlite} = require('@electric-sql/pglite');
const here = __dirname;
const root = path.resolve(here, '../../../..');
const packageDir = path.dirname(here);
const read = name => fs.readFileSync(path.join(packageDir, name), 'utf8');
const helpers = fs.readFileSync(path.join(here, 'session-helpers.sql'), 'utf8');
const installed = fs.readFileSync(path.join(root, 'scripts/lab/fresh-install-20261211/source/current-application.sql'), 'utf8');
const table = installed.match(/CREATE TABLE "private"\."data_export_artifacts" \([\s\S]*?\n\);/)[0];
const originalConstraint = 'ALTER TABLE private.data_export_artifacts ADD CONSTRAINT data_export_artifacts_byte_length_check CHECK(byte_length>=1 AND byte_length<=8388608);';
const restoreSchema = read('rollback-definitions.sql').slice(read('rollback-definitions.sql').indexOf('ALTER TABLE private.data_export_artifacts'));
const newNames = new Set(['private.data_export_part_document', 'public.rpc_record_data_export_part']);
const definitions = [...read('definitions.sql').matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;/g)]
  .filter(match => newNames.has(match[1])).map(match => match[0]).join('\n');
const acls = read('definitions.sql').slice(read('definitions.sql').indexOf('ALTER FUNCTION private.data_export_part_document'));
const capture = fs.readFileSync(path.join(root, 'scripts/bootstrap/capture-metadata.sql'), 'utf8');
const functionRows = capture.slice(capture.indexOf('function_rows AS MATERIALIZED ('), capture.indexOf('), constraint_rows AS MATERIALIZED (')) + ')';
const expected = JSON.parse(execFileSync('python', ['-c', `
import json,sys
sys.path.insert(0,${JSON.stringify(here)})
import harness as h
from test_harness import projection_fixture
s=h.expected_states(projection_fixture())['WI70_AFTER']
print(json.dumps({'functions':[f for f in s['function_inventory'] if f['name'] in h.NEW_ARGUMENTS],
 'columns':next(r for r in s['catalog_sections']['application_relations'] if r['name']=='data_export_artifacts')['columns'][-3:],
 'constraint':h.SHAPE_DEFINITION}))
`], {cwd:root, encoding:'utf8'}));

async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA storage;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE authenticator; CREATE ROLE service_role;
    GRANT USAGE ON SCHEMA public TO anon,authenticated,authenticator,service_role;
    GRANT USAGE ON SCHEMA private TO service_role;
    CREATE TABLE storage.buckets(id text,allowed_mime_types text[]);
    ${table} ${originalConstraint}
    SET search_path=pg_catalog; SET check_function_bodies=off;`);
  for (const name of ['wi70_physical', 'wi70_manual_physical']) {
    const tag = name === 'wi70_physical' ? 'physical' : 'manual';
    const match = helpers.match(new RegExp('CREATE FUNCTION pg_temp\\.' + name + '\\([\\s\\S]*?\\$' + tag + '\\$;'));
    assert.ok(match, name);
    await db.exec(match[0]);
  }
  return db;
}

async function physical(db) {
  return (await db.query('SELECT pg_temp.wi70_physical() AS value')).rows[0].value;
}

test('new routine metadata and all three column contracts match real PG17 canonicalization', async () => {
  const db = await fixture();
  try {
    await db.exec(read('schema.sql') + definitions + '\n' + acls);
    const actual = (await db.query(`WITH ${functionRows} SELECT * FROM function_rows ORDER BY schema,name,identity_arguments`)).rows;
    assert.deepEqual(actual, expected.functions);
    const cols = (await db.query(`SELECT a.attnum AS position,a.attname AS name,format_type(a.atttypid,a.atttypmod) AS type,
      a.attnotnull AS not_null,a.attidentity AS identity,a.attgenerated AS generated,a.attacl::text AS acl,
      CASE WHEN a.attcollation=0 THEN NULL ELSE a.attcollation::regcollation::text END AS collation,
      a.attstorage AS storage,a.attcompression AS compression,pg_get_expr(d.adbin,d.adrelid,true) AS default_or_generated
      FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
      WHERE a.attrelid='private.data_export_artifacts'::regclass AND a.attnum>=26 ORDER BY a.attnum`)).rows;
    assert.deepEqual(cols, expected.columns);
    assert.equal((await db.query("SELECT pg_get_constraintdef(oid,true) AS definition FROM pg_constraint WHERE conname='export_artifact_parts_shape'")).rows[0].definition, expected.constraint);
  } finally { await db.close(); }
});

test('manual rollback keeps only the reviewed dropped slots; savepoint restores every pg_attribute field', async () => {
  const db = await fixture();
  try {
    await db.exec('BEGIN; CREATE TEMP TABLE wi70_physical_before AS SELECT pg_temp.wi70_physical() AS value; SAVEPOINT exact_before;');
    const before = await physical(db);
    await db.exec(read('schema.sql'));
    assert.equal((await physical(db)).relnatts, 28);
    await db.exec(restoreSchema);
    await db.exec('DO $$ BEGIN PERFORM pg_temp.wi70_manual_physical(); END $$;');
    const manual = await physical(db);
    assert.deepEqual(manual.attributes.filter(a=>a.attisdropped).map(a=>a.attnum), [26,27,28]);
    assert.deepEqual(manual.attributes.filter(a=>a.attnum<=25), before.attributes);
    await db.exec('ROLLBACK TO SAVEPOINT exact_before;');
    assert.deepEqual(await physical(db), before);
    await db.exec(read('schema.sql'));
    assert.deepEqual((await physical(db)).attributes.filter(a=>a.attnum>25).map(a=>[a.attnum,a.attname]),
      [[26,'part_sha256'],[27,'uploaded_part_count'],[28,'worker_claim_id']]);
    await db.exec('ROLLBACK;');
  } finally { await db.close(); }
});

test('manual restore guard rejects an altered original column even when new parts columns were dropped', async () => {
  const db = await fixture();
  try {
    await db.exec('CREATE TEMP TABLE wi70_physical_before AS SELECT pg_temp.wi70_physical() AS value;');
    await db.exec(read('schema.sql') + restoreSchema + 'ALTER TABLE private.data_export_artifacts ALTER COLUMN snapshot_text SET NOT NULL;');
    await assert.rejects(db.exec('DO $$ BEGIN PERFORM pg_temp.wi70_manual_physical(); END $$;'),
      /WI70_NATIVE_MANUAL_RESTORE_PHYSICAL_DELTA_UNREVIEWED/);
  } finally { await db.close(); }
});

test('hosted marker is refused before temporary evidence or application DDL', async () => {
  const db = new PGlite();
  try {
    await db.exec('CREATE SCHEMA uskoci_lab; CREATE TABLE uskoci_lab.environment_marker(project_ref text);');
    const firstGuard = helpers.slice(0, helpers.indexOf('CREATE TEMP TABLE'));
    await assert.rejects(db.exec(firstGuard), /WI70_NATIVE_HOSTED_TARGET_REFUSED/);
    assert.equal((await db.query("SELECT to_regclass('pg_temp.wi70_expected')::text AS value")).rows[0].value, null);
  } finally { await db.close(); }
});
