'use strict';
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { prepareDatabase } = require('../legal-consent-retention-20261213/fixture.cjs');
const { capture } = require('../need-retention-20261213/fixtures/derive-catalog.cjs');
const { projectExpectedCapture } = require('./catalog-projector.cjs');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const manifest = JSON.parse(read('manifest.json'));
const preimage = JSON.parse(read('preimage.json')), delta = JSON.parse(read('expected-catalog-delta.json'));
const hash = text => crypto.createHash('sha256').update(text).digest('hex');
const normalize = capture => {
  const result = JSON.parse(JSON.stringify(capture));
  for (const name of ['captured_at', 'transaction_read_only', 'normalized_sections']) delete result[name];
  return result;
};
function sql(name, body = true) {
  const text = read(name);assert.equal(hash(text), manifest.files[name]);
  const count = (text.match(/current_setting\('server_version_num'\)::integer\/10000<>17/g) || []).length;
  assert.equal(count, ['preflight.sql', 'readback.sql'].includes(name) ? 1 : 2, 'one exact version guard per target block');
  // PGlite uses PG18; all actual business/source/metadata checks remain intact.
  // This in-memory local-only adapter never writes a weaker hosted artifact.
  let value = text.replaceAll("current_setting('server_version_num')::integer/10000<>17", "current_setting('server_version_num')::integer/10000<>18");
  if (body) value = value.replace(/^BEGIN(?: READ ONLY| ISOLATION LEVEL READ COMMITTED)?;\n/, '').replace(/(?:COMMIT|ROLLBACK);\n$/, '');
  return value;
}
const proof = { scope: 'PGLITE_FULL_CATALOG_AND_ROUTINE_ROUNDTRIP_NOT_NATIVE_OR_HOSTED',
  manifestSha256: hash(read('manifest.json')), nativePreimage: manifest.nativePreimage,
  seams: ['Existing managed Auth/Storage/PostGIS fixture', 'Exact PG17 version guard adapted to PG18 in memory only'], cases: [] };
let db;
before(async () => {
  ({db} = await prepareDatabase(false));
  await db.exec(`SET timezone='UTC';CREATE SCHEMA uskoci_lab;CREATE TABLE uskoci_lab.environment_marker(project_ref text,purpose text);
    INSERT INTO uskoci_lab.environment_marker VALUES('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');`);
});
after(async () => {
  if (db) await db.close();
  if (process.env.USKOCI_R10_PACKAGE_PROOF) fs.writeFileSync(process.env.USKOCI_R10_PACKAGE_PROOF, JSON.stringify(proof, null, 2) + '\n');
});
const seals = async () => (await db.query(`SELECT jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139(),
 'export',private.data_export_projection_sha_v5(),'ready',private.retention_ai_source_ready(),
 'unbound',private.retention_execution_binding() IS NULL AND private.data_export_policy_binding() IS NULL
 AND private.closure_binding_v5() IS NULL AND private.closure_erasure_binding_v5() IS NULL) AS value`)).rows[0].value;

test('full795 preflight, exact forward/rollback/savepoint replay and797 postcommit metadata', async () => {
  await db.exec(sql('preflight.sql', false));
  const beforeCapture = await capture(db), beforeSeals = await seals();
  const expected = projectExpectedCapture(beforeCapture, preimage, delta);
  await db.exec('BEGIN');
  try {
    await db.exec('SAVEPOINT before_forward');
    await db.exec(sql('forward.review.sql'));
    assert.deepEqual(normalize(await capture(db)), normalize(expected), 'every catalog/definition field equals predicted successor');
    const firstSeals = await seals();assert.equal(firstSeals.ready, false);assert.equal(firstSeals.unbound, true);
    assert.notEqual(firstSeals.source, beforeSeals.source);assert.notEqual(firstSeals.erasure, beforeSeals.erasure);
    assert.equal(firstSeals.export, beforeSeals.export);
    await db.exec('DROP TABLE pg_temp.r10_followup_before');
    await db.exec(sql('rollback.sql'));
    assert.deepEqual(normalize(await capture(db)), normalize(beforeCapture), 'all795 metadata/definitions restored');
    assert.deepEqual(await seals(), beforeSeals, 'all four exact795 seals restored');
    await db.exec('ROLLBACK TO SAVEPOINT before_forward');
    assert.deepEqual(normalize(await capture(db)), normalize(beforeCapture), 'exact savepoint restoration');
    await db.exec(sql('forward.review.sql'));
    assert.deepEqual(normalize(await capture(db)), normalize(expected), 'full final replay metadata');
    assert.deepEqual(await seals(), firstSeals, 'no new rowtype/OID-dependent difference');
    await db.exec('COMMIT');
    assert.deepEqual(normalize(await capture(db)), normalize(expected), 'independent postCOMMIT full capture');
    await db.exec(sql('readback.sql', false));
    // Leave this fixture baseline exact795 for independent negative tests.
    await db.exec(sql('rollback.sql', false));
    assert.deepEqual(normalize(await capture(db)), normalize(beforeCapture));
    proof.cases.push({ case: 'fullRoundtrip', functionCounts: [795,797,795,795,797,795], fullMetadata: true,
      exactRollbackDefinitionsAndAcl: true, actualPostCommit: true, sourceReady: false, allFourBindingsNull: true });
  } catch (error) { await db.exec('ROLLBACK');throw error; }
});

test('preflight denies wrong target, any routine metadata or ACL drift, unknown routine and relation drift', async () => {
  const cases = [
    ["UPDATE uskoci_lab.environment_marker SET project_ref='leqcwgzvjsxugfgzdmth'", /R10_FOLLOWUP_WRONG_TARGET/],
    ['ALTER FUNCTION public.rpc_accept_legal_bundle(text) COST 101', /R10_FOLLOWUP_FULL_ROUTINE_METADATA_DRIFT/],
    ['GRANT EXECUTE ON FUNCTION private.retention_ai_candidate(uuid) TO authenticated', /R10_FOLLOWUP_FULL_ROUTINE_METADATA_DRIFT/],
    ["CREATE FUNCTION private.unreviewed_extra() RETURNS boolean LANGUAGE sql AS 'SELECT true'", /R10_FOLLOWUP_FULL_ROUTINE_METADATA_DRIFT/],
    ['ALTER TABLE public.account_legal_acceptance_events ADD COLUMN unreviewed_extra text', /R10_FOLLOWUP_RELATIONAL_PREIMAGE_DRIFT/],
  ];
  for (const [mutation, expected] of cases) {
    await db.exec('BEGIN');
    try { await db.exec(mutation);await assert.rejects(db.exec(sql('preflight.sql')), expected); }
    finally { await db.exec('ROLLBACK'); }
  }
  proof.cases.push({case:'negativeAdmission', rejected:cases.length});
});

test('projector refuses a different795 source, missing field, duplicate/unknown successor and lost AI readiness branch', async () => {
  const before = await capture(db);
  const copy = x => JSON.parse(JSON.stringify(x));
  let bad = copy(before);bad.catalog_sections.function_inventory[0].cost += 1;
  assert.throws(() => projectExpectedCapture(bad, preimage, delta));
  bad = copy(before);delete bad.function_definitions.find(row => row.schema === 'private').definition;
  assert.throws(() => projectExpectedCapture(bad, preimage, delta));
  let wrong = copy(delta);wrong.functions[0].after.name = 'unreviewed_extra';
  assert.throws(() => projectExpectedCapture(before, preimage, wrong));
  wrong = copy(delta);wrong.functions[0] = wrong.functions[1];
  assert.throws(() => projectExpectedCapture(before, preimage, wrong));
  wrong = copy(delta);wrong.functions = wrong.functions.filter(x => x.after.name !== 'retention_ai_source_ready');
  assert.throws(() => projectExpectedCapture(before, preimage, wrong));
  proof.cases.push({case:'projectorNegative',rejected:5});
});
