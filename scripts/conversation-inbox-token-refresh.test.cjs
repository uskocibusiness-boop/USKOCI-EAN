'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, React, RTR, mount, unmount } = require('./ux-component-harness.cjs');

test('renewing the same account session keeps loaded Poruke and only reconnects arrival listeners', async () => {
  const accountId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const session = { user: { id: accountId }, accountRevision: 1, sessionEpoch: 1 };
  const calls = { start: 0, stop: 0, forget: 0, subscribed: 0, unsubscribed: 0 };
  const listeners = new Set();
  const appState = { currentState: 'active', addEventListener: (_event, listener) => {
    listeners.add(listener); return { remove() { listeners.delete(listener); } };
  } };
  const changeActivity = value => { appState.currentState = value; for (const listener of [...listeners]) listener(value); };
  const snapshot = { page: { items: [{ id: 'retained-message' }] }, loading: false };
  const model = { subscribe: () => () => {}, snapshot: () => snapshot,
    start() { calls.start++; }, stop() { calls.stop++; }, forget() { calls.forget++; },
    revalidate: async () => {} };
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'react-native': { AppState: appState, Platform: { OS: 'android' } },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/conversationInboxModel.ts': { createConversationInboxModel: () => ({ ...model }) },
    'src/data/conversationInboxClientService.ts': { createConversationInboxClientService: () => ({}) },
    'src/data/agreementIncomingRefresh.ts': { createAgreementIncomingRefresh: () => ({ hint() {}, stop() {} }),
      subscribeAgreementIncomingRefresh: () => { calls.subscribed++; return () => { calls.unsubscribed++; }; } },
    'src/data/agreementInvalidationService.ts': { subscribeInboxAgreementInvalidations: () => {
      calls.subscribed++; return () => { calls.unsubscribed++; };
    } },
    'src/ui/notifications/publicInboxCopy.ts': { publicInboxNotificationId: () => null },
  });
  const { useConversationInbox } = h.load('src/hooks/useConversationInbox.ts');
  let shown;
  function Host() { shown = useConversationInbox().state.page; return null; }
  const tree = await mount(Host, {});
  try {
    assert.deepEqual(calls, { start: 1, stop: 0, forget: 0, subscribed: 2, unsubscribed: 0 });
    await RTR.act(async () => changeActivity('active'));
    await RTR.act(async () => changeActivity('active'));
    assert.equal(calls.subscribed, 2, 'unchanged active notices do not reconnect arrival listeners');
    assert.equal(calls.unsubscribed, 0);
    session.sessionEpoch++;
    await RTR.act(async () => tree.update(React.createElement(Host)));
    assert.equal(shown, snapshot.page, 'the same account keeps its confirmed inbox');
    assert.deepEqual(calls, { start: 1, stop: 0, forget: 0, subscribed: 4, unsubscribed: 2 },
      'token renewal reconnects listeners without restarting the read');
    await RTR.act(async () => changeActivity('background'));
    assert.equal(calls.forget, 1, 'background clears private previews');
    assert.equal(calls.unsubscribed, 4, 'background removes arrival listeners');
    await RTR.act(async () => changeActivity('active'));
    assert.equal(calls.start, 2, 'a real foreground return starts a new read');
    assert.equal(calls.subscribed, 6, 'arrival listeners resume with the foreground visit');
    session.accountRevision++;
    await RTR.act(async () => tree.update(React.createElement(Host)));
    assert.equal(calls.stop, 1, 'a new account incarnation retires the old reader');
    assert.equal(calls.start, 3, 'the new account incarnation starts its own read');
    assert.equal(calls.unsubscribed, 6);
    assert.equal(calls.subscribed, 8);
  } finally { await unmount(tree); }
});
