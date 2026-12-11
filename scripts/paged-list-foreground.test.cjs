'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, React, RTR, mount, unmount } = require('./ux-component-harness.cjs');

for (const focus of ['start', 'activate']) test(`personal paged list ${focus} ignores duplicate active events`, async () => {
  const session = { user: { id: 'owner' }, accountRevision: 1 };
  const listeners = new Set();
  const calls = { start: 0, activate: 0, forget: 0, stop: 0 };
  const snapshot = {};
  const pager = {
    snapshot: () => snapshot, subscribe: () => () => {}, setScope() {}, ensureComplete() {},
    start() { calls.start++; }, activate() { calls.activate++; },
    forget() { calls.forget++; }, stop() { calls.stop++; },
  };
  const h = createHarness({
    'expo-router': { useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_, fn) => { listeners.add(fn); return { remove: () => listeners.delete(fn) }; } };
  const { usePagedList } = h.load('src/hooks/usePagedList.ts');
  const create = () => pager;
  function Host() { usePagedList(create, 'OPEN', false, focus); return null; }
  const r = await mount(Host, {});
  try {
    assert.equal(calls[focus], 1);
    await RTR.act(async () => { for (const fn of listeners) fn('active'); for (const fn of listeners) fn('active'); });
    assert.equal(calls[focus], 1);
    assert.equal(calls.forget, 0);
    await RTR.act(async () => { h.native.AppState.currentState = 'background'; for (const fn of listeners) fn('background'); });
    await RTR.act(async () => { h.native.AppState.currentState = 'active'; for (const fn of listeners) fn('active'); });
    assert.equal(calls[focus], 2);
    assert.equal(calls.forget, 1);
  } finally { await unmount(r); }
});
