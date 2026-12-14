'use strict';
// Execute the production controller, service and receipt boundary. Only the
// Supabase transport, session and device storage are local fixtures; not Auth or native E2E.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');
const ID = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const requester = ID(1), worker = ID(2), agreementId = ID(3);
const account = { accountId: requester, accountRevision: 1 };
const command = { kind: 'CANCEL', agreementId, version: 3, reason: 'Dogovoreni termin mi više ne odgovara.' };

function fixture(cancelReply) {
  const calls = [], saved = new Map();
  const session = { user: { id: requester }, accountRevision: 1 };
  const workspace = {
    id: agreementId, currentVersion: 3, requesterAccountId: requester, workerAccountId: worker,
    agreementStatus: 'CONFIRMED', title: 'Pomoć pri selidbi', requesterName: 'Milan', workerName: 'Petar',
    terms: { price_rsd: 1200, priceBasis: 'HOURLY', currency: 'RSD', covered_slots: 2,
      required_slots: 5, scope_note: 'Utovar nameštaja.', proposed_start_at: null, proposed_end_at: null },
    actionState: { agreementId, agreementVersion: 3, accountId: requester, authoritative: true,
      canProposeChange: true, canRespondChange: true, canWithdrawChange: true,
      canMarkWorkDone: false, canConfirmCompletion: false, canCancel: true, pendingChanges: [] },
  };
  const transport = { rpc(name, args) {
    calls.push({ name, args });
    if (name === 'rpc_get_agreement_workspace') return Promise.resolve({ data: structuredClone(workspace), error: null });
    assert.equal(name, 'rpc_cancel_agreement');
    assert.equal(saved.size, 1, 'the opaque recovery journal is durable before dispatch');
    return Promise.resolve(cancelReply());
  } };
  const h = createHarness({
    'src/data/supabaseClient.ts': { supabaseKlijent: () => transport },
    'src/store/sesija.ts': { sesijaSada: () => session, onAccountChange: () => () => {} },
  });
  const { AgreementActionsController } = h.load('src/ui/agreements/AgreementActionsController.ts');
  const createController = () => new AgreementActionsController({ agreementId, account,
    current: () => session.user.id === requester && session.accountRevision === account.accountRevision,
    storage: { getItem: async key => saved.get(key) ?? null,
      setItem: async (key, value) => saved.set(key, value), removeItem: async key => saved.delete(key) },
  });
  return { workspace, saved, calls, createController, controller: createController(),
    writes: () => calls.filter(call => call.name === 'rpc_cancel_agreement') };
}
const refused = (message, code = 'P0001') => ({ data: null, error: { message, code } });

test('cancellation refused after work is reported done can be acknowledged and the current actions reopened', async () => {
  const h = fixture(() => refused('AGREEMENT_CANCELLATION_NOT_ALLOWED'));
  const c = h.controller;
  await c.load();
  assert.equal(c.snapshot().phase, 'READY');
  assert.equal(c.snapshot().snapshot.actions.canCancel, true);
  // Another participant marks the work done after this person reviewed cancel.
  // Agreement remains CONFIRMED; the requester can now confirm completion only.
  h.workspace.actionState.canCancel = false;
  h.workspace.actionState.canConfirmCompletion = true;
  await c.submit(command);
  assert.equal(c.snapshot().phase, 'REJECTED');
  assert.match(c.snapshot().error, /Otkazivanje više nije dostupno/);
  assert.equal(c.snapshot().canRetry, false);
  assert.equal(c.snapshot().message, null, 'no successful cancellation is claimed');
  assert.deepEqual(h.writes(), [{ name: 'rpc_cancel_agreement', args: {
    p_agreement_id: agreementId, p_reason: command.reason, p_expected_terms_version: 3,
  } }]);
  assert.equal(h.saved.size, 1, 'the person acknowledges the refusal before clearing the journal');
  assert.ok(!h.saved.get(c.key).includes(command.reason), 'the reason is not persisted in the journal');
  await c.retry();
  assert.equal(h.writes().length, 1, 'a known refusal cannot be retried as an unknown outcome');
  await c.acknowledge();
  assert.equal(c.snapshot().phase, 'READY');
  assert.equal(c.snapshot().journal, null);
  assert.equal(h.saved.size, 0);
  assert.equal(c.snapshot().snapshot.actions.canCancel, false);
  assert.equal(c.snapshot().snapshot.actions.canConfirmCompletion, true);
  await c.submit(command);
  assert.equal(h.writes().length, 1, 'the fresh server capability controls the next action');
});

test('current cancellation execution and input refusals do not become an uncertain write', async () => {
  for (const [message, code, copy] of [
    ['EXECUTION_NOT_FOUND', 'P0002', /Stanje Dogovora nije dostupno/],
    ['EXECUTION_VERSION_MISMATCH', 'P0001', /Dogovor je promenjen/],
    ['REASON_TOO_LONG', '22023', /najviše 4.000 znakova/],
  ]) {
    const h = fixture(() => refused(message, code));
    await h.controller.load();
    await h.controller.submit(command);
    assert.equal(h.controller.snapshot().phase, 'REJECTED', message);
    assert.match(h.controller.snapshot().error, copy);
    assert.equal(h.controller.snapshot().canRetry, false);
    assert.equal(h.writes().length, 1);
  }
});

test('lost replies, unfamiliar errors and malformed acknowledgments remain unknown across reopening', async () => {
  for (const reply of [
    () => { throw new Error('network response lost'); },
    () => refused('UNFAMILIAR_SERVER_ERROR'),
    () => ({ data: { acknowledged: true }, error: null }),
  ]) {
    const h = fixture(reply);
    await h.controller.load();
    await h.controller.submit(command);
    assert.equal(h.controller.snapshot().phase, 'UNKNOWN');
    assert.equal(h.controller.snapshot().canRetry, true);
    const journal = h.saved.get(h.controller.key);
    await h.controller.acknowledge();
    assert.equal(h.saved.get(h.controller.key), journal, 'unknown writes cannot be dismissed as refused');
    h.controller.dispose();
    const reopened = h.createController();
    await reopened.load();
    assert.equal(reopened.snapshot().phase, 'UNKNOWN');
    assert.equal(reopened.snapshot().needsReentry, true);
    assert.equal(h.writes().length, 1, 'restoration only reads; it never replays the write');
    assert.equal(h.saved.get(reopened.key), journal);
  }
});
