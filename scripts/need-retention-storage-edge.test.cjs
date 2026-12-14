'use strict';
// Real Edge handlers and validators at explicit RPC/HTTP transport seams.
// Native SQL/Storage tests prove the external admission and deletion separately.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const { createHarness } = require('./ux-component-harness.cjs');
const { decodeRetentionStorageAction, executeRetentionStorageStep, runRetentionStorageMaintenance } = createHarness()
  .load('supabase/functions/uskoci-account-closure-worker/retention.ts');
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = uid(1), POLICY = 'a'.repeat(64);
const action = (change = {}) => ({
  jobId: uid(2), actionId: uid(3), attemptId: uid(4), accountId: A, kind: 'STORAGE_DELETE', state: 'PENDING',
  bucket: 'profile-media', objectPath: `${A}/v5/${uid(5)}/${'b'.repeat(64)}.jpg`, policySha256: POLICY, ...change,
});
const json = (value, status = 200) => new Response(JSON.stringify(value), { status, headers: { 'Content-Type': 'application/json' } });
const absent = () => json({ code: 'NoSuchKey', statusCode: '404' }, 400);

function transport(options = {}) {
  const controller = new AbortController(), calls = [], original = action(options.action);
  let current = original;
  const t = {
    signal: controller.signal,
    async rpc(name, args, service) {
      calls.push({ name, args }); assert.equal(service, true);
      if (name === 'rpc_claim_retention_storage_action_service') {
        assert.deepEqual(args, {}); return options.claim ?? current;
      }
      assert.deepEqual(Object.keys(args).sort(), ['p_job_id', 'p_action_id', 'p_attempt_id',
        ...(name === 'rpc_complete_retention_storage_action_service' ? ['p_evidence'] : [])].sort());
      assert.equal(args.p_job_id, original.jobId); assert.equal(args.p_action_id, original.actionId); assert.equal(args.p_attempt_id, original.attemptId);
      if (name === 'rpc_dispatch_retention_storage_action_service') {
        if (options.refused) throw Error('RETENTION_HELD');
        current = { ...current, state: 'DISPATCHED' };
        if (options.abortAfterDispatch) controller.abort();
        return options.dispatch ?? { admitted: true, action: current };
      }
      assert.equal(name, 'rpc_complete_retention_storage_action_service');
      assert.equal(args.p_evidence, 'STORAGE_OBJECT_ABSENT');
      if (options.completeRefused) throw Error('RETENTION_REFERENCE_CHANGED');
      current = { ...current, state: 'VERIFIED' };
      return options.complete ?? { ...current, evidence: args.p_evidence };
    },
    async request(url, init, service) {
      calls.push({ method: init.method, url, body: init.body }); assert.equal(service, true);
      if (init.method === 'DELETE') {
        assert.equal(url, `/storage/v1/object/${original.bucket}`);
        assert.deepEqual(JSON.parse(init.body), { prefixes: [original.objectPath] });
        if (options.deleteLost) throw Error('transport result lost');
        // A failure response can hide a committed delete; it is never completion evidence.
        return json({ error: 'transport failure' }, options.deleteStatus ?? 503);
      }
      assert.equal(init.method, 'GET'); assert.equal(url, `/storage/v1/object/${original.bucket}/${original.objectPath}`);
      if (options.abortAfterRead) controller.abort();
      return options.read ? options.read() : absent();
    },
  };
  return { t, calls, controller, current: () => current };
}
const sequence = calls => calls.map(call => call.name ?? call.method);

test('retention accepts only exact owner, asset and bucket path identities', () => {
  const good = action(); assert.deepEqual(decodeRetentionStorageAction(good), good);
  for (const change of [
    { accountId: uid(99) }, { jobId: null }, { actionId: '' }, { attemptId: undefined }, { policySha256: 'unknown' },
    { kind: 'AUTH_IDENTITY_ERASE' }, { bucket: 'data-export-artifacts' }, { state: 'PENDING_EXTRA' },
    { state: ['DISPATCHED'] }, { sql: 'delete' },
    ...[good.objectPath.replace('/v5/', '/profile-v5/'), good.objectPath.replace('/v5/', '/group-photo-v1/'),
      good.objectPath.replace('/v5/', '/../'), good.objectPath + '?token=x', good.objectPath + '/extra',
      good.objectPath.replace('.jpg', '.m4a'), good.objectPath.replace('/v5/', '/%76%35/'),
      good.objectPath.replace(uid(5), 'not-an-asset')].map(objectPath => ({ objectPath })),
  ]) assert.throws(() => decodeRetentionStorageAction({ ...good, ...change }), /RETENTION_RESPONSE_INVALID/);
});

test('private and group photo and voice use only the admitted bucket and immutable exact object path', async () => {
  const filename = 'b'.repeat(64);
  for (const [bucket, prefix, extension] of [
    ['profile-media', 'agreement-v5', 'jpg'], ['profile-media', 'group-photo-v5', 'jpg'],
    ['agreement-voice', 'agreement-voice-v1', 'm4a'], ['agreement-voice', 'group-voice-v5', 'm4a'],
  ]) {
    const good = action({ bucket, objectPath: `${A}/${prefix}/${uid(5)}/${filename}.${extension}` });
    assert.deepEqual(decodeRetentionStorageAction(good), good);
    for (const change of [
      { bucket: bucket === 'profile-media' ? 'agreement-voice' : 'profile-media' },
      { bucket: [bucket] }, { accountId: uid(99) },
      { objectPath: good.objectPath.replace(uid(5), 'unbound-asset') },
      { objectPath: good.objectPath.replace('.' + extension, extension === 'jpg' ? '.m4a' : '.jpg') },
      { objectPath: good.objectPath + '?token=foreign' },
      { objectPath: good.objectPath.replace('/' + prefix + '/', '/%2e%2e/') },
    ]) assert.throws(() => decodeRetentionStorageAction({ ...good, ...change }), /RETENTION_RESPONSE_INVALID/);
    const h = transport({ action: good, deleteLost: true });
    assert.deepEqual(await executeRetentionStorageStep(h.t), { kind: 'STEP_VERIFIED', jobId: good.jobId, actionId: good.actionId });
    assert.deepEqual(sequence(h.calls), ['rpc_claim_retention_storage_action_service', 'rpc_dispatch_retention_storage_action_service',
      'DELETE', 'GET', 'rpc_complete_retention_storage_action_service']);
    assert.equal(h.calls.find(call => call.method === 'DELETE').url, `/storage/v1/object/${bucket}`);
    assert.equal(h.calls.find(call => call.method === 'GET').url, `/storage/v1/object/${bucket}/${good.objectPath}`);
  }
});

test('one admitted exact-path DELETE is settled only after a separate positive absence read', async () => {
  for (const deleteLost of [false, true]) {
    const h = transport({ deleteLost });
    assert.deepEqual(await executeRetentionStorageStep(h.t), { kind: 'STEP_VERIFIED', jobId: uid(2), actionId: uid(3) });
    assert.deepEqual(sequence(h.calls), ['rpc_claim_retention_storage_action_service', 'rpc_dispatch_retention_storage_action_service',
      'DELETE', 'GET', 'rpc_complete_retention_storage_action_service']);
  }
});

test('a successful DELETE, generic 404, permission failure, missing status or contradictory error never proves absence', async () => {
  const invalidReads = [() => new Response('still present'), () => json({ error: 'proxy_missing' }, 404),
    () => json({ code: 'NoSuchKey', statusCode: '403' }, 403), () => json({ code: 'NoSuchKey' }, 400),
    () => json({ code: 'NoSuchKey', error: 'AccessDenied', statusCode: '404' }, 400),
    () => json({ code: 'NoSuchKey', statusCode: '404', httpStatusCode: '403' }, 404)];
  for (const read of invalidReads) {
    const h = transport({ deleteStatus: 200, read });
    const result = await executeRetentionStorageStep(h.t);
    assert.equal(result.kind, 'PENDING'); assert.equal(result.code, 'RETENTION_OUTCOME_UNKNOWN');
    assert.equal(h.calls.filter(call => call.name === 'rpc_complete_retention_storage_action_service').length, 0);
  }
});

test('DISPATCHED and already-admitted attempts reconcile without repeating DELETE', async () => {
  for (const alreadyDispatched of [false, true]) {
    const original = action({ state: 'DISPATCHED' });
    const h = transport(alreadyDispatched ? { action: { state: 'DISPATCHED' } } : { dispatch: { admitted: false, action: original } });
    assert.equal((await executeRetentionStorageStep(h.t)).kind, 'STEP_VERIFIED');
    assert.equal(h.calls.filter(call => call.method === 'DELETE').length, 0);
  }
  const h = transport({ action: { state: 'DISPATCHED' }, read: () => new Response('still present') });
  for (let i = 0; i < 2; i++) assert.equal((await executeRetentionStorageStep(h.t)).kind, 'PENDING');
  assert.deepEqual(sequence(h.calls), ['rpc_claim_retention_storage_action_service', 'GET', 'rpc_claim_retention_storage_action_service', 'GET']);
});

test('policy/source refusal and scoped dispatch refusal never touch Storage', async () => {
  for (const claim of [{ kind: 'NONE' }, { kind: 'NOT_READY', code: 'POLICY_NOT_READY' }, { kind: 'NOT_READY', code: 'SOURCE_NOT_READY' }]) {
    const h = transport({ claim }); assert.deepEqual(await executeRetentionStorageStep(h.t), claim); assert.equal(h.calls.length, 1);
  }
  for (const claim of [{ kind: 'NONE', action: action() }, { kind: 'NOT_READY', code: 'unknown' },
    { kind: 'NOT_READY', code: ['POLICY_NOT_READY'] }]) {
    const h = transport({ claim }); await assert.rejects(executeRetentionStorageStep(h.t), /RETENTION_RESPONSE_INVALID/);
    assert.equal(h.calls.length, 1);
  }
  const h = transport({ refused: true }); await assert.rejects(executeRetentionStorageStep(h.t), /RETENTION_HELD/);
  assert.equal(h.calls.filter(call => call.method).length, 0);
});

test('changed owner/path/attempt/job/policy at dispatch blocks every external request', async () => {
  for (const change of [{ accountId: uid(99) }, { objectPath: action().objectPath.replace(uid(5), uid(9)) },
    { attemptId: uid(99) }, { actionId: uid(99) }, { jobId: uid(99) }, { policySha256: 'c'.repeat(64) }, { state: 'PENDING' },
    { bucket: 'agreement-voice', objectPath: `${A}/agreement-voice-v1/${uid(5)}/${'b'.repeat(64)}.m4a` }]) {
    const h = transport({ dispatch: { admitted: true, action: action({ state: 'DISPATCHED', ...change }) } });
    await assert.rejects(executeRetentionStorageStep(h.t), /RETENTION_RESPONSE_INVALID/);
    assert.equal(h.calls.filter(call => call.method).length, 0);
  }
});

test('completion rechecks immutable identities and remains unsettled after a new SQL hold/reference', async () => {
  for (const complete of [
    { ...action({ state: 'VERIFIED', attemptId: uid(99) }), evidence: 'STORAGE_OBJECT_ABSENT' },
    { ...action({ state: 'VERIFIED' }), evidence: 'DELETE_HTTP_OK' },
    { ...action({ state: 'DISPATCHED' }), evidence: 'STORAGE_OBJECT_ABSENT' },
  ]) await assert.rejects(executeRetentionStorageStep(transport({ complete }).t), /RETENTION_RESPONSE_INVALID/);
  await assert.rejects(executeRetentionStorageStep(transport({ completeRefused: true }).t), /RETENTION_REFERENCE_CHANGED/);
});

test('abort after dispatch prevents DELETE; abort after absence prevents recording completion', async () => {
  for (const option of ['abortAfterDispatch', 'abortAfterRead']) {
    const h = transport({ [option]: true });
    await assert.rejects(executeRetentionStorageStep(h.t), /RETENTION_OUTCOME_UNKNOWN/);
    assert.equal(h.calls.filter(call => call.name === 'rpc_complete_retention_storage_action_service').length, 0);
    if (option === 'abortAfterDispatch') assert.equal(h.calls.filter(call => call.method).length, 0);
  }
  const h = transport(); h.controller.abort();
  await assert.rejects(executeRetentionStorageStep(h.t), /RETENTION_OUTCOME_UNKNOWN/); assert.equal(h.calls.length, 0);
});

test('bounded retention maintenance stops on unknown outcomes and never spins on an unavailable policy', async () => {
  for (const max of [0, 9, 1.5]) await assert.rejects(runRetentionStorageMaintenance(transport().t, max), /RETENTION_INPUT_INVALID/);
  const pending = transport({ action: { state: 'DISPATCHED' }, read: () => new Response('still present') });
  assert.deepEqual(await runRetentionStorageMaintenance(pending.t, 8), { checked: 1, verified: 0, pending: 1, blocked: 0, notReady: false });
  assert.equal(pending.calls.length, 2);
  const unavailable = transport({ claim: { kind: 'NOT_READY', code: 'POLICY_NOT_READY' } });
  assert.deepEqual(await runRetentionStorageMaintenance(unavailable.t, 8), { checked: 0, verified: 0, pending: 0, blocked: 0, notReady: true });
  assert.equal(unavailable.calls.length, 1);
});

// The same source loader is used by the linked Edge lifecycle integration tests.
const ROOT = path.resolve(__dirname, '..'), compiled = new Map();
const loaderSource = fs.readFileSync(path.join(__dirname, 'conversation-intent-integration.test.cjs'), 'utf8');
const ast = ts.createSourceFile('fixture.js', loaderSource, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS);
const factory = ast.statements.find(node => ts.isFunctionDeclaration(node) && node.name.text === 'sourceLoader').getText(ast);
const sourceLoader = new Function('fs', 'path', 'ts', 'assert', 'ROOT', 'compiled', 'require', factory + ';return sourceLoader;')
  (fs, path, ts, assert, ROOT, compiled, require);
function handlerHost(rpc, { internal = true, enabled = true, storage } = {}) {
  let handler;
  const calls = [], logs = [], env = { SUPABASE_URL: 'https://retention-fixture.supabase.co', SUPABASE_ANON_KEY: 'synthetic.anon.signature',
    SUPABASE_SERVICE_ROLE_KEY: 'synthetic.service.signature', USKOCI_ACCOUNT_CLOSURE_WORKER_ENABLED: String(enabled) };
  sourceLoader({}, {
    Deno: { env: { get: key => env[key] }, serve: value => { handler = value; } },
    fetch: async (url, init) => {
      const pathname = new URL(url).pathname;
      if (pathname.startsWith('/storage/v1/object/')) {
        calls.push({ method: init.method, url: pathname, body: init.body });
        assert.equal(typeof storage, 'function', 'unexpected Storage request');
        return storage(pathname, init);
      }
      const name = pathname.split('/').at(-1), args = JSON.parse(init.body);
      calls.push({ name, args }); return rpc(name, args);
    },
    console: { log: (...args) => logs.push(args), warn: (...args) => logs.push(args), error: (...args) => logs.push(args) },
  })('supabase/functions/uskoci-account-closure-worker/index.ts');
  const invoke = input => handler(new Request(env.SUPABASE_URL + '/functions/v1/uskoci-account-closure-worker', {
    method: 'POST', headers: { apikey: internal ? env.SUPABASE_SERVICE_ROLE_KEY : env.SUPABASE_ANON_KEY,
      Authorization: 'Bearer synthetic.user.signature', 'Content-Type': 'application/json' }, body: JSON.stringify(input),
  }));
  return { invoke, calls, logs };
}

test('actual maintenance starts both bounded lifecycles; failure of either leaves the other executable', async () => {
  for (const fail of [null, 'closure', 'retention']) {
    const h = handlerHost(async name => {
      if (name === 'rpc_list_account_closure_work_service') return fail === 'closure' ? json({ code: 'fixture' }, 503) : json([]);
      assert.equal(name, 'rpc_claim_retention_storage_action_service');
      return fail === 'retention' ? json({ code: 'fixture' }, 503) : json({ kind: 'NONE' });
    });
    const response = await h.invoke({ action: 'maintenance', maxSteps: 1 });
    assert.equal(response.status, 200); const result = await response.json();
    assert.equal(result.kind, 'MAINTENANCE_CHECKED');
    assert.equal(result.blocked, fail === 'closure' ? 1 : 0); assert.equal(result.retention.blocked, fail === 'retention' ? 1 : 0);
    assert.deepEqual(new Set(h.calls.map(call => call.name)), new Set(['rpc_list_account_closure_work_service', 'rpc_claim_retention_storage_action_service']));
    assert.equal(h.logs.length, 0);
  }
});

test('actual maintenance drains one relational closure action while retaining its single-account receipt counters', async () => {
  const generation = uid(6), closureAction = {
    accountId: A, requestId: uid(7), generation, actionId: uid(8), attemptId: uid(9),
    kind: 'RELATIONAL_REDACT', state: 'PENDING', bucket: null, objectPath: null, policySha256: POLICY,
  };
  let redactions = 0;
  const h = handlerHost(async (name, args) => {
    if (name === 'rpc_list_account_closure_work_service') return json([{ accountId: A, generation }]);
    if (name === 'rpc_claim_retention_storage_action_service') return json({ kind: 'NONE' });
    if (name === 'rpc_claim_account_closure_action_service') return json(closureAction);
    assert.deepEqual(args, { p_account_id: A, p_generation: generation,
      p_action_id: closureAction.actionId, p_attempt_id: closureAction.attemptId });
    if (name === 'rpc_dispatch_account_closure_action_service') return json({ admitted: true, action: { ...closureAction, state: 'DISPATCHED' } });
    assert.equal(name, 'rpc_redact_account_closure_step_service');
    redactions++;
    return json({ accountId: A, generation, actionId: closureAction.actionId, attemptId: closureAction.attemptId,
      kind: 'RELATIONAL_REDACT', state: redactions === 99 ? 'VERIFIED' : 'DISPATCHED',
      rowsChanged: 0, completedSteps: redactions, totalSteps: 99, authoritative: true });
  });
  const response = await h.invoke({ action: 'maintenance', maxSteps: 1 });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { kind: 'MAINTENANCE_CHECKED', checked: 1, verified: 1, pending: 0, closed: 0, blocked: 0,
    retention: { checked: 0, verified: 0, pending: 0, blocked: 0, notReady: false } });
  assert.equal(redactions, 99);
  assert.equal(h.calls.filter(call => call.name === 'rpc_claim_account_closure_action_service').length, 1);
  assert.equal(h.calls.filter(call => call.name === 'rpc_dispatch_account_closure_action_service').length, 1);
  assert.equal(h.logs.length, 0);
});

test('actual maintenance endpoint completes all four agreement and group media shapes through exact Storage requests', async () => {
  for (const [bucket, prefix, extension] of [
    ['profile-media', 'agreement-v5', 'jpg'], ['profile-media', 'group-photo-v5', 'jpg'],
    ['agreement-voice', 'agreement-voice-v1', 'm4a'], ['agreement-voice', 'group-voice-v5', 'm4a'],
  ]) {
    const admitted = action({ bucket, objectPath: `${A}/${prefix}/${uid(5)}/${'b'.repeat(64)}.${extension}` });
    const keys = { p_job_id: admitted.jobId, p_action_id: admitted.actionId, p_attempt_id: admitted.attemptId };
    const h = handlerHost(async (name, args) => {
      if (name === 'rpc_list_account_closure_work_service') {
        assert.deepEqual(args, { p_limit: 1 }); return json([]);
      }
      if (name === 'rpc_claim_retention_storage_action_service') {
        assert.deepEqual(args, {}); return json(admitted);
      }
      if (name === 'rpc_dispatch_retention_storage_action_service') {
        assert.deepEqual(args, keys);
        return json({ admitted: true, action: { ...admitted, state: 'DISPATCHED' } });
      }
      assert.equal(name, 'rpc_complete_retention_storage_action_service');
      assert.deepEqual(args, { ...keys, p_evidence: 'STORAGE_OBJECT_ABSENT' });
      return json({ ...admitted, state: 'VERIFIED', evidence: 'STORAGE_OBJECT_ABSENT' });
    }, {
      storage: async (url, init) => {
        if (init.method === 'DELETE') {
          assert.equal(url, `/storage/v1/object/${bucket}`);
          assert.deepEqual(JSON.parse(init.body), { prefixes: [admitted.objectPath] });
          return json([]);
        }
        assert.equal(init.method, 'GET');
        assert.equal(url, `/storage/v1/object/${bucket}/${admitted.objectPath}`);
        return absent();
      },
    });
    const response = await h.invoke({ action: 'maintenance', maxSteps: 1 });
    assert.equal(response.status, 200);
    const result = await response.json();
    assert.equal(result.kind, 'MAINTENANCE_CHECKED');
    assert.deepEqual(result.retention, { checked: 1, verified: 1, pending: 0, blocked: 0, notReady: false });
    assert.deepEqual(sequence(h.calls.filter(call => call.name !== 'rpc_list_account_closure_work_service')),
      ['rpc_claim_retention_storage_action_service', 'rpc_dispatch_retention_storage_action_service',
        'DELETE', 'GET', 'rpc_complete_retention_storage_action_service']);
    assert.equal(h.logs.length, 0);
  }
});

test('actual maintenance keeps the internal authority, enable switch and input bounds', async () => {
  for (const options of [{ internal: false }, { enabled: false }]) {
    const h = handlerHost(() => { throw Error('unexpected RPC'); }, options);
    const response = await h.invoke({ action: 'maintenance', maxSteps: 8 });
    assert.equal(response.status, options.internal === false ? 403 : 200); assert.equal(h.calls.length, 0);
  }
  for (const input of [{ action: 'maintenance', maxSteps: 9 }, { action: 'maintenance', maxSteps: 0 },
    { action: 'maintenance', maxSteps: 1, accountId: A }]) {
    const h = handlerHost(() => { throw Error('unexpected RPC'); });
    assert.equal((await h.invoke(input)).status, 400); assert.equal(h.calls.length, 0);
  }
});
