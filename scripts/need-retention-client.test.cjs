'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require('typescript');
const ROOT = path.resolve(__dirname, '..');
const owner = '00000000-0000-4000-8000-000000000001';
const later = '00000000-0000-4000-8000-000000000002';
function harness(value, after) {
  const session = { user: { id: owner }, accountRevision: 1 }, calls = [];
  const stub = {
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ rpc: async (name, args) => {
      calls.push({ name, args }); if (after) await after(session);
      return { data: structuredClone(value), error: null };
    } }) },
  }, cache = new Map();
  function load(relative) {
    if (stub[relative]) return stub[relative];
    if (cache.has(relative)) return cache.get(relative).exports;
    const filename = path.join(ROOT, relative), module = { exports: {} }; cache.set(relative, module);
    const compiled = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename,
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
    new Function('require', 'module', 'exports', compiled)(specifier => {
      if (!specifier.startsWith('.')) return require(specifier);
      const base = path.resolve(path.dirname(filename), specifier);
      const file = ['', '.ts', '.tsx', '/index.ts'].map(suffix => base + suffix)
        .find(candidate => fs.existsSync(candidate) && fs.statSync(candidate).isFile());
      assert.ok(file); return load(path.relative(ROOT, file).replaceAll(path.sep, '/'));
    }, module, module.exports);
    return module.exports;
  }
  return { service: load('src/data/retentionPolicyClientService.ts').retentionPolicyClientService, calls };
}
function receipt(ai = false, need = false) {
  return { engineVersion: 'O10_RETENTION_V2', executionAdmitted: ai || need, policyVersion: 'reviewed-policy',
    datasets: [
      { dataset: 'AI_ABANDONED_UNBOUND', dataClass: 'AI_VOLATILE', action: 'DELETE', ready: ai, reason: ai ? null : 'SOURCE_NOT_READY' },
      { dataset: 'NEED_TERMINAL_UNAGREED', dataClass: 'NEED_PUBLIC', action: 'DELETE', ready: need, reason: need ? null : 'POLICY_NOT_READY' },
    ], unsupportedDataClasses: ['AGREEMENT_CORE', 'NEED_SENSITIVE'], storageCleanup: 'TASK_OWNED_MEDIA_ONLY' };
}
function consentReceipt(ready = false) {
  const wire = receipt();wire.engineVersion = 'R10_RETENTION_V3';wire.executionAdmitted = ready;
  wire.datasets.push({ dataset: 'LEGAL_CONSENT_CLOSED', dataClass: 'LEGAL_CONSENT', action: 'DELETE', ready,
    reason: ready ? null : 'POLICY_NOT_READY' });
  return wire;
}
test('calendar-consent successor keeps its own exact admission beside the two existing datasets', async () => {
  for (const enabled of [false, true]) {
    const wire = consentReceipt(enabled), result = await harness(wire).service.readExecutionStatus();
    assert.equal(result.ok, true);assert.deepEqual(result.podatak, wire);
  }
});
test('consent capability rejects coercion, missing rows, unsupported-class contradiction and borrowed readiness', async () => {
  for (const mutate of [r => r.datasets.pop(), r => r.datasets[2].dataset = ['LEGAL_CONSENT_CLOSED'],
    r => r.datasets[2].dataClass = 'NEED_PUBLIC', r => r.datasets[2].ready = ['true'],
    r => r.datasets[2].ready = true, r => r.unsupportedDataClasses.push('LEGAL_CONSENT'),
    r => r.engineVersion = 'O10_RETENTION_V2']) {
    const wire = consentReceipt();mutate(wire);
    const result = await harness(wire).service.readExecutionStatus();
    assert.equal(result.ok, false);assert.equal(result.kod, 'RETENTION_EXECUTION_INVALID_RESPONSE');
  }
});
test('successor capabilities keep separate dataset admission, including partial policy rollout', async () => {
  for (const [ai, need] of [[false, false], [true, false], [true, true]]) {
    const wire = receipt(ai, need), h = harness(wire), result = await h.service.readExecutionStatus();
    assert.equal(result.ok, true); assert.deepEqual(result.podatak, wire);
    assert.deepEqual(h.calls, [{ name: 'rpc_get_retention_execution_status', args: {} }]);
  }
});
test('currently hosted predecessor remains readable until the reviewed SQL successor is installed', async () => {
  const wire = receipt(true, false); wire.engineVersion = 'P3_AI_ABANDONED_UNBOUND_V1';
  wire.datasets.pop(); wire.storageCleanup = 'NOT_APPLICABLE'; wire.unsupportedDataClasses.push('NEED_PUBLIC');
  assert.equal((await harness(wire).service.readExecutionStatus()).ok, true);
});
test('a duplicated, reordered or falsely admitted dataset never becomes an enabled capability', async () => {
  const bad = [];
  for (const mutate of [r => r.datasets.reverse(), r => r.datasets[1] = r.datasets[0],
    r => r.executionAdmitted = true, r => r.datasets[1].ready = true,
    r => r.datasets[1].dataset = ['NEED_TERMINAL_UNAGREED'],
    r => r.engineVersion = ['O10_RETENTION_V2'], r => r.storageCleanup = 'NOT_APPLICABLE',
    r => r.unsupportedDataClasses.push('NEED_PUBLIC')]) {
    const r = receipt(); mutate(r); bad.push(r);
  }
  for (const wire of bad) {
    const result = await harness(wire).service.readExecutionStatus();
    assert.equal(result.ok, false); assert.equal(result.kod, 'RETENTION_EXECUTION_INVALID_RESPONSE');
  }
});
test('an enabled dataset needs the actual policy version and a null failure reason', async () => {
  for (const mutate of [r => r.policyVersion = null, r => r.datasets[1].reason = 'SOURCE_NOT_READY']) {
    const r = receipt(true, true); mutate(r);
    assert.equal((await harness(r).service.readExecutionStatus()).ok, false);
  }
});
test('a late capability reply cannot move from the first account into another account', async () => {
  const h = harness(receipt(true, true), session => { session.user.id = later; session.accountRevision++; });
  const result = await h.service.readExecutionStatus();
  assert.equal(result.ok, false); assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
});
test('a late calendar-consent reply is also fenced when the same account signs in again', async () => {
  const h = harness(consentReceipt(true), session => { session.accountRevision++; });
  const result = await h.service.readExecutionStatus();
  assert.equal(result.ok, false);assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
});

function agreementReceipt(ready = false) {
  const wire = consentReceipt();
  wire.engineVersion = 'R10_RETENTION_V4'; wire.executionAdmitted = ready;
  wire.storageCleanup = 'TASK_AND_COMPLETED_AGREEMENT_MEDIA';
  wire.datasets.push({ dataset: 'AGREEMENT_MESSAGES', dataClass: 'AGREEMENT_MESSAGES',
    action: 'REDACT_CONTENT_AND_DELETE_MEDIA', scope: 'PROVEN_COMPLETED_ONLY', calendarYears: 1, calendarZone: 'UTC',
    ready, reason: ready ? null : 'SOURCE_NOT_READY' });
  return wire;
}
test('completed Agreement retention keeps its own exact one-calendar-year scope and admission', async () => {
  for (const enabled of [false, true]) {
    const wire = agreementReceipt(enabled), h = harness(wire), result = await h.service.readExecutionStatus();
    assert.equal(result.ok, true); assert.deepEqual(result.podatak, wire);
    assert.deepEqual(h.calls, [{ name: 'rpc_get_retention_execution_status', args: {} }]);
  }
});
test('completed Agreement capability cannot claim cancelled content, another period or another media scope', async () => {
  for (const mutate of [
    r => r.datasets.pop(), r => r.datasets.reverse(), r => r.datasets[3].dataset = ['AGREEMENT_MESSAGES'],
    r => r.datasets[3].action = 'DELETE', r => r.datasets[3].scope = 'ALL_TERMINAL_AGREEMENTS',
    r => r.datasets[3].calendarYears = 2, r => r.datasets[3].calendarYears = '1',
    r => r.datasets[3].calendarZone = 'Europe/Belgrade', r => r.datasets[3].ready = true,
    r => r.datasets[3].extraApproval = true, r => r.unsupportedDataClasses.push('AGREEMENT_MESSAGES'),
    r => r.unsupportedDataClasses.push('LEGAL_CONSENT'), r => r.storageCleanup = 'TASK_OWNED_MEDIA_ONLY',
    r => r.engineVersion = 'R10_RETENTION_V3',
  ]) {
    const wire = agreementReceipt(); mutate(wire);
    const result = await harness(wire).service.readExecutionStatus();
    assert.equal(result.ok, false); assert.equal(result.kod, 'RETENTION_EXECUTION_INVALID_RESPONSE');
  }
});

function operationalReceipt(cancelled = false, ready = false) {
  const wire = agreementReceipt(ready);
  wire.engineVersion = 'R10_RETENTION_V7';
  wire.storageCleanup = cancelled ? 'TASK_TERMINAL_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA'
    : 'TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA';
  if (cancelled) wire.datasets[3].scope = 'PROVEN_COMPLETED_OR_CANCELLED';
  wire.datasets.push(
    { dataset: 'MEDIA_UPLOAD_UNFINISHED', dataClass: 'MEDIA_OBJECTS', action: 'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT',
      scope: 'PROCESSING_STAGED_ONLY', retentionSeconds: 86400, ready: false, reason: 'SOURCE_NOT_READY' },
    { dataset: 'AGREEMENT_CORE', dataClass: 'AGREEMENT_CORE', action: 'MINIMIZE_COMPLETED_PRESERVE_RECEIPTS',
      scope: 'PROVEN_COMPLETED_ONLY', calendarYears: 3, calendarZone: 'UTC', ready: false, reason: 'SOURCE_NOT_READY' },
    { dataset: 'TECHNICAL_LOGS_30D', dataClass: 'AUDIT_SECURITY_LOGS', action: 'DELETE_SETTLED_OPERATIONS',
      scope: 'SETTLED_EXPORT_RETENTION_EVENTS_ONLY', retentionSeconds: 2592000, ready: false, reason: 'SOURCE_NOT_READY' },
    { dataset: 'NOTIFICATION_TECHNICAL_30D', dataClass: 'NOTIFICATION_DELIVERY', action: 'MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY',
      scope: 'PUSH_ONLY_TERMINAL_TRANSPORT', retentionSeconds: 2592000, ready: false, reason: 'SOURCE_NOT_READY' },
    { dataset: 'SECURITY_LOGS_90D', dataClass: 'AUDIT_SECURITY_LOGS', action: 'DELETE_ACCESS_LOGS_PRESERVE_CASES',
      scope: 'OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY', retentionSeconds: 7776000, ready: false, reason: 'SOURCE_NOT_READY' });
  wire.unsupportedDataClasses = ['NEED_SENSITIVE'];
  return wire;
}

test('the approved cancellation scope and the existing operational receipt are independently readable', async () => {
  for (const cancelled of [false, true]) for (const ready of [false, true]) {
    const wire = operationalReceipt(cancelled, ready), result = await harness(wire).service.readExecutionStatus();
    assert.equal(result.ok, true); assert.deepEqual(result.podatak, wire);
    assert.equal(result.podatak.datasets[5].scope, 'PROVEN_COMPLETED_ONLY');
    assert.equal(result.podatak.datasets[5].calendarYears, 3);
  }
});

test('cancellation requires its exact paired capability and cannot broaden core retention or its clock', async () => {
  for (const mutate of [
    r => r.storageCleanup = 'TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA',
    r => r.datasets[3].scope = 'PROVEN_COMPLETED_ONLY',
    r => r.datasets[3].calendarYears = 3,
    r => r.datasets[3].calendarZone = 'Europe/Belgrade',
    r => r.datasets[5].scope = 'PROVEN_COMPLETED_OR_CANCELLED',
    r => r.engineVersion = 'R10_RETENTION_V6',
    r => r.executionAdmitted = true,
  ]) {
    const wire = operationalReceipt(true); mutate(wire);
    const result = await harness(wire).service.readExecutionStatus();
    assert.equal(result.ok, false); assert.equal(result.kod, 'RETENTION_EXECUTION_INVALID_RESPONSE');
  }
  const predecessor = agreementReceipt();
  predecessor.datasets[3].scope = 'PROVEN_COMPLETED_OR_CANCELLED';
  assert.equal((await harness(predecessor).service.readExecutionStatus()).ok, false);
});

test('a late cancellation capability cannot cross a renewed account session', async () => {
  const result = await harness(operationalReceipt(true, true), session => { session.accountRevision++; })
    .service.readExecutionStatus();
  assert.equal(result.ok, false); assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
});
