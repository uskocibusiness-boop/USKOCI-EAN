'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const root = path.resolve(__dirname, '..');
const directory = path.join(__dirname, 'lab/runtime-publication-20261211');
const read = (name) => fs.readFileSync(path.join(directory, name), 'utf8');
const sha = (bytes) => crypto.createHash('sha256').update(bytes).digest('hex');
const manifest = JSON.parse(read('manifest.json'));
const signature = manifest.function.signature;
const definition = (sql) => {
  const definitions = [...sql.matchAll(/CREATE OR REPLACE FUNCTION[\s\S]+?\$function\$[\s\S]+?\$function\$/g)];
  assert.equal(definitions.length, 1);
  return `${definitions[0][0]}\n;`;
};

test('publication package bytes and exact captured dependencies are current', () => {
  for (const [name, expected] of Object.entries(manifest.inputs)) {
    assert.equal(sha(fs.readFileSync(path.join(root, name))), expected, `changed publication input: ${name}`);
  }
  assert.equal(sha(read('build.cjs')), manifest.generator_sha256);
  for (const [name, expected] of Object.entries(manifest.files)) {
    const bytes = fs.readFileSync(path.join(directory, name));
    assert.equal(bytes.length, expected.bytes, name);
    assert.equal(sha(bytes), expected.sha256, name);
  }
  assert.equal(manifest.r10_qualification, 'NOT_ACTIVATED');
});

test('PostgreSQL normalization and ACL survive the exact canonical forward/rollback', async () => {
  const db = new PGlite();
  const forward = read('forward.sql');
  const rollback = read('rollback.sql');
  const preGuard = [...forward.matchAll(/DO \$publication_pins\$[\s\S]+?END \$publication_pins\$;/g)]
    .map((m) => m[0]).find((sql) => sql.includes('LAB_PUBLICATION_PRE_ROUTINE_DRIFT'));
  const rollbackGuard = [...rollback.matchAll(/DO \$publication_pins\$[\s\S]+?END \$publication_pins\$;/g)]
    .map((m) => m[0]).find((sql) => sql.includes('LAB_PUBLICATION_ROLLBACK_PRE_ROUTINE_DRIFT'));
  assert(preGuard && rollbackGuard);
  const metadata = async () => (await db.query(`SELECT md5(pg_get_functiondef(oid)) AS definition_md5,
    md5(prosrc) AS source_md5,proacl::text AS acl,pg_get_userbyid(proowner) AS owner,
    prosecdef,proconfig FROM pg_proc WHERE oid='${signature}'::regprocedure`)).rows[0];
  try {
    await db.exec(`CREATE ROLE authenticated; CREATE ROLE service_role; CREATE SCHEMA private;
      CREATE TABLE private.need_publish_commands(id integer);
      CREATE TABLE public.needs(id integer);
      CREATE TABLE private.need_publication_decisions(id integer);
      CREATE TABLE private.publication_policy_bundles(id integer);`);
    await db.exec(definition(rollback));
    await db.exec(`REVOKE ALL ON FUNCTION ${signature} FROM PUBLIC;
      GRANT EXECUTE ON FUNCTION ${signature} TO authenticated,service_role;`);
    const old = await metadata();
    assert.equal(old.definition_md5, manifest.function.before_definition_md5);
    assert.equal(old.source_md5, manifest.function.before_source_md5);
    assert.equal(old.acl, manifest.function.acl);
    await db.exec(preGuard);
    await db.exec(definition(forward));
    const installed = await metadata();
    assert.equal(installed.definition_md5, manifest.function.after_definition_md5);
    assert.equal(installed.source_md5, manifest.function.after_source_md5);
    assert.equal(installed.acl, old.acl);
    assert.equal(installed.owner, old.owner);
    assert.equal(installed.prosecdef, true);
    assert.deepEqual(installed.proconfig, old.proconfig);
    await assert.rejects(db.exec(preGuard), /LAB_PUBLICATION_PRE_ROUTINE_DRIFT/);
    await db.exec(rollbackGuard);
    await db.exec(`REVOKE EXECUTE ON FUNCTION ${signature} FROM authenticated;`);
    await assert.rejects(db.exec(rollbackGuard), /LAB_PUBLICATION_ROLLBACK_PRE_ROUTINE_DRIFT/);
    await db.exec(`GRANT EXECUTE ON FUNCTION ${signature} TO authenticated;`);
    // Restore the original ACL ordering explicitly; pg_catalog stores grants in
    // order, and this package deliberately refuses even an ACL representation drift.
    await db.exec(`REVOKE EXECUTE ON FUNCTION ${signature} FROM authenticated,service_role;
      GRANT EXECUTE ON FUNCTION ${signature} TO authenticated,service_role;`);
    await db.exec(rollbackGuard);
    await db.exec(definition(rollback));
    assert.deepEqual(await metadata(), old);
  } finally {
    await db.close();
  }
});
