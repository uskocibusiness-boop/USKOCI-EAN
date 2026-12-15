'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const { createHarness, deferred } = require('./ux-component-harness.cjs');
const CID = '11111111-2222-4333-8444-555555555555', REVISION = 'a'.repeat(64);

function fixture() {
  const requests = [];
  let session = { user: { id: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee' }, accountRevision: 1 };
  let response, gate;
  const read = createHarness({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({
      rpc(name, body) {
        requests.push({ name, body });
        return { abortSignal: async signal => {
          assert.equal(signal.aborted, false);
          if (gate) await gate.promise;
          return response;
        } };
      },
      functions: { invoke() { requests.push('unexpected Edge dispatch'); throw Error('NO_AI'); } },
    }) },
  }).load('src/data/confirmedPinEventClient.ts').readConfirmedPinState;
  return { requests, read, answer(data, error = null) { response = { data, error }; },
    hold: () => (gate = deferred()), switchAccount: () => { session = { ...session, accountRevision: 2 }; },
    signOut: () => { session = { user: null, accountRevision: 3 }; } };
}

test('pin refresh is read-only and accepts only the two SQL marker states', async () => {
  const h = fixture();
  for (const data of [{ state: 'PENDING', revision: REVISION }, { state: 'PENDING', revision: null }, { state: 'SETTLED' }]) {
    h.answer(data);
    assert.deepEqual(await h.read(CID), { ok: true, podatak: data });
  }
  assert.deepEqual(h.requests, Array(3).fill({ name: 'rpc_get_ai_confirmed_pin_state', body: { p_conversation_id: CID } }));
});

test('a failed or malformed read never admits a review or starts an AI retry', async () => {
  const h = fixture();
  for (const data of [null, { state: 'PENDING' }, { state: 'PENDING', revision: 'wrong' },
    { state: 'SETTLED', extra: true }, { state: 'DONE', assistantMessageId: CID }]) {
    h.answer(data);
    assert.equal((await h.read(CID)).kod, 'PIN_EVENT_INVALID_RESPONSE');
  }
  h.answer({ state: 'SETTLED' }, Error('transport'));
  assert.equal((await h.read(CID)).kod, 'PIN_EVENT_READ_FAILED');
  assert.equal(h.requests.length, 6);
  assert.ok(h.requests.every(request => request.name === 'rpc_get_ai_confirmed_pin_state'));
});

test('a delayed pin state cannot settle a later account visit', async () => {
  const h = fixture(), gate = h.hold();
  h.answer({ state: 'SETTLED' });
  const read = h.read(CID);
  h.switchAccount(); gate.resolve();
  assert.equal((await read).kod, 'PIN_EVENT_OWNER_CHANGED');
  assert.equal(h.requests.length, 1);
});

test('an invalid conversation or missing account cannot dispatch a pin request', async () => {
  const h = fixture();
  assert.equal((await h.read('bad')).kod, 'PIN_EVENT_INVALID');
  h.signOut();
  assert.equal((await h.read(CID)).kod, 'AUTH_REQUIRED');
  assert.equal(h.requests.length, 0);
});
