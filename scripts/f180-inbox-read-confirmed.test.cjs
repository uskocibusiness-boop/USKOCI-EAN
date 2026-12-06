'use strict';
// WI-52 / F-180 (preserved control): a notification becomes read only when the server returned the moment it was read. A press, a
// pending call or a failure never marks it; a failure says so and leaves the row unread.
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

function hookWith(read) {
  const h = createHarness();
  h.stubs['src/data/inboxClientService.ts'] = { inboxClientService: { read } };
  const { useInboxReads } = h.load('src/ui/notifications/useInboxReads.ts');
  const owner = {};
  let api;
  const Probe = () => { api = useInboxReads(owner, () => true, read); return null; };
  return { Probe, get: () => api };
}

test('F-180: nothing is read while the call is pending, and a failure leaves the row unread', async () => {
  let fail;
  const { Probe, get } = hookWith(() => new Promise((_, reject) => { fail = reject; }));
  const r = await mount(Probe, {});
  let done;
  await RTR.act(async () => { done = get().markRead({ id: 'e1', readAt: null }); });
  assert.equal(get().pending, 'e1');
  assert.deepEqual(get().stamps, {});
  await RTR.act(async () => { fail(new Error('network')); await done; });
  assert.deepEqual(get().stamps, {});
  assert.equal(get().failed, true);
  await unmount(r);
});

test('F-180: the row is read with the server moment only after the server answered', async () => {
  const { Probe, get } = hookWith(async () => '2026-12-06T10:00:00Z');
  const r = await mount(Probe, {});
  let ok;
  await RTR.act(async () => { ok = await get().markRead({ id: 'e1', readAt: null }); });
  assert.equal(ok, true);
  assert.deepEqual(get().stamps, { e1: '2026-12-06T10:00:00Z' });
  await unmount(r);
});
