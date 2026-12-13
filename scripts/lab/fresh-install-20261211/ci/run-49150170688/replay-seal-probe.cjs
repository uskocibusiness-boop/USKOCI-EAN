'use strict';
// Local PGlite reproduction of replay identity only. Not a native PASS.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = '/workspace/scratch/06877eab8578/worktrees/retention-native-integration';
const pkg = path.join(root, 'scripts/lab/need-retention-20261213');
const { database, applyCandidate, candidateSources } = require(path.join(pkg, 'fixtures/database.cjs'));
const { capture } = require(path.join(pkg, 'fixtures/derive-catalog.cjs'));
const { canonical, digest } = require(path.join(pkg, 'fixtures/catalog-projector.cjs'));
const normalize = input => {
  const value = structuredClone(input);
  for (const key of ['captured_at', 'transaction_read_only', 'normalized_sections']) delete value[key];
  return value;
};
async function observe(db) {
  const seals = (await db.query(`SELECT private.closure_schema_digest_v5_139() AS schema_digest,
    private.closure_erasure_program_digest_v5() AS erasure_digest,
    private.closure_source_digest_v5() AS source_digest,
    private.retention_ai_source_ready() AS readiness`)).rows[0];
  const types = (await db.query(`SELECT c.oid::text AS table_oid,c.reltype::text AS composite_oid
    FROM pg_class c WHERE c.oid='private.retention_storage_actions'::regclass`)).rows[0];
  const routines = (await db.query(`SELECT p.oid::regprocedure::text AS signature,
    p.proargtypes::text AS raw_args,p.prorettype::text AS raw_result,md5(p.prosrc) AS body_md5
    FROM pg_proc p WHERE p.pronamespace='private'::regnamespace
    AND ('private.retention_storage_actions'::regtype::oid=ANY(p.proargtypes::oid[])
      OR p.prorettype='private.retention_storage_actions'::regtype)
    ORDER BY p.oid::regprocedure::text`)).rows;
  return { seals, types, routines, metadata: normalize(await capture(db)) };
}
(async () => {
  const input = candidateSources();
  const db = await database({ overlay: false });
  try {
    await db.exec('BEGIN; SAVEPOINT exact_before');
    await applyCandidate(db, input);
    const first = await observe(db);
    await db.exec('ROLLBACK TO SAVEPOINT exact_before');
    await applyCandidate(db, input);
    const replay = await observe(db);
    assert.equal(canonical(first.metadata), canonical(replay.metadata), 'full normalized catalog remains identical');
    assert.equal(first.seals.schema_digest, replay.seals.schema_digest);
    assert.notEqual(first.types.composite_oid, replay.types.composite_oid);
    assert.notEqual(first.seals.erasure_digest, replay.seals.erasure_digest);
    assert.notEqual(first.seals.source_digest, replay.seals.source_digest);
    assert.equal(first.seals.readiness, false);
    assert.equal(replay.seals.readiness, false);
    assert.deepEqual(first.routines.map(({ raw_args, raw_result, ...r }) => r),
      replay.routines.map(({ raw_args, raw_result, ...r }) => r));
    const proof = { status: 'SOURCE_REPRODUCED_NOT_NATIVE_PROOF',
      sourceSha: 'f99bba0f0546f14cbe2cd136a1949005e49b2220',
      retentionManifestSha256: input.manifestSha256,
      mechanism: 'savepoint replay reallocates new table composite OID, which is included as numeric proargtypes in the unchanged erasure digest',
      fullNormalizedCatalogEqual: true, metadataSha256: digest(first.metadata),
      first: { seals: first.seals, types: first.types, routines: first.routines },
      replay: { seals: replay.seals, types: replay.types, routines: replay.routines } };
    fs.writeFileSync(path.join(__dirname, 'replay-seal-probe.json'), JSON.stringify(proof, null, 2) + '\n');
    console.log(JSON.stringify(proof, null, 2));
    await db.exec('ROLLBACK');
  } finally { await db.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
