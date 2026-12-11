'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const root = path.resolve(__dirname, '../../..');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const capture = JSON.parse(read('lab-preimage.json'));
const manifest = JSON.parse(read('manifest.json'));
const sql = Object.fromEntries(['preflight', 'forward', 'rollback', 'readback'].map(n => [n, read(`${n}.sql`)]));
const hash = bytes => crypto.createHash('sha256').update(bytes).digest('hex');

// This package fixture tests PostgreSQL parsing, metadata preservation and
// atomic composition. Behavior uses the separate native LAB rollback probe and
// the existing WI55, WI62 and O35 fixtures, not these deliberately empty tables.
async function packageFixture() {
  const db = new PGlite();
  await db.exec(`CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE SCHEMA private; CREATE SCHEMA auth; CREATE SCHEMA storage; CREATE SCHEMA net;
    CREATE SCHEMA uskoci_lab; SET check_function_bodies=false;
    CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
    INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
    CREATE TABLE auth.users(id uuid); CREATE TABLE storage.objects(id uuid);
    CREATE TABLE net.http_request_queue(id bigint); CREATE TABLE private.closure_erasure_source_v5(id uuid);
    CREATE TABLE public.notification_preferences(id uuid);
    CREATE TABLE private.agreement_mutual_cancellations_v1(id uuid);
    CREATE FUNCTION private.closure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT null::jsonb$$;
    CREATE FUNCTION private.closure_erasure_binding_v5() RETURNS jsonb LANGUAGE sql AS $$SELECT null::jsonb$$;
    CREATE FUNCTION private.data_export_policy_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT null::jsonb$$;
    CREATE FUNCTION private.retention_execution_binding() RETURNS jsonb LANGUAGE sql AS $$SELECT null::jsonb$$;
    CREATE FUNCTION private.closure_schema_digest_v5_139() RETURNS text LANGUAGE sql AS $$SELECT 'fixture-schema-sentinel'$$;
    CREATE FUNCTION private.closure_source_digest_v5() RETURNS text LANGUAGE sql AS $$SELECT 'fixture-source-sentinel'$$;
    CREATE FUNCTION private.closure_erasure_program_digest_v5() RETURNS text LANGUAGE sql AS $$SELECT 'fixture-erasure-sentinel'$$;`);
  for (const f of capture.functions) {
    await db.exec(f.definition + ';');
    await db.exec(`REVOKE ALL ON FUNCTION ${f.signature} FROM PUBLIC,anon,authenticated,service_role;`);
    for (const acl of f.acl.slice(1, -1).split(',')) {
      const role = acl.split('=')[0];
      if (role !== 'postgres') await db.exec(`GRANT EXECUTE ON FUNCTION ${f.signature} TO ${role};`);
    }
  }
  return db;
}
async function rejected(db, source, error) {
  await assert.rejects(db.exec(source), error);
  await db.exec('ROLLBACK;');
}
const metadata = db => db.query(`SELECT n.nspname,p.proname,oidvectortypes(p.proargtypes) args,
  md5(pg_get_functiondef(p.oid)) definition_md5,md5(p.prosrc) source_md5,
  pg_get_userbyid(p.proowner) owner,p.proacl::text acl,p.prosecdef,p.proconfig,p.provolatile
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname IN ('public','private') AND p.prokind='f' ORDER BY 1,2,3`);

test('account integral artifacts are deterministic and contain only the seven reviewed existing bodies', () => {
  for (const [name, expected] of Object.entries(manifest.inputs)) {
    assert.equal(hash(fs.readFileSync(path.join(root, name))), expected, name);
  }
  for (const [name, expected] of Object.entries(manifest.artifacts)) assert.equal(hash(read(name)), expected, name);
  assert.equal(manifest.changedFunctions, 7);
  assert.equal(manifest.unchangedGuards, 4);
  assert.equal((sql.forward.match(/CREATE OR REPLACE FUNCTION /g) ?? []).length, 7);
  assert.doesNotMatch(sql.forward, /\b(?:DROP|TRUNCATE|GRANT|REVOKE)\b/i);
  assert.doesNotMatch(sql.forward, /CREATE(?: OR REPLACE)? (?:TABLE|POLICY|TRIGGER|SCHEMA)\b/i);
  assert.equal(manifest.routines.find(f => f.signature === 'public.rpc_cancel_agreement(uuid,text)').post.acl,
    '{postgres=X/postgres,service_role=X/postgres}');
});

test('full generated PostgreSQL package preserves native headers, ACLs and all four unchanged contracts', async t => {
  const db = await packageFixture();
  try {
    const before = (await metadata(db)).rows;
    await t.test('read-only preflight accepts exact live capture', async () => { await db.exec(sql.preflight); });
    await t.test('wrong project and a nonempty LAB refuse before mutation', async () => {
      await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='leqcwgzvjsxugfgzdmth';");
      await rejected(db, sql.forward, /LAB_ACCOUNT_WRONG_TARGET/);
      await db.exec("UPDATE uskoci_lab.environment_marker SET project_ref='fvyqqudqvizjrxaflhex'; INSERT INTO auth.users VALUES(gen_random_uuid());");
      await rejected(db, sql.forward, /LAB_ACCOUNT_REQUIRES_EMPTY_UNQUALIFIED_LAB/);
      await db.exec('DELETE FROM auth.users;');
      assert.deepEqual((await metadata(db)).rows, before);
    });
    await t.test('changed grants and even an unchanged wrapper body stop the entire package', async () => {
      await db.exec('GRANT EXECUTE ON FUNCTION public.rpc_cancel_agreement(uuid,text) TO authenticated;');
      await rejected(db, sql.forward, /LAB_ACCOUNT_PREIMAGE_DRIFT/);
      await db.exec('REVOKE EXECUTE ON FUNCTION public.rpc_cancel_agreement(uuid,text) FROM authenticated;');
      const wrapper = capture.functions.find(f => f.purpose === 'UNCHANGED_CANCELLATION_VERSION_GUARD');
      await db.exec(wrapper.definition.replace('begin\n', 'begin\n  -- deliberately changed wrapper\n') + ';');
      await rejected(db, sql.forward, /LAB_ACCOUNT_PREIMAGE_DRIFT/);
      await db.exec(wrapper.definition + ';');
      assert.deepEqual((await metadata(db)).rows, before);
    });
    await t.test('forward and readback use the calculated complete native postimage', async () => {
      await db.exec(sql.forward);
      await db.exec(sql.readback);
      const after = (await metadata(db)).rows;
      const changes = after.filter((f, i) => f.definition_md5 !== before[i].definition_md5);
      assert.equal(changes.length, 7);
      assert.deepEqual(after.map(({ definition_md5, source_md5, ...m }) => m),
        before.map(({ definition_md5, source_md5, ...m }) => m));
      await rejected(db, sql.forward, /LAB_ACCOUNT_PREIMAGE_DRIFT/);
      assert.deepEqual((await metadata(db)).rows, after);
    });
    await t.test('rollback refuses drift before restoring any function', async () => {
      await db.exec('GRANT EXECUTE ON FUNCTION public.rpc_get_public_profile(uuid) TO anon;');
      await rejected(db, sql.rollback, /LAB_ACCOUNT_POSTIMAGE_DRIFT/);
      await db.exec('REVOKE EXECUTE ON FUNCTION public.rpc_get_public_profile(uuid) FROM anon;');
    });
    await t.test('exact rollback and a new forward leave the captured metadata intact', async () => {
      await db.exec(sql.rollback);
      await db.exec(sql.preflight);
      assert.deepEqual((await metadata(db)).rows, before);
      await db.exec(sql.forward);
      await db.exec(sql.readback);
      await db.exec(sql.rollback);
      assert.deepEqual((await metadata(db)).rows, before);
    });
  } finally { await db.close(); }
});
