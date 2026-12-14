'use strict';
// Original operational SQL status receipts pass through the production client.
// Only authenticated transport and the current account are local seams.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createHarness } = require('../../ux-component-harness.cjs');
const file = process.env.USKOCI_OPERATIONAL_RETENTION_PROJECTIONS_PROOF;
assert.ok(file, 'The exact operational SQL run must supply its original proof');
const proof = JSON.parse(fs.readFileSync(file, 'utf8'));
assert.equal(proof.status, 'PASS');
const p = proof.clientProjections;
assert.ok(p && p.retentionStatusDisabled && p.retentionStatusEnabled && p.partialBindingStatus);
assert.match(p.retentionReaderAccountId, /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i);

async function decode(raw) {
  const session = { user: { id: p.retentionReaderAccountId }, accountRevision: 1, sessionEpoch: 1 };
  const calls = [];
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session, onAccountChange: () => () => {} },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      auth: { getUser: async () => ({ data: { user: { id: p.retentionReaderAccountId } }, error: null }) },
      rpc(name, args) {
        assert.equal(name, 'rpc_get_retention_execution_status'); assert.deepEqual(args, {});
        calls.push({ name, args });
        const reply = Promise.resolve({ data: structuredClone(raw), error: null });
        reply.abortSignal = () => reply;
        return reply;
      },
      from() { assert.fail('Read-only status must not initiate a write or a separate table query'); },
    }) },
  });
  const outcome = await h.load('src/data/retentionPolicyClientService.ts').retentionPolicyClientService.readExecutionStatus();
  assert.equal(calls.length, 1);
  return outcome;
}

const expected = [
  ['TECHNICAL_LOGS_30D', 'AUDIT_SECURITY_LOGS', 'DELETE_SETTLED_OPERATIONS', 'SETTLED_EXPORT_RETENTION_EVENTS_ONLY', 2592000],
  ['NOTIFICATION_TECHNICAL_30D', 'NOTIFICATION_DELIVERY', 'MINIMIZE_TERMINAL_TRANSPORT_PRESERVE_REPLAY', 'PUSH_ONLY_TERMINAL_TRANSPORT', 2592000],
  ['SECURITY_LOGS_90D', 'AUDIT_SECURITY_LOGS', 'DELETE_ACCESS_LOGS_PRESERVE_CASES', 'OPERATOR_ACCESS_AND_BLOCK_EVENTS_ONLY', 7776000],
];

test('original disabled, enabled and partly bound V7 status retains exact narrow operational capabilities', async () => {
  for (const [name, enabled] of [['retentionStatusDisabled', false], ['retentionStatusEnabled', true]]) {
    const raw = p[name], result = await decode(raw);
    assert.equal(raw.engineVersion, 'R10_RETENTION_V7');
    assert.equal(result.ok, true, JSON.stringify(result));
    const value = result.podatak;
    assert.equal(value.engineVersion, raw.engineVersion);
    assert.equal(value.executionAdmitted, enabled);
    assert.equal(value.datasets.length, 9);
    assert.equal(value.storageCleanup, 'TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
    assert.deepEqual(value.datasets.slice(6).map(row => [row.dataset, row.dataClass, row.action, row.scope, row.retentionSeconds]), expected);
    assert.ok(value.datasets.every(row => row.ready === enabled));
    // The original earlier capabilities remain independent and keep their periods.
    assert.equal(value.datasets[3].dataset, 'AGREEMENT_MESSAGES');
    assert.equal(value.datasets[3].calendarYears, 1);
    assert.equal(value.datasets[4].dataset, 'MEDIA_UPLOAD_UNFINISHED');
    assert.equal(value.datasets[4].retentionSeconds, 86400);
    assert.equal(value.datasets[5].dataset, 'AGREEMENT_CORE');
    assert.equal(value.datasets[5].calendarYears, 3);
  }
  const partial = await decode(p.partialBindingStatus);
  assert.equal(partial.ok, true, JSON.stringify(partial));
  assert.equal(partial.podatak.executionAdmitted, true);
  assert.equal(partial.podatak.datasets[7].ready, false);
  assert.equal(partial.podatak.datasets[7].reason, 'POLICY_NOT_READY');
  assert.ok(partial.podatak.datasets.filter((_, i) => i !== 7).every(row => row.ready));
});

test('a broader period, different purpose, extra field or falsely complete status cannot borrow V7 authority', async () => {
  // These are negative copies of the original executed status, never fabricated positive receipts.
  for (const change of [
    value => { value.datasets[6].retentionSeconds = 7776000; },
    value => { value.datasets[7].scope = 'ALL_NOTIFICATIONS'; },
    value => { value.datasets[8].action = 'DELETE_ALL_SUPPORT'; },
    value => { value.datasets[8].calendarYears = 3; },
    value => { value.datasets[8].dataClass = 'COMMAND_LEDGERS'; },
    value => { value.datasets.pop(); },
    value => { value.engineVersion = 'R10_RETENTION_V6'; },
    value => { value.unsupportedDataClasses.push('AUDIT_SECURITY_LOGS'); },
    value => { value.policyVersion = null; },
  ]) {
    const invalid = structuredClone(p.retentionStatusEnabled); change(invalid);
    const result = await decode(invalid);
    assert.equal(result.ok, false);
    assert.equal(result.kod, 'RETENTION_EXECUTION_INVALID_RESPONSE');
  }
});
