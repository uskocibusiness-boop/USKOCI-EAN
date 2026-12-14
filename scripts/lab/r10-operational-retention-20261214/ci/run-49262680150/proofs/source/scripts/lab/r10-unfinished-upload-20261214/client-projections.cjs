'use strict';
// Original SQL read receipts pass through the real application services.
// Only the authenticated session and RPC/Edge transport are fixtures.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { createHarness } = require('../../ux-component-harness.cjs');
const filename = process.env.USKOCI_UNFINISHED_UPLOAD_PROJECTIONS_PROOF;
assert.ok(filename, 'This run must supply its original unfinished-upload SQL proof');
const proof = JSON.parse(fs.readFileSync(filename, 'utf8'));
assert.equal(proof.status, 'PASS');
const projections = proof.clientProjections;
assert.ok(projections && Array.isArray(projections.uploads));
const ACCOUNT_REVISION = 41;

function owned(raw, accountId, transport) {
  assert.ok(raw && typeof raw === 'object');
  const account = { accountId, accountRevision: ACCOUNT_REVISION };
  const session = { user: { id: accountId }, accountRevision: ACCOUNT_REVISION, sessionEpoch: 1 };
  const calls = [];
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/lib/vreme.ts': { vreme: value => value },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      rpc: async (name, args) => {
        assert.equal(transport.kind, 'rpc');
        assert.equal(name, transport.name);
        assert.deepEqual(args, transport.body);
        calls.push({ kind: 'rpc', name, args });
        return { data: structuredClone(raw), error: null };
      },
      functions: { invoke: async (name, request) => {
        assert.equal(transport.kind, 'edge');
        assert.equal(name, 'uskoci-media');
        assert.equal(request.headers['x-media-operation'], transport.name);
        assert.deepEqual(request.body, transport.body);
        calls.push({ kind: 'edge', name, operation: transport.name });
        return { data: structuredClone(raw), error: null };
      } },
    }) },
  });
  return { ...h, account, calls };
}

test('the original disabled and locally admitted V5 status retains the exact 24-hour PROCESSING/STAGED scope', async () => {
  assert.equal(projections.enabledScope, 'ROLLBACK_ONLY_EXACT_SOURCE_AND_SYNTHETIC_POLICY_FIXTURE');
  for (const [name, ready] of [['retentionStatusDisabled', false], ['retentionStatusEnabled', true]]) {
    const raw = projections[name];
    assert.ok(raw, 'The producer must provide both original authenticated receipts');
    const h = owned(raw, projections.retentionReaderAccountId,
      { kind: 'rpc', name: 'rpc_get_retention_execution_status', body: {} });
    const result = await h.load('src/data/retentionPolicyClientService.ts').retentionPolicyClientService.readExecutionStatus();
    assert.equal(result.ok, true, JSON.stringify(result));
    assert.equal(h.calls.length, 1);
    assert.deepEqual(result.podatak, raw);
    assert.equal(result.podatak.engineVersion, 'R10_RETENTION_V5');
    assert.equal(result.podatak.datasets.length, 5);
    const upload = result.podatak.datasets[4];
    assert.equal(upload.dataset, 'MEDIA_UPLOAD_UNFINISHED');
    assert.equal(upload.action, 'DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT');
    assert.equal(upload.scope, 'PROCESSING_STAGED_ONLY');
    assert.equal(upload.retentionSeconds, 86400);
    assert.equal(upload.ready, ready);
    assert.equal(result.podatak.unsupportedDataClasses.includes('MEDIA_OBJECTS'), false);
    assert.equal(result.podatak.storageCleanup, 'TASK_COMPLETED_AGREEMENT_AND_UNFINISHED_UPLOAD_MEDIA');
  }
});

test('all six unfinished-media forms decode original retired reads as terminal FAILED without readable media', async () => {
  const seen = new Set();
  assert.ok(projections.uploads.length >= 6, 'All six original producer shapes are required');
  for (const entry of projections.uploads) {
    // These are the exact nested receipts returned by the existing Edge READ
    // handlers; owned-media READ already returns that receipt directly.
    const raw = (entry.shape === 'TASK' || entry.shape === 'AVATAR') ? entry.read : entry.read?.receipt;
    assert.ok(raw && typeof raw === 'object', 'Do not reconstruct an RPC response');
    assert.equal(raw.state, 'FAILED');
    assert.equal(raw.accountId, entry.accountId);
    const ref = { agreementId: raw.agreementId, agreementVersion: raw.agreementVersion, clientRequestId: raw.clientRequestId };
    let h, result, shape;
    if (raw.scope === 'TASK' || raw.scope === 'AVATAR') {
      shape = raw.scope;
      h = owned(raw, raw.accountId, { kind: 'rpc', name: 'rpc_read_media_upload', body: { p_client_request_id: raw.clientRequestId } });
      result = await h.load('src/data/mediaClientService.ts').mediaClientService.readUploadCommand(raw.clientRequestId);
      assert.equal(raw.ref, null); assert.equal(raw.sha256, null); assert.equal(raw.selected, false);
    } else if (typeof raw.groupId === 'string') {
      assert.ok(raw.kind === 'PHOTO' || raw.kind === 'VOICE');
      shape = 'GROUP_' + raw.kind;
      h = owned(raw, raw.accountId, { kind: 'edge', name: 'group-media-upload-read',
        body: { groupId: raw.groupId, clientRequestId: raw.clientRequestId } });
      result = await h.load('src/data/groupMediaService.ts').groupMediaService.read(
        { groupId: raw.groupId, clientRequestId: raw.clientRequestId, kind: raw.kind }, h.account);
      assert.equal(raw.media, null); assert.equal(raw.attachedMessageId, null);
    } else if (Object.hasOwn(raw, 'photo')) {
      shape = 'AGREEMENT_PHOTO';
      h = owned(raw, raw.accountId, { kind: 'edge', name: 'agreement-upload-read', body: ref });
      result = await h.load('src/data/agreementPhotoClientService.ts').agreementPhotoClientService.read(ref, h.account);
      assert.equal(raw.photo, null); assert.equal(raw.attachedMessageId, null);
    } else if (Object.hasOwn(raw, 'voice')) {
      shape = 'AGREEMENT_VOICE';
      h = owned(raw, raw.accountId, { kind: 'edge', name: 'agreement-voice-upload-read', body: ref });
      result = await h.load('src/data/agreementVoiceClientService.ts').agreementVoiceClientService.read(ref, h.account);
      assert.equal(raw.voice, null); assert.equal(raw.attachedMessageId, null);
    } else assert.fail('Unexpected original upload projection shape');
    assert.equal(result.ok, true, JSON.stringify({ shape, phase: entry.phase, result }));
    assert.equal(h.calls.length, 1);
    assert.deepEqual(result.podatak, raw, 'The terminal server receipt must remain the application result');
    assert.equal(result.podatak.state, 'FAILED');
    assert.ok(result.podatak.assetId && result.podatak.clientRequestId, 'The original anti-replay identity is retained');
    seen.add(shape);
  }
  assert.deepEqual([...seen].sort(), ['TASK', 'AVATAR', 'AGREEMENT_PHOTO', 'AGREEMENT_VOICE', 'GROUP_PHOTO', 'GROUP_VOICE'].sort());
});
