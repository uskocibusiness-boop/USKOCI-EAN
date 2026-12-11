'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('group roster ignores repeated active notifications but rereads after a real background return', async () => {
  const accountId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const agreementId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  const session = { user: { id: accountId }, accountRevision: 1 };
  const listeners = new Set();
  const appState = { currentState: 'active', addEventListener: (_event, listener) => {
    listeners.add(listener); return { remove: () => listeners.delete(listener) };
  } };
  let reads = 0, view;
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/groupConversationService.ts': { groupConversationService: { context: async () => {
      reads++;
      return { ok: true, podatak: { accountId, agreementId, needId: 'need', available: false, group: null, authoritative: true } };
    } } },
  });
  h.native.AppState = appState;
  const { useGroupContext } = h.load('src/ui/groups/useGroupContext.ts');
  const Probe = () => { view = useGroupContext(agreementId); return null; };
  const tree = await mount(Probe, {});
  const activity = async state => RTR.act(async () => {
    appState.currentState = state;
    for (const listener of [...listeners]) listener(state);
  });
  try {
    assert.equal(reads, 1);
    await activity('active');
    await activity('active');
    assert.equal(reads, 1, 'an unchanged foreground must not issue another roster RPC');
    assert.equal(view.context?.accountId, accountId);
    await activity('background');
    assert.equal(view.context, null);
    await activity('active');
    assert.equal(reads, 2, 'a real return refreshes the roster once');
    assert.equal(view.context?.accountId, accountId);
  } finally { await unmount(tree); assert.equal(listeners.size, 0); }
});
