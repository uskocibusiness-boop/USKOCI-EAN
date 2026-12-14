'use strict';
// Real SQL RPC outputs from the linked qualification flow are passed through
// the production receipt fence and strict history decoders. Only session and
// RPC transport are fixtures; the responses are never reconstructed here.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createHarness } = require('../../ux-component-harness.cjs');
const proofFile = process.env.USKOCI_AGREEMENT_PROJECTIONS_PROOF;
assert.ok(proofFile, 'USKOCI_AGREEMENT_PROJECTIONS_PROOF must name this run SQL proof');
const proof = JSON.parse(fs.readFileSync(proofFile, 'utf8'));
const projections = proof.clientProjections;
assert.ok(projections && typeof projections === 'object', 'Original RPC projections must be present');
const MARKER = 'Sadržaj uklonjen po isteku roka čuvanja.';

function owned(raw, expectedRpc, accountId = raw.accountId) {
  assert.ok(raw && typeof raw === 'object', 'Original RPC response is required');
  const account = { accountId, accountRevision: 41 };
  const session = { user: { id: account.accountId }, accountRevision: account.accountRevision, sessionEpoch: 1 };
  const calls = [];
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/lib/vreme.ts': { vreme: value => value },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      rpc: async (name, args) => {
        assert.equal(name, expectedRpc);
        if (expectedRpc === 'rpc_get_retention_execution_status') assert.deepEqual(args, {});
        else assert.equal(args.p_expected_user_id, account.accountId);
        calls.push({ name, args });
        return { data: structuredClone(raw), error: null };
      },
    }) },
  });
  return { ...h, account, calls };
}
function originalRedacted(raw) {
  const rows = raw.messages.filter(row => row.body === MARKER);
  assert.ok(rows.length >= 3, 'The SQL scenario must actually redact original text, photo and voice messages');
  return rows;
}
const sortedIds = (rows, field) => rows.map(row => row[field]).sort();

test('both Agreement participants decode actual redacted text, photo and voice RPC rows as readable text', async () => {
  const pages = [projections.privatePage, projections.privatePeerPage];
  assert.ok(pages.every(Boolean), 'Both original private RPC responses are required');
  assert.notEqual(pages[0].accountId, pages[1].accountId);
  assert.equal(pages[0].agreementId, pages[1].agreementId);
  const identities = [];
  for (const raw of pages) {
    const original = originalRedacted(raw);
    for (const row of original) {
      assert.equal(row.kind, 'TEXT');
      assert.deepEqual(row.photos, []);
      assert.equal(row.voice, null);
    }
    const h = owned(raw, 'rpc_read_agreement_messages_page_v2');
    const service = h.load('src/data/agreementMessageHistoryService.ts').agreementMessageHistoryService;
    const result = await service.page(raw.agreementId, { limit: 50 }, h.account);
    assert.equal(result.ok, true, JSON.stringify(result));
    assert.equal(h.calls.length, 1);
    assert.equal(h.calls[0].args.p_agreement_id, raw.agreementId);
    const visible = result.podatak.messages.filter(row => row.telo === MARKER);
    assert.deepEqual(sortedIds(visible, 'id'), sortedIds(original, 'messageId'));
    for (const row of visible) {
      assert.equal(row.kind, 'TEXT');
      assert.deepEqual(row.fotografije, []);
      assert.equal(row.glas, undefined);
    }
    identities.push(sortedIds(visible, 'id'));
  }
  assert.deepEqual(identities[0], identities[1], 'The same preserved message receipts remain visible to both participants');
});

test('both group participants decode actual redacted text, photo and voice RPC rows without media requests', async () => {
  const pages = [projections.groupPage, projections.groupPeerPage];
  assert.ok(pages.every(Boolean), 'Both original group RPC responses are required');
  assert.notEqual(pages[0].accountId, pages[1].accountId);
  assert.equal(pages[0].groupId, pages[1].groupId);
  const identities = [];
  for (const raw of pages) {
    const original = originalRedacted(raw);
    for (const row of original) assert.equal(Object.hasOwn(row, 'media'), false);
    const h = owned(raw, 'rpc_read_group_messages_v5');
    const service = h.load('src/data/groupConversationService.ts').groupConversationService;
    const result = await service.messages(raw.groupId, h.account);
    assert.equal(result.ok, true, JSON.stringify(result));
    assert.equal(h.calls.length, 1);
    assert.equal(h.calls[0].args.p_group_id, raw.groupId);
    const visible = result.podatak.messages.filter(row => row.body === MARKER);
    assert.deepEqual(sortedIds(visible, 'messageId'), sortedIds(original, 'messageId'));
    for (const row of visible) assert.equal(row.media, undefined);
    identities.push(sortedIds(visible, 'messageId'));
  }
  assert.deepEqual(identities[0], identities[1], 'Existing group visibility survives content redaction');
});

test('actual authenticated V4 retention status stays closed and keeps the completed-only scope in the client', async () => {
  const raw = proof.retentionStatus;
  assert.ok(raw && typeof raw === 'object', 'Original authenticated SQL retention status is required');
  const h = owned(raw, 'rpc_get_retention_execution_status', projections.privatePage.accountId);
  const service = h.load('src/data/retentionPolicyClientService.ts').retentionPolicyClientService;
  const result = await service.readExecutionStatus();
  assert.equal(result.ok, true, JSON.stringify(result));
  assert.equal(h.calls.length, 1);
  assert.deepEqual(result.podatak, raw);
  assert.equal(result.podatak.engineVersion, 'R10_RETENTION_V4');
  assert.equal(result.podatak.executionAdmitted, false);
  assert.equal(result.podatak.datasets.length, 4);
  assert.equal(result.podatak.datasets.every(row => row.ready === false), true);
  const agreement = result.podatak.datasets[3];
  assert.equal(agreement.dataset, 'AGREEMENT_MESSAGES');
  assert.equal(agreement.action, 'REDACT_CONTENT_AND_DELETE_MEDIA');
  assert.equal(agreement.scope, 'PROVEN_COMPLETED_ONLY');
  assert.equal(agreement.calendarYears, 1);
  assert.equal(agreement.calendarZone, 'UTC');
  assert.equal(result.podatak.storageCleanup, 'TASK_AND_COMPLETED_AGREEMENT_MEDIA');
  assert.equal(result.podatak.unsupportedDataClasses.includes('AGREEMENT_MESSAGES'), false);
});
