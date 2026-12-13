'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { localURL, validateRuntime, admitCohort, reviewedCohort, initialSQL, qualificationInputSQL,
  restorationSQL, businessSQL, png } = require('./lab/final-runtime-20261211/lifecycle/local-http-media.cjs');
const { exportCohortNames } = require('./lab/final-runtime-20261211/lifecycle/local-http-export.cjs');
const revision = 'a'.repeat(40);
// Deliberately unsigned, non-network parser inputs. No credential is read.
const token = role => ['e30', Buffer.from(JSON.stringify({ role, ref: 'supabase-ref', iss: 'supabase-demo' })).toString('base64url'), 'unit-test-not-a-signature'].join('.');
const valid = () => ({ schemaVersion: 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1', apiUrl: 'http://127.0.0.1:54321',
  databaseUrl: 'postgresql://postgres:unit-test-password@127.0.0.1:54322/postgres', anonKey: token('anon'), serviceRoleKey: token('service_role'), stackId: 'isolated-local-test', sourceSha: revision });

test('local qualification accepts literal loopback only; URL normalization never turns an unapproved address into authority', () => {
  for (const host of ['127.0.0.1', 'localhost', '[::1]']) {
    assert.equal(localURL(`http://${host}:54321`).hostname, host);
    assert.equal(localURL(`postgresql://postgres:local-password@${host}:54322/postgres`, true).pathname, '/postgres');
  }
  for (const value of ['https://fvyqqudqvizjrxaflhex.supabase.co', 'https://leqcwgzvjsxugfgzdmth.supabase.co',
    'http://127.1:54321', 'http://2130706433:54321', 'http://0x7f000001:54321', 'http://localhost.evil.invalid',
    'http://127.0.0.1.evil.invalid', 'http://user:secret@127.0.0.1', 'http://127.0.0.1/path',
    'http://127.0.0.1?host=elsewhere', 'http://127.0.0.1#local', 'http://127.0.0.1:65536']) {
    assert.throws(() => localURL(value), /^Error: LOCAL_RUNTIME_/);
  }
  for (const value of ['postgresql://postgres:secret@remote.invalid/postgres', 'postgresql://postgres:secret@127.1/postgres',
    'postgresql://postgres:secret@127.0.0.1/production', 'postgresql://other:secret@127.0.0.1/postgres',
    'postgresql://postgres:secret@127.0.0.1/postgres?host=remote.invalid', 'postgresql://postgres@127.0.0.1/postgres']) {
    assert.throws(() => localURL(value, true), /^Error: LOCAL_RUNTIME_/);
  }
});

test('runtime source, purpose and roles cannot be substituted with hosted fixture keys', () => {
  assert.equal(validateRuntime(valid(), revision).api.origin, 'http://127.0.0.1:54321');
  assert.throws(() => validateRuntime({ ...valid(), sourceSha: 'b'.repeat(40) }, revision), /SOURCE_SHA_MISMATCH/);
  assert.throws(() => validateRuntime({ ...valid(), schemaVersion: 'HOSTED_LAB' }, revision), /SCHEMA_INVALID/);
  assert.throws(() => validateRuntime({ ...valid(), anonKey: token('service_role') }, revision), /WRONG_ROLE_KEY/);
  for (const ref of ['fvyqqudqvizjrxaflhex', 'leqcwgzvjsxugfgzdmth']) {
    const hosted = ['e30', Buffer.from(JSON.stringify({ role: 'service_role', ref })).toString('base64url'), 'unit-test-not-a-signature'].join('.');
    assert.throws(() => validateRuntime({ ...valid(), serviceRoleKey: hosted }, revision), /HOSTED_OR_WRONG_ROLE_KEY/);
  }
});

test('cross-request test input preserves complete R10 predicate and explicit scope without manufacturing identities, Storage absences or redaction receipts', () => {
  const preflight = initialSQL(), fixture = qualificationInputSQL();
  assert.match(preflight, /LOCAL_QUALIFICATION_COHORT_DRIFT/);
  assert.match(preflight, /LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN/);
  assert.match(preflight, /body_md5/);
  assert.match(preflight, /pinned_definition_md5/);
  assert.match(preflight, /p\.prosecdef/);
  assert.match(preflight, /p\.proconfig/);
  assert.match(fixture, /LIFECYCLE_STRUCTURAL_OR_SEAL_FIXTURE_FAILED/);
  assert.match(fixture, /LIFECYCLE_SOURCE_BINDING_MISMATCH_ACCEPTED/);
  assert.match(fixture, /FINAL_POLICY_HASH_DRIFT_ACCEPTED/);
  assert.match(fixture, /OWN_ACCOUNT_V5_20/);
  assert.doesNotMatch(fixture, /OWN_ACCOUNT_V5_19/);
  assert.ok(fixture.includes(reviewedCohort().syntheticFixture.expectedSourceSha256));
  assert.match(fixture, /'hostedActivation',false,'legalApproval',false/);
  assert.doesNotMatch(fixture, /(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+(?:auth\.|storage\.)/i);
  assert.doesNotMatch(fixture, /(?:INSERT\s+INTO|UPDATE)\s+private\.closure_(?:redaction_certificate|actions|redaction_steps)_v5/i);
  assert.doesNotMatch(fixture, /disable\s+trigger|session_replication_role|storage\.allow_delete_query/i);
});

test('HTTP cohort uses the reviewed current generation objects and rejects metadata or source substitution', () => {
  const directory = path.join(__dirname, 'lab/fresh-install-20261211/source');
  const bytes = fs.readFileSync(path.join(directory, 'runtime-http-cohort.json'));
  const review = JSON.parse(fs.readFileSync(path.join(directory, 'reviewed-source.json'), 'utf8'));
  const manifest = JSON.parse(fs.readFileSync(path.join(directory, 'current-generation-manifest.json'), 'utf8'));
  const cohort = admitCohort(bytes, review, manifest);
  const packageJson = name => JSON.parse(fs.readFileSync(path.join(__dirname, 'lab', name, 'manifest.json'), 'utf8'));
  const main = packageJson('final-runtime-20261211'), closure = packageJson('final-runtime-20261211/lifecycle'), overflow = packageJson('export-outcome-20261211');
  const selected = new Set(['private.retention_ai_source_ready', 'private.data_export_policy_binding',
    ...['changedFunctions', 'preservedFunctions', 'cohortFunctions'].flatMap(kind => main[kind].map(row => row.signature.split('(')[0])),
    ...closure.after.map(row => row.signature.split('(')[0]), overflow.changed.signature.split('(')[0]]);
  // The historical captured cohort remains honest until real SQL application
  // and capture. Once multipart is present, require the complete new selection.
  if (cohort.functions.some(row => ['data_export_part_document', 'rpc_record_data_export_part'].includes(row.name)))
    for (const name of exportCohortNames()) selected.add(name);
  assert.deepEqual([...new Set(cohort.functions.map(row => row.schema + '.' + row.name))].sort(), [...selected].sort());
  assert.ok(cohort.functions.some(row => row.name === 'rpc_group_media_upload_service_v5'));
  assert.throws(() => admitCohort(Buffer.from('{}'), review, manifest), /COHORT_SOURCE_HASH_MISMATCH/);
  for (const change of [row => { row.owner = 'authenticated'; }, row => { row.body_md5 = '0'.repeat(32); },
    row => { row.acl = '{=X/postgres}'; }, row => { row.settings = ['search_path=public']; }]) {
    const changed = structuredClone(cohort); change(changed.functions[0]);
    const changedBytes = Buffer.from(JSON.stringify(changed));
    const repinned = structuredClone(review);
    repinned.files['runtime-http-cohort.json'] = crypto.createHash('sha256').update(changedBytes).digest('hex');
    assert.throws(() => admitCohort(changedBytes, repinned, manifest), /COHORT_OBJECT_MISMATCH/);
  }
});

test('retained local qualification reopens the same predicate without changing retained policy or source bindings', () => {
  const preflight = initialSQL(true), fixture = qualificationInputSQL(true);
  assert.match(preflight, /LOCAL_QUALIFICATION_RETAINED_COMPLETED_FIXTURE_REQUIRED/);
  assert.match(preflight, /LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN/);
  assert.match(preflight, /LOCAL_QUALIFICATION_COHORT_DRIFT/);
  assert.match(preflight, /state='CLOSED'\)<>5/);
  assert.match(preflight, /sha256=private\.closure_source_digest_v5\(\)/);
  assert.match(preflight, /retention_ai_source_ready\(\) IS DISTINCT FROM false/);
  assert.match(fixture, /sha256=s/);
  assert.match(fixture, /LIFECYCLE_STRUCTURAL_OR_SEAL_FIXTURE_FAILED/);
  assert.match(fixture, /LIFECYCLE_SOURCE_BINDING_MISMATCH_ACCEPTED/);
  assert.match(fixture, /ROLLBACK TO SAVEPOINT seal_negative/);
  assert.doesNotMatch(fixture, /INSERT INTO private\.(?:closure_erasure_source_v5|retention_policy|legal_document)/);
  assert.doesNotMatch(fixture, /(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+(?:auth\.|storage\.)/i);
  assert.throws(() => initialSQL('retained'), /FIXTURE_MODE_INVALID/);
  assert.throws(() => qualificationInputSQL('retained'), /FIXTURE_MODE_INVALID/);
});

test('local fixture restoration accepts only the exact captured readiness definition and checks cohort and real seals', () => {
  const source = fs.readFileSync(path.join(__dirname, 'lab/fresh-install-20261211/source/current-application.sql'), 'utf8');
  const stored = source.match(/CREATE OR REPLACE FUNCTION private\.retention_ai_source_ready\(\)[\s\S]*?AS \$function\$[\s\S]*?\$function\$;\n/)[0];
  // pg_get_functiondef includes its final newline but no statement semicolon.
  const definition = stored.replace(/\$function\$;\n$/, '$function$\n');
  const input = { definition, sourceSha256: 'a'.repeat(64), erasureSha256: 'b'.repeat(64) };
  const restore = restorationSQL(input);
  assert.match(restore, /LOCAL_APPLICATION_SOURCE_RESTORED/);
  assert.match(restore, /LOCAL_QUALIFICATION_COHORT_DRIFT/);
  assert.match(restore, /retention_ai_source_ready\(\) IS DISTINCT FROM false/);
  assert.match(restore, /LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN/);
  assert.doesNotMatch(restore, /DELETE FROM private\.(?:retention_policy|closure_)/);
  for (const changed of [{ definition: definition.replace('count(*)=7', 'count(*)>0') },
    { definition: definition + '\nSELECT true;' }, { sourceSha256: 'unknown' }, { erasureSha256: null }]) {
    assert.throws(() => restorationSQL({ ...input, ...changed }), /ORIGINAL_DEFINITION_MISMATCH/);
  }
});

test('business fixture consumes real Auth-created IDs and keeps actual selection activation units and known scope authorship', () => {
  const actors = Object.fromEntries(['requester', 'photo', 'voice', 'outsider', 'retention'].map(name => [name, { id: crypto.randomUUID() }]));
  const fixture = businessSQL(actors, crypto.randomUUID());
  assert.match(fixture.source, /'executionScope','REMOTE','scope_note',''/);
  assert.match(fixture.source, /worker,worker_profile,slots,0,'SATISFIED'/);
  assert.match(fixture.source, /SET CONSTRAINTS ALL IMMEDIATE/);
  assert.doesNotMatch(fixture.source, /00000000-0000-4000-8000-00000000bb/);
  assert.doesNotMatch(fixture.source, /(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+(?:auth\.|storage\.)/i);
  const bytes = png(); assert.equal(bytes.subarray(0, 8).toString('hex'), '89504e470d0a1a0a');
  assert.equal(bytes.readUInt32BE(16), 24); assert.equal(bytes.readUInt32BE(20), 24);
});
