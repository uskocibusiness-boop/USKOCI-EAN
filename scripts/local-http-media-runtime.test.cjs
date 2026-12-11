'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { localURL, validateRuntime, initialSQL, qualificationInputSQL, businessSQL, png } = require('./lab/final-runtime-20261211/lifecycle/local-http-media.cjs');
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
  assert.match(preflight, /sourceMd5/);
  assert.match(fixture, /LIFECYCLE_STRUCTURAL_OR_SEAL_FIXTURE_FAILED/);
  assert.match(fixture, /LIFECYCLE_SOURCE_BINDING_MISMATCH_ACCEPTED/);
  assert.match(fixture, /FINAL_POLICY_HASH_DRIFT_ACCEPTED/);
  assert.match(fixture, /'hostedActivation',false,'legalApproval',false/);
  assert.doesNotMatch(fixture, /(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+(?:auth\.|storage\.)/i);
  assert.doesNotMatch(fixture, /(?:INSERT\s+INTO|UPDATE)\s+private\.closure_(?:redaction_certificate|actions|redaction_steps)_v5/i);
  assert.doesNotMatch(fixture, /disable\s+trigger|session_replication_role|storage\.allow_delete_query/i);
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
