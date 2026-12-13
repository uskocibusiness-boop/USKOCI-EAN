'use strict';

// Exact-source relational replay regression. PGlite supplies the PostgreSQL
// catalog/OID behavior; this does not attest native PG17 or hosted execution.
const { test, before, after, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { database, applyCandidate, candidateSources } = require('../fixtures/database.cjs');
const { capture } = require('../fixtures/derive-catalog.cjs');
const { canonical } = require('../fixtures/catalog-projector.cjs');

const root = path.resolve(__dirname, '../../../..');
const signatures = [
  'private.retention_storage_authorized(private.retention_jobs,private.retention_storage_actions)',
  'private.retention_storage_document(private.retention_storage_actions,private.retention_jobs)',
];
const clone = value => structuredClone(value);
const hash = text => crypto.createHash('sha256').update(text, 'utf8').digest('hex');
const normalized = value => {
  const result = clone(value);
  for (const field of ['captured_at', 'transaction_read_only', 'normalized_sections']) delete result[field];
  return result;
};
let db, first, final, firstCatalog, finalCatalog;

function renderHelpers(expected) {
  const code = `import importlib.util,json,sys
from pathlib import Path
p=Path('scripts/lab/need-retention-20261213/native-rehearsal/harness.py')
s=importlib.util.spec_from_file_location('retention_replay_under_test',p)
m=importlib.util.module_from_spec(s);sys.modules[s.name]=m;s.loader.exec_module(m)
sys.stdout.write(m.seal_input_helpers(json.load(sys.stdin)))`;
  const process = spawnSync('python3', ['-c', code], { cwd: root,
    input: JSON.stringify(expected), encoding: 'utf8', maxBuffer: 4 * 1024 * 1024 });
  assert.equal(process.status, 0, process.stderr);
  return process.stdout;
}

before(async () => {
  const source = candidateSources();
  db = await database({ overlay: false });
  const baseline = await capture(db);
  const expected = { function_definitions: baseline.function_definitions.map(row => {
    const change = source.manifest.changed.find(item => item.signature === `${row.schema}.${row.name}()`);
    return change ? { ...row, definition: change.afterDefinition } : row;
  }) };
  const helpers = renderHelpers(expected);
  const prior = fs.readFileSync(path.join(root,
    'scripts/lab/export-parts-20261213/native-rehearsal/session-helpers.sql'), 'utf8');
  // The exact existing seal reader is reused. No target/metadata admission
  // or application policy/hold/source function is replaced by a test stub.
  const sealReader = prior.slice(prior.indexOf('CREATE FUNCTION pg_temp.wi70_seal()'),
    prior.indexOf('CREATE FUNCTION pg_temp.wi70_assert_seal('));
  await db.exec('BEGIN');
  assert.equal((await db.query("SELECT to_regclass('private.retention_storage_actions') AS value")).rows[0].value, null);
  assert.equal((await db.query("SELECT current_setting('check_function_bodies') AS value")).rows[0].value, 'on');
  // Match native ordering: compile on the actual 771 preimage with no new
  // table yet, then retain the SAME helpers/cached plans through rollback.
  await db.exec(sealReader + helpers);
  await db.exec('SAVEPOINT exact_before');
  await applyCandidate(db, source);
  firstCatalog = normalized(await capture(db));
  first = (await db.query('SELECT pg_temp.retention_seal_observation() AS value')).rows[0].value;
  await db.exec('ROLLBACK TO SAVEPOINT exact_before');
  await applyCandidate(db, source);
  finalCatalog = normalized(await capture(db));
  final = (await db.query('SELECT pg_temp.retention_seal_observation() AS value')).rows[0].value;
});
after(async () => { if (db) { await db.exec('ROLLBACK'); await db.close(); } });
beforeEach(async () => { await db.exec('SAVEPOINT one_negative'); });
afterEach(async () => { await db.exec('ROLLBACK TO SAVEPOINT one_negative'); });

async function compare(a, b) {
  return (await db.query('SELECT pg_temp.retention_compare_replay_inputs($1::jsonb,$2::jsonb) AS value',
    [JSON.stringify(a), JSON.stringify(b)])).rows[0].value;
}

async function replaceErasure(observation, edit) {
  const result = clone(observation);
  const erasure = JSON.parse(result.rawInputs.erasure_digest);
  edit(erasure);
  result.rawInputs.erasure_digest = (await db.query('SELECT ($1::jsonb)::text AS value',
    [JSON.stringify(erasure)])).rows[0].value;
  const oldPrefix = `${result.seals.schema_digest}:${result.seals.erasure_digest}:`;
  assert.ok(result.rawInputs.source_digest.startsWith(oldPrefix));
  result.seals.erasure_digest = hash(result.rawInputs.erasure_digest);
  result.rawInputs.source_digest = `${result.seals.schema_digest}:${result.seals.erasure_digest}:`
    + result.rawInputs.source_digest.slice(oldPrefix.length);
  result.seals.source_digest = hash(result.rawInputs.source_digest);
  return result;
}

test('actual replay preserves full catalog and exactly normalizes the two newly allocated composite arguments', async () => {
  assert.equal(canonical(firstCatalog), canonical(finalCatalog));
  assert.notEqual(first.rowTypeOid, final.rowTypeOid);
  assert.equal(first.seals.schema_digest, final.seals.schema_digest);
  assert.notEqual(first.seals.erasure_digest, final.seals.erasure_digest);
  assert.notEqual(first.seals.source_digest, final.seals.source_digest);
  for (const observed of [first, final]) {
    for (const [key, raw] of Object.entries(observed.rawInputs)) assert.equal(hash(raw), observed.seals[key]);
  }
  const proof = await compare(first, final);
  assert.equal(proof.status, 'EXACT_TWO_SIGNATURE_ROWTYPE_OID_REPLAY_INPUTS_PASS');
  assert.deepEqual(proof.rawOidDelta.functions.map(r => r.signature), signatures);
  assert.deepEqual(proof.rawOidDelta.functions.map(r => r.argumentIndex), [1, 0]);
  assert.deepEqual(proof.normalizedInputSha256, first.seals);
  assert.deepEqual(proof.firstForwardSeals, first.seals);
  assert.deepEqual(proof.finalReplaySeals, final.seals);
});

test('a third signature cannot use the same OID exception even with internally consistent raw hashes', async () => {
  const edit = (erasure, oid) => {
    const third = erasure.functions.find(r => r.signature === 'private.retention_need_ids(jsonb,text)');
    assert.ok(third);
    third.args = `${oid} 25`;
  };
  const a = await replaceErasure(first, value => edit(value, first.rowTypeOid));
  const b = await replaceErasure(final, value => edit(value, final.rowTypeOid));
  await assert.rejects(compare(a, b), /NEED_RETENTION_REPLAY_ERASURE_INPUT_CHANGED/);
});

test('an extra body or ACL change in either allowed signature is not normalized away', async () => {
  const changed = await replaceErasure(final, value => {
    const row = value.functions.find(r => r.signature === signatures[0]);
    row.source = '0'.repeat(32);
    row.acl += ',authenticated=X/postgres';
  });
  await assert.rejects(compare(first, changed), /NEED_RETENTION_REPLAY_ERASURE_INPUT_CHANGED/);
});

test('the other composite argument must remain byte-identical', async () => {
  const changed = await replaceErasure(final, value => {
    const row = value.functions.find(r => r.signature === signatures[0]);
    row.args = `999999 ${final.rowTypeOid}`;
  });
  await assert.rejects(compare(first, changed), /NEED_RETENTION_REPLAY_ARGUMENT_CHANGE/);
});

test('source suffix drift fails even when its supplied hash is recomputed', async () => {
  const changed = clone(final);
  changed.rawInputs.source_digest += '\nsource-drift';
  changed.seals.source_digest = hash(changed.rawInputs.source_digest);
  await assert.rejects(compare(first, changed), /NEED_RETENTION_REPLAY_SOURCE_INPUT_CHANGED/);
});

test('raw input must independently hash to its supplied actual seal', async () => {
  const changed = clone(final);
  changed.rawInputs.erasure_digest += ' ';
  await assert.rejects(compare(first, changed), /NEED_RETENTION_REPLAY_RAW_INPUT_HASH_MISMATCH/);
});

test('Python receipt admission accepts the actual SQL proof and rejects a changed seal or wider exception', async () => {
  const proof = await compare(first, final);
  const code = `import copy,importlib.util,json,sys
from pathlib import Path
p=Path('scripts/lab/need-retention-20261213/native-rehearsal/harness.py')
s=importlib.util.spec_from_file_location('retention_receipt_under_test',p)
m=importlib.util.module_from_spec(s);sys.modules[s.name]=m;s.loader.exec_module(m)
value=json.load(sys.stdin);first=value['first'];final=value['final']
assert m.replay_receipt_valid(first,final)
changed=copy.deepcopy(final);changed['seals']['source_digest']='0'*64
assert not m.replay_receipt_valid(first,changed)
changed=copy.deepcopy(final);changed['sealReplay']['rawOidDelta']['functions'].append({'signature':'private.third()','argumentIndex':0})
assert not m.replay_receipt_valid(first,changed)
changed=copy.deepcopy(final);changed['sealReplay']['rawOidDelta']['before']=changed['sealReplay']['rawOidDelta']['after']
assert not m.replay_receipt_valid(first,changed)
print('ACTUAL_SQL_RECEIPT_ADMISSION_PASS')`;
  const process = spawnSync('python3', ['-c', code], { cwd: root, encoding: 'utf8',
    input: JSON.stringify({ first: { seals: first.seals }, final: { seals: final.seals, sealReplay: proof } }) });
  assert.equal(process.status, 0, process.stderr);
  assert.equal(process.stdout.trim(), 'ACTUAL_SQL_RECEIPT_ADMISSION_PASS');
});
