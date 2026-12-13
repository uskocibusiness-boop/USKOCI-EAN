'use strict';
// Source admission and real temporary-file driver tests; no hosted/runtime claim.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { PART_BYTES, LARGE_MESSAGE_COUNT, exportCohortRequirements, exportCohortNames, admitExportPartsCohort,
  exportPartsPreflightSQL, largeExportFixtureSQL, exportDescriptor, prepareExportReady, readExportPart,
  collectExportDocument, assertExportDenied, assertExpiredExportGrant, readExpiredExportGrant, storageObjectAbsent, shortenGrantFixtureSQL } = require('./lab/final-runtime-20261211/lifecycle/local-http-export.cjs');
const { reviewedCohort } = require('./lab/final-runtime-20261211/lifecycle/local-http-media.cjs');
const A = '00000000-0000-4000-8000-000000000701', B = '00000000-0000-4000-8000-000000000702';
const R = '00000000-0000-4000-8000-000000000710', G = '00000000-0000-4000-8000-000000000711';
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const json = (value, status = 200) => new Response(JSON.stringify(value), { status, headers: { 'Content-Type': 'application/json' } });
const target = "IF current_user<>'postgres' THEN RAISE EXCEPTION 'LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN';END IF;";
function copy(bytes) {
  const descriptor = { receiptId: R, artifactGeneration: G, artifactExpiresAt: new Date(Date.now() + 60000).toISOString(),
    byteLength: bytes.length, sha256: sha(bytes), md5: md5(bytes) };
  const status = { request: { receiptId: R, status: 'READY' }, downloadAvailable: true, fulfillment: { ...descriptor, artifactAvailable: true } };
  return { descriptor, status };
}
function transport(bytes, descriptor, change = () => {}) {
  const calls = [];
  return { calls, request: async (actor, endpoint, options) => {
    assert.equal(actor, 'photo'); assert.equal(endpoint, '/functions/v1/uskoci-data-export-download');
    const i = options.body.partIndex; calls.push(i);
    assert.deepEqual(options.body, { receiptId: R, artifactGeneration: G, partIndex: i });
    const body = new Uint8Array(bytes.subarray(i * PART_BYTES, (i + 1) * PART_BYTES));
    const headers = new Headers({ 'Content-Type': 'application/octet-stream', 'Content-Length': String(body.length),
      'x-uskoci-export-byte-length': String(bytes.length), 'x-uskoci-export-receipt': R, 'x-uskoci-export-generation': G,
      'x-uskoci-export-part-index': String(i), 'x-uskoci-export-part-count': String(Math.ceil(bytes.length / PART_BYTES)),
      'x-uskoci-export-sha256': descriptor.sha256, 'x-uskoci-export-md5': descriptor.md5,
      'x-uskoci-export-part-sha256': sha(body), 'x-uskoci-export-expires-at': descriptor.artifactExpiresAt,
      'x-uskoci-export-artifact-expires-at': descriptor.artifactExpiresAt });
    change({ body, headers, index: i }); return new Response(body, { headers });
  } };
}

// Candidate metadata is deliberately a unit input, never written into the
// captured cohort or described as a new live/native PostgreSQL result.
function candidateMetadata() {
  return { functions: exportCohortRequirements().map(row => ({ ...row,
    identity_arguments: row.signature.slice(row.signature.indexOf('(') + 1, -1).split(',').filter(Boolean).map((type, i) => `p${i} ${type}`).join(', ') })) };
}

test('multipart admission requires the actual captured postimage of all 29 export routines; old capture and partial/new-name-only substitutions fail closed', () => {
  const requirements = exportCohortRequirements(), names = exportCohortNames();
  assert.equal(requirements.length, 29); assert.equal(names.length, 29);
  for (const name of ['private.data_export_snapshot', 'private.data_export_part_document', 'public.rpc_record_data_export_part',
    'public.rpc_complete_data_export', 'public.rpc_confirm_data_export_download', 'private.data_export_maintenance']) assert.ok(names.includes(name));
  const current = reviewedCohort();
  if (!current.functions.some(row => row.name === 'rpc_record_data_export_part'))
    assert.throws(() => admitExportPartsCohort(current), /POST_WI70_CAPTURE_REQUIRED/);
  else assert.equal(admitExportPartsCohort(current), current);
  const candidate = candidateMetadata(); assert.equal(admitExportPartsCohort(candidate), candidate);
  for (const change of [rows => rows.pop(), rows => { rows[0].body_md5 = '0'.repeat(32); },
    rows => { rows[0].owner = 'authenticated'; }, rows => { rows[0].acl = '{=X/postgres}'; },
    rows => { rows[0].settings = ['search_path=public']; }, rows => { rows[0].security_definer = false; }]) {
    const modified = structuredClone(candidate); change(modified.functions);
    assert.throws(() => admitExportPartsCohort(modified), /POST_WI70_CAPTURE_REQUIRED/);
  }
  const missing = structuredClone(candidate); missing.functions = missing.functions.filter(row => row.name !== 'rpc_confirm_data_export_download');
  assert.throws(() => admitExportPartsCohort(missing), /POST_WI70_CAPTURE_REQUIRED/);
});

test('native multipart preflight requires real columns, guards, private per-part bucket and closed readiness before fixtures', () => {
  const source = exportPartsPreflightSQL(target);
  assert.match(source, /BEGIN READ ONLY/); assert.match(source, /LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN/);
  for (const fragment of ['part_sha256', 'uploaded_part_count', 'worker_claim_id', 'export_artifact_parts_shape',
    'CHECK (byte_length > 0)', 'application/octet-stream', 'relforcerowsecurity', 'retention_ai_source_ready() IS DISTINCT FROM false']) assert.ok(source.includes(fragment));
  assert.doesNotMatch(source, /CREATE OR REPLACE|UPDATE|DELETE|INSERT/);
  assert.throws(() => exportPartsPreflightSQL(''), /LOCAL_TARGET_GUARD_REQUIRED/);
});

test('native large fixture uses real bounded owned AI rows and preserves the complete authoritative projection and every trigger', () => {
  const source = largeExportFixtureSQL({ accountId: A, conversationId: R, foreignAccountId: B, foreignConversationId: G }, target);
  assert.match(source, new RegExp(`generate_series\\(1,${LARGE_MESSAGE_COUNT}\\)`));
  assert.match(source, /INSERT INTO public\.ai_messages/); assert.match(source, /account_id=.*AND status='OPEN'/);
  assert.doesNotMatch(source, /CREATE.*FUNCTION|data_export_snapshot\(|session_replication_role|DISABLE TRIGGER|ALTER TABLE|INSERT INTO auth\.|INSERT INTO storage\./i);
  let bytes = 0, longest = 0;
  for (let n = 1; n <= LARGE_MESSAGE_COUNT; n++) { const body = `WI70 sintetička poruka ${n}: ` + 'ž'.repeat(1900); bytes += Buffer.byteLength(body); longest = Math.max(longest, [...body].length); }
  assert.ok(bytes > PART_BYTES); assert.ok(longest <= 4000);
  const projection = JSON.parse(fs.readFileSync(path.join(__dirname, 'lab/export-parts-20261213/preimage.json'), 'utf8')).functions.find(row => row.name === 'data_export_snapshot');
  assert.match(projection.definition, /'aiMessages'[\s\S]*?'content',t\.body[\s\S]*?t\.account_id=p_account_id and c\.account_id=p_account_id/);
  assert.throws(() => largeExportFixtureSQL({ accountId: A, conversationId: R, foreignAccountId: A, foreignConversationId: G }, target), /IDENTITIES_INVALID/);
});

test('native driver continues authoritative PROCESSING readback and does not mistake READY transport alone for a ready owned receipt', async () => {
  const data = Buffer.from('{}'), { status, descriptor } = copy(data), requests = [], waits = []; let n = 0;
  const result = await prepareExportReady({ actor: 'photo', receiptId: R,
    request: async (actor, endpoint, { body }) => { requests.push({ actor, endpoint, body }); return json({ receiptId: R, kind: n ? 'READY' : 'PROCESSING' }); },
    rpc: async (actor, name, args) => { assert.equal(name, 'rpc_get_data_export_status'); assert.deepEqual(args, {}); return n++ ? status : { request: { receiptId: R, status: 'PROCESSING' } }; },
    wait: async ms => waits.push(ms) });
  assert.deepEqual(result, { descriptor, attempts: 2 }); assert.deepEqual(waits, [1100]); assert.equal(requests.length, 2);
  await assert.rejects(prepareExportReady({ actor: 'photo', receiptId: R, request: async () => json({ receiptId: R, kind: 'READY' }),
    rpc: async () => ({ request: { receiptId: G, status: 'READY' } }) }), /WORKER_NOT_READY/);
  await assert.rejects(prepareExportReady({ actor: 'photo', receiptId: R, request: async () => json({ receiptId: R, kind: 'NOT_READY', code: 'POLICY_NOT_READY' }),
    rpc: async () => ({ request: { receiptId: R, status: 'REQUESTED' } }) }), /WORKER_NOT_READY/);
  assert.throws(() => exportDescriptor({ ...status, fulfillment: { ...status.fulfillment, artifactAvailable: false } }, R), /DESCRIPTOR_INVALID/);
});

test('native driver joins raw UTF8-split parts into one physically hashed JSON file and removes the private temporary copy', async t => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'uskoci-driver-test-')); t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
  const prefix = `{"schemaVersion":"USKOCI_DATA_EXPORT_V2","receiptId":"${R}","value":"`;
  const bytes = Buffer.from(prefix + 'a'.repeat(PART_BYTES - Buffer.byteLength(prefix) - 1) + '😺č"}');
  assert.throws(() => new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(0, PART_BYTES)));
  const { descriptor } = copy(bytes), h = transport(bytes, descriptor);
  const result = await collectExportDocument(h.request, 'photo', descriptor, directory);
  assert.deepEqual(result.proof, { sha256: sha(bytes), md5: md5(bytes), byteLength: bytes.length, partCount: 2, finalJsonFiles: 1 });
  assert.deepEqual(result.document, JSON.parse(bytes.toString('utf8'))); assert.deepEqual(h.calls, [0, 1]); assert.deepEqual(fs.readdirSync(directory), []);
});

test('native driver refuses part reorder, incorrect total/hash and expired grants; failed output is removed', async t => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'uskoci-driver-denied-')); t.after(() => fs.rmSync(directory, { recursive: true, force: true }));
  const bytes = Buffer.from(JSON.stringify({ schemaVersion: 'USKOCI_DATA_EXPORT_V2', receiptId: R, value: 'owned' }));
  for (const change of [({ headers }) => headers.set('x-uskoci-export-part-index', '1'),
    ({ headers }) => headers.set('x-uskoci-export-byte-length', String(bytes.length + 1)),
    ({ body }) => { body[0] ^= 1; }, ({ headers }) => headers.set('x-uskoci-export-expires-at', '2020-01-01T00:00:00Z')]) {
    const { descriptor } = copy(bytes), h = transport(bytes, descriptor, change);
    await assert.rejects(collectExportDocument(h.request, 'photo', descriptor, directory), /LOCAL_EXPORT_PART_/);
    assert.deepEqual(fs.readdirSync(directory), []);
  }
  const { descriptor } = copy(bytes);
  await assert.rejects(readExportPart(() => assert.fail('invalid index cannot fetch'), 'photo', descriptor, 1), /PART_INDEX_INVALID/);
  const falseWhole = { ...descriptor, sha256: 'f'.repeat(64) }, announced = transport(bytes, falseWhole);
  await assert.rejects(collectExportDocument(announced.request, 'photo', falseWhole, directory), /WHOLE_FILE_INVALID/);
  assert.deepEqual(fs.readdirSync(directory), []);
});

test('native authority denial requires the real finite export code, not a missing partIndex 400; each Storage absence needs explicit object evidence', async () => {
  for (const status of [403, 409]) await assertExportDenied(json({ code: 'EXPORT_NOT_AVAILABLE' }, status));
  await assert.rejects(assertExportDenied(json({ code: 'EXPORT_REQUEST_INVALID' }, 400)), /DENIAL_INVALID/);
  await assert.rejects(assertExportDenied(json({ code: 'EXPORT_REQUEST_INVALID' }, 409)), /DENIAL_INVALID/);
  for (const value of [json({ statusCode: '404', error: 'not_found', message: 'Object not found' }, 400), json({ code: 'NoSuchKey' }, 404)]) assert.equal(await storageObjectAbsent(value), true);
  for (const value of [json({ message: 'not found' }, 404), json({ code: 'not_found' }, 400), json({ code: 'NoSuchKey', statusCode: 403 }, 404), new Response('owned bytes')]) assert.equal(await storageObjectAbsent(value), false);
});

test('late native grant fixture shortens only an exact verified existing grant to a future deadline without modifying authority functions', () => {
  const source = shortenGrantFixtureSQL({ receiptId: R, artifactGeneration: G, downloadGrantId: A }, target);
  assert.match(source, /clock_timestamp\(\)\+interval '200 milliseconds'/);
  assert.match(source, /verified_at IS NOT NULL AND deleted_at IS NULL/);
  assert.ok(source.includes(`receipt_id='${R}' AND download_grant_id='${A}'`));
  assert.doesNotMatch(source, /CREATE.*FUNCTION|retention_policy|artifact_expires_at=|auth\./i);
  assert.throws(() => shortenGrantFixtureSQL({ receiptId: R, artifactGeneration: G, downloadGrantId: 'wrong' }, target), /GRANT_FIXTURE_INVALID/);
});

test('actual lifecycle SQL reports the exact late grant error while the owned artifact stays READY', async t => {
  const { fixture } = require('./export-parts-fixture.cjs');
  const f = await fixture(t), requested = await f.request(), first = await f.claim(requested.receiptId);
  await f.complete(await f.ack(first));
  const status = await f.call('public.rpc_get_data_export_status'), descriptor = exportDescriptor(status, requested.receiptId);
  const grant = await f.call('public.rpc_authorize_data_export_download', [requested.receiptId, descriptor.artifactGeneration]);
  assert.equal(await f.call('public.rpc_confirm_data_export_download', [requested.receiptId, grant.downloadGrantId]), true);
  const generated = shortenGrantFixtureSQL({ receiptId: requested.receiptId, artifactGeneration: descriptor.artifactGeneration, downloadGrantId: grant.downloadGrantId }, target);
  // Execute only the controlled future-deadline mutation here. This in-memory
  // SQL fixture is not the native local-target or Auth/PostgREST qualification.
  await f.db.exec(generated.match(/UPDATE private\.data_export_artifacts[\s\S]*?;/)[0]);
  await new Promise(resolve => setTimeout(resolve, 250));
  assert.equal(await f.call('public.rpc_confirm_data_export_download', [requested.receiptId, grant.downloadGrantId]), false);
  await assert.rejects(f.call('public.rpc_resolve_data_export_download', [requested.receiptId, grant.downloadGrantId, A]), error => {
    assertExpiredExportGrant(error); return true;
  });
  assert.deepEqual(exportDescriptor(await f.call('public.rpc_get_data_export_status'), requested.receiptId), descriptor);
  for (const error of [{ code: '55000', message: 'EXPORT_NOT_READY' }, { code: '42501', message: 'EXPORT_GRANT_EXPIRED' }])
    assert.throws(() => assertExpiredExportGrant(error), /EXPIRED_GRANT_RESOLVED/);
});

test('the late-expiry HTTP negative probe requires native 500 plus exactly 55000/EXPORT_GRANT_EXPIRED', async () => {
  const expected = { code: '55000', message: 'EXPORT_GRANT_EXPIRED' };
  const response = (value, status = 500) => new Response(JSON.stringify(value), { status, headers: { 'Content-Type': 'application/json' } });
  assert.deepEqual(await readExpiredExportGrant(response({ ...expected, details: null, hint: null })), expected);
  for (const value of [{ code: '55000', message: 'EXPORT_NOT_READY' }, { code: '42501', message: 'EXPORT_GRANT_EXPIRED' },
    { code: 'XX000', message: 'EXPORT_GRANT_EXPIRED' }, { message: 'EXPORT_GRANT_EXPIRED' }, { code: '55000' }, {}])
    await assert.rejects(readExpiredExportGrant(response(value)), /EXPIRED_GRANT_RESOLVED/);
  for (const status of [200, 400, 409, 502, 503])
    await assert.rejects(readExpiredExportGrant(response(expected, status)), /EXPIRED_GRANT_HTTP_STATUS/);
});
