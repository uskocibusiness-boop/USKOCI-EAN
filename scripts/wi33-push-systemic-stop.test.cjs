'use strict';
// WI-33 / F-290: a credential failure that hits every send (HTTP 401/403, Expo InvalidCredentials/MismatchSenderId) stops
// all send lanes for the tick; a per-device failure (InvalidPushToken) does not. Receipts keep their own lane.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { edgeHarness } = require('./r09-push-fixture.cjs');

const sendCalls = h => h.calls.filter(c => c.url.endsWith('/send')).length;

for (const [name, reply] of [
  ['HTTP 401', ({ json }) => json({}, 401)],
  ['HTTP 403', ({ json }) => json({}, 403)],
  ['InvalidCredentials', ({ json }) => json({ data: [{ status: 'error', details: { error: 'InvalidCredentials' } }] })],
  ['MismatchSenderId', ({ json }) => json({ data: [{ status: 'error', details: { error: 'MismatchSenderId' } }] })],
]) {
  test(`${name} stops every send lane after the sends already in flight; receipts continue`, async () => {
    const h = edgeHarness({ provider: async (call, tools) => tools.isSend ? reply(tools) : tools.json({ data: { [call.args.ids[0]]: { status: 'ok' } } }) });
    for (let i = 0; i < 40; i++) h.add('SEND');
    for (let i = 0; i < 5; i++) h.add('RECEIPT');
    const response = await h.invoke(), result = await response.json();
    assert.equal(response.status, 200);
    assert.equal(result.systemicSendStop, true);
    assert.ok(sendCalls(h) <= 4, `at most the 4 in-flight lanes reach the provider, got ${sendCalls(h)}`);
    assert.ok(h.queues.SEND.length >= 36, 'queued pushes are not closed as FINAL');
    assert.equal(result.processed.receipt, 5);
    assert.deepEqual(h.observations, ['TICK_DEGRADED']);
  });
}

test('a per-device InvalidPushToken closes only that push; the send lanes continue', async () => {
  const h = edgeHarness({ provider: async (call, { isSend, json }) => isSend
    ? json({ data: [{ status: 'error', details: { error: 'InvalidPushToken' } }] }) : json({ data: {} }) });
  for (let i = 0; i < 12; i++) h.add('SEND');
  const result = await (await h.invoke()).json();
  assert.equal(result.systemicSendStop, false);
  assert.equal(sendCalls(h), 12);
  assert.equal(h.queues.SEND.length, 0);
});
