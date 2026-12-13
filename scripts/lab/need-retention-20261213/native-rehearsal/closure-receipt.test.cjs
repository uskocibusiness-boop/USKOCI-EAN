'use strict';
// Actual closure command/executor regression over the qualified 797 business
// source. PGlite platform tables represent Auth/Storage metadata only. This does
// not replace native HTTP deletion, GoTrue, or post-fixture catalog evidence.
const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { database, statements, definition, candidateSources, sha256 } = require('../fixtures/database.cjs');
const { retentionReceiptBaselineSQL, admitRetentionReceiptBaseline, terminalRetentionClosureReadbackSQL,
  assertTerminalRetentionClosureReadback } = require('../../final-runtime-20261211/lifecycle/local-http-media.cjs');

const root = path.resolve(__dirname, '../../../..');
const archive = path.join(root, 'scripts/lab/fresh-install-20261211/ci/run-49153325199/proofs/isolated-candidate-application.sql');
const archivedSha256 = 'd544cbc36d37d6b07058cc6b7851618fef05f1ddf75e1b02d2aadfdfef085547';
const baseline = process.env.USKOCI_CLOSURE_RECEIPT_BASELINE === '1';
assert.ok([undefined, '1'].includes(process.env.USKOCI_CLOSURE_RECEIPT_BASELINE), 'explicit immutable RED mode only');
const reviewedChanges = new Set(['private.closure_redaction_patch_v5', 'private.closure_taxonomy_patch_v1']);
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = id(9101), N = id(9201), S = id(9301), ASSET = id(9401), ADMISSION = id(9501), BATCH = id(9502);
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const body = sql => sql.match(/\bAS (\$(?:function|procedure)\$)([\s\S]*?)\1/)[2];
const name = sql => sql.match(/^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) ([^(]+)/)[1];
const marker = { erasedBy: 'AF-D22' };
const proof = { scope: 'EXACT_797_RELATIONAL_SOURCE_NOT_NATIVE_HTTP_PROOF',
  mode: baseline ? 'IMMUTABLE_4316_BASELINE_RED' : 'REVIEWED_TWO_HELPER_SUCCESSOR',
  originalRun: 49153325199, originalApplicationSha256: archivedSha256, cases: [],
  boundaries: { hostedMutation: false, externalCalls: false, businessFunctionStubs: false,
    platform: 'Existing PGlite Auth/Storage tables and fail-closed PostGIS seams',
    authDeletion: 'Explicit synthetic metadata seam, then actual completion and finalization RPCs',
    storageAction: 'Explicit already-VERIFIED metadata fixture; no physical absence claim' } };
let db;
const value = async (sql, args = []) => (await db.query(sql, args)).rows[0]?.value;
const call = (fn, args = []) => value(`SELECT ${fn}(${args.map((_, i) => '$' + (i + 1)).join(',')}) value`, args);
const document = async sql => Object.values((await db.query(sql)).rows[0])[0];

before(async () => {
  const original = fs.readFileSync(archive);
  assert.equal(sha256(original), archivedSha256, 'immutable original native source');
  const originalSQL = original.toString('utf8');
  const originalFunctions = statements(originalSQL).filter(s => /^CREATE OR REPLACE (?:FUNCTION|PROCEDURE) /.test(s));
  assert.equal(originalFunctions.length, 797);
  const current = candidateSources();
  db = await database();
  const expected = new Map(originalFunctions.map(s => [name(s) + ':' + md5(body(s)), true]));
  const deltas = [];
  for (const routine of reviewedChanges) {
    const previous = definition(originalSQL, routine);
    const next = current.manifest.changed.find(r => r.signature.startsWith(routine + '('));
    assert.ok(next?.afterDefinition, 'reviewed manifest definition for ' + routine);
    assert.equal(md5(body(next.afterDefinition)), next.afterBodyMd5);
    assert.notEqual(next.afterBodyMd5, md5(body(previous)), 'the regression requires the reviewed successor');
    if (baseline) await db.exec(previous);
    else {
      expected.delete(routine + ':' + md5(body(previous)));
      expected.set(routine + ':' + next.afterBodyMd5, true);
    }
    deltas.push({ name: routine, beforeBodyMd5: md5(body(previous)), afterBodyMd5: next.afterBodyMd5 });
  }
  const actual = (await db.query(`SELECT n.nspname||'.'||p.proname||':'||md5(p.prosrc) value
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname IN('public','private','rls_private') ORDER BY 1`)).rows.map(r => r.value);
  assert.equal(actual.length, 797);
  assert.deepEqual(actual, [...expected.keys()].sort(), 'only the two reviewed closure helpers differ from the exact 797 source');
  proof.exactApplicationBodies = 797;
  proof.reviewedDeltas = deltas;
  proof.manifestSha256 = current.manifestSha256;
  // Managed Auth columns used by the unchanged complete/finalize RPCs. These
  // tables are platform fixture seams, never replacement business functions.
  await db.exec(`ALTER TABLE auth.users ADD COLUMN encrypted_password text DEFAULT '',
    ADD COLUMN confirmation_token text DEFAULT '', ADD COLUMN recovery_token text DEFAULT '',
    ADD COLUMN email_change_token_current text DEFAULT '', ADD COLUMN email_change_token_new text DEFAULT '',
    ADD COLUMN phone_change_token text DEFAULT '';
    CREATE TABLE auth.mfa_factors(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id));
    CREATE TABLE auth.one_time_tokens(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id));
    CREATE TABLE auth.webauthn_credentials(id uuid PRIMARY KEY,user_id uuid REFERENCES auth.users(id));`);
});

after(async () => {
  if (db) await db.close();
  if (process.env.USKOCI_CLOSURE_RECEIPT_PROOF) {
    assert.ok(path.isAbsolute(process.env.USKOCI_CLOSURE_RECEIPT_PROOF));
    fs.writeFileSync(process.env.USKOCI_CLOSURE_RECEIPT_PROOF, JSON.stringify(proof, null, 2) + '\n');
  }
});
beforeEach(async () => {
  await db.exec("BEGIN; SET LOCAL uskoci.r01.bootstrap='LOCAL_ONLY';");
  await db.exec(fs.readFileSync(path.join(__dirname, '../fixtures/policy.sql'), 'utf8'));
  await db.exec(fs.readFileSync(path.join(__dirname, '../fixtures/scenario-setup.sql'), 'utf8'));
  await db.exec(`SELECT pg_temp.o10_enable_source();
    INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,private.closure_source_digest_v5());`);
});
afterEach(async () => { await db.exec('ROLLBACK'); });

async function prepareRetention(mode) {
  await call('pg_temp.o10_account', [A]);
  await db.query('INSERT INTO auth.sessions(id,user_id) VALUES($1,$2)', [S, A]);
  await call('pg_temp.o10_need', [N, A]);
  await db.query("SELECT pg_temp.o10_terminal($1,clock_timestamp()-interval '31 days')", [N]);
  await call('pg_temp.o10_auth', [A, 'service_role']);
  const claim = await call('public.rpc_claim_retention_job', [A]);
  assert.equal(claim.kind, 'CLAIMED'); assert.equal(claim.dataset, 'NEED_TERMINAL_UNAGREED');
  const purged = await call('public.rpc_execute_retention_job', [claim.jobId, claim.attemptId]);
  assert.equal(purged.status, 'SUCCEEDED'); assert.equal(purged.deletedNeed, true);
  const expected = admitRetentionReceiptBaseline(await document(retentionReceiptBaselineSQL(A)), A);
  if (mode === 'markerSuperset') {
    await db.query(`UPDATE private.retention_jobs SET source_scope=NULL,
      result=jsonb_build_object('erasedBy','AF-D22','privatePayload','Synthetic private text',
        'objectPath',$2::text) WHERE id=$1`, [claim.jobId, `${A}/v5/${ASSET}/${'a'.repeat(64)}.jpg`]);
  }
  if (mode === 'taxonomySuperset') {
    // The digests already equal the legitimate erasure digest. A changed hash
    // cannot accidentally force the UPDATE and hide the JSON containment bug.
    await db.query(`WITH fixture AS (SELECT $1::uuid account,$2::uuid admission,$3::uuid batch), hashes AS (
      SELECT *,encode(extensions.digest('AF-D22:F01:private.work_taxonomy_admissions_v1:'||admission::text,'sha256'),'hex') ah,
       encode(extensions.digest('AF-D22:F01:private.work_taxonomy_review_batches_v1:'||batch::text,'sha256'),'hex') bh FROM fixture)
      INSERT INTO private.work_taxonomy_admissions_v1(id,request_key,owner_account_id,purpose,source_review_id,
        source_review_digest,plan,plan_digest,catalog_version,catalog_fingerprint,status,approved_at,committed_at,result,expires_at)
      SELECT admission,admission,account,'WORKER_CAPABILITY',admission,ah,
        '{"privateText":"Synthetic admission plan"}',ah,1,repeat('f',32),'COMMITTED',clock_timestamp(),clock_timestamp(),
        '{"erasedBy":"AF-D22","privatePayload":"Synthetic admission result"}',clock_timestamp()+interval '1 hour' FROM hashes`,
    [A, ADMISSION, BATCH]);
    await db.query(`WITH fixture AS (SELECT $1::uuid account,$2::uuid batch), hashes AS (
      SELECT *,encode(extensions.digest('AF-D22:F01:private.work_taxonomy_review_batches_v1:'||batch::text,'sha256'),'hex') h FROM fixture)
      INSERT INTO private.work_taxonomy_review_batches_v1(id,owner_account_id,request_key,purpose,source_review_id,
        review_digest,plans_digest,plans,catalog_version,result)
      SELECT batch,account,batch,'WORKER_CAPABILITY',batch,h,h,'[{"privateText":"Synthetic batch plan"}]',1,
        '{"erasedBy":"AF-D22"}' FROM hashes`, [A, BATCH]);
  }
  // Exact final action metadata is disposable input. Actual physical Storage
  // deletion was independently observed in native run 49153325199.
  await db.query(`INSERT INTO private.retention_storage_actions(job_id,account_id,asset_id,bucket,object_path,
    state,first_dispatched_at,dispatched_at,verified_at)
    VALUES($1,$2,$3,'profile-media',$4,'VERIFIED',clock_timestamp(),clock_timestamp(),clock_timestamp())`,
  [claim.jobId, A, ASSET, `${A}/v5/${ASSET}/${'b'.repeat(64)}.jpg`]);
  return { claim, expected };
}

async function redactAccount() {
  await db.query("SELECT set_config('request.jwt.claims',$1,true)",
    [JSON.stringify({ sub: A, role: 'authenticated', session_id: S })]);
  await call('public.rpc_prepare_account_closure', [A, 0, crypto.randomUUID()]);
  const reviewed = await call('public.rpc_review_account_closure_execution', [A]);
  assert.equal(reviewed.ready, true);
  const started = await call('public.rpc_start_account_closure_execution',
    [A, reviewed.requestId, reviewed.revision, crypto.randomUUID(), reviewed.policySha256]);
  assert.equal(started.state, 'EXECUTING');
  await call('pg_temp.o10_auth', [A, 'service_role']);
  const action = await call('public.rpc_claim_account_closure_action_service', [A, started.generation]);
  assert.equal(action.kind, 'RELATIONAL_REDACT');
  assert.equal((await call('public.rpc_dispatch_account_closure_action_service',
    [A, started.generation, action.actionId, action.attemptId])).admitted, true);
  let result, iterations = 0;
  do {
    assert.ok(++iterations <= 150, 'bounded real redaction progress');
    result = await call('public.rpc_redact_account_closure_step_service',
      [A, started.generation, action.actionId, action.attemptId]);
  } while (result.state !== 'VERIFIED');
  assert.equal(await value('SELECT count(*)::int value FROM private.closure_redaction_certificate_v5'), 0);
  return { started, iterations };
}

async function finishWithExplicitAuthMetadata(started) {
  const action = await call('public.rpc_claim_account_closure_action_service', [A, started.generation]);
  assert.equal(action.kind, 'AUTH_IDENTITY_ERASE');
  assert.equal((await call('public.rpc_dispatch_account_closure_action_service',
    [A, started.generation, action.actionId, action.attemptId])).admitted, true);
  await db.query(`UPDATE auth.users SET deleted_at=clock_timestamp(),email=NULL,phone=NULL,
    raw_user_meta_data='{}',raw_app_meta_data='{}' WHERE id=$1`, [A]);
  await db.query('DELETE FROM auth.sessions WHERE user_id=$1', [A]);
  assert.equal((await call('public.rpc_complete_account_closure_action_service',
    [A, started.generation, action.actionId, action.attemptId, 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED'])).state, 'VERIFIED');
  const finished = await call('public.rpc_finalize_account_closure_service', [A, started.generation]);
  assert.equal(finished.state, 'CLOSED');
  assert.deepEqual(await call('public.rpc_finalize_account_closure_service', [A, started.generation]), finished);
}

async function readback(expected) {
  return document(`SELECT (${terminalRetentionClosureReadbackSQL(expected)})
    ||jsonb_build_object('storageObjects',(SELECT count(*) FROM storage.objects))`);
}

for (const mode of ['ordinaryResult', 'markerSuperset', 'taxonomySuperset']) {
  test('actual R10 executor erases private payload and retains exact opaque receipt: ' + mode, { timeout: 180000 }, async () => {
    const { claim, expected } = await prepareRetention(mode);
    const { started, iterations } = await redactAccount();
    const row = await value('SELECT to_jsonb(j) value FROM private.retention_jobs j WHERE id=$1', [claim.jobId]);
    const observed = { mode, actualPrepareReviewStartClaimDispatchRedact: true, iterations,
      sourceScopeNull: row.source_scope === null, mutationCertificateNull: row.mutation_certificate === null,
      exactResultMarker: JSON.stringify(row.result) === JSON.stringify(marker), resultFields: Object.keys(row.result).sort(),
      storageActions: await value('SELECT count(*)::int value FROM private.retention_storage_actions') };
    proof.cases.push(observed); // Preserve a RED observation before its assertion.
    assert.deepEqual(row.result, marker, 'actual R10 must replace the entire private result, including a marker superset');
    assert.equal(row.source_scope, null); assert.equal(row.mutation_certificate, null);
    if (mode === 'taxonomySuperset') {
      const admission = (await db.query('SELECT plan,result FROM private.work_taxonomy_admissions_v1 WHERE id=$1', [ADMISSION])).rows[0];
      const batch = (await db.query('SELECT plans,result FROM private.work_taxonomy_review_batches_v1 WHERE id=$1', [BATCH])).rows[0];
      observed.taxonomy = { admissionPlanEmpty: Object.keys(admission.plan).length === 0,
        admissionResultExact: JSON.stringify(admission.result) === JSON.stringify(marker),
        batchPlansEmpty: batch.plans.length === 0, batchResultExact: JSON.stringify(batch.result) === JSON.stringify(marker) };
      assert.deepEqual(admission.plan, {}, 'actual R10 must remove nested admission plan content');
      assert.deepEqual(admission.result, marker);
      assert.deepEqual(batch.plans, [], 'actual R10 must remove every old batch plan');
      assert.deepEqual(batch.result, marker);
    }
    await finishWithExplicitAuthMetadata(started);
    const final = await readback(expected);
    observed.final = final;
    assertTerminalRetentionClosureReadback(final);
    assert.deepEqual(await call('public.rpc_execute_retention_job', [claim.jobId, claim.attemptId]),
      { ...marker, idempotentReplay: true }, 'same-attempt receipt replay cannot revive erased work');
    if (mode === 'ordinaryResult') {
      const controls = [
        ['dirtyResult', "UPDATE private.retention_jobs SET result=result||'{\"privatePayload\":\"Synthetic residue\"}'::jsonb WHERE id=$1"],
        ['dirtyScope', "UPDATE private.retention_jobs SET source_scope='{\"oldPrivate\":\"Synthetic scope\"}' WHERE id=$1"],
        ['changedAttemptIdentity', 'UPDATE private.retention_jobs SET attempt_number=attempt_number+1 WHERE id=$1'],
        ['missingReceipt', 'DELETE FROM private.retention_jobs WHERE id=$1'],
      ];
      observed.strictReadbackNegativeControls = [];
      for (const [label, sql] of controls) {
        await db.exec('SAVEPOINT negative_readback');
        await db.query(sql, [claim.jobId]);
        const dirty = await readback(expected);
        assert.throws(() => assertTerminalRetentionClosureReadback(dirty), /LOCAL_TERMINAL_RETENTION_CLOSURE_RESIDUE/, label);
        observed.strictReadbackNegativeControls.push({ name: label, rejected: true });
        await db.exec('ROLLBACK TO SAVEPOINT negative_readback; RELEASE SAVEPOINT negative_readback');
      }
    }
    observed.status = 'PASS';
  });
}
