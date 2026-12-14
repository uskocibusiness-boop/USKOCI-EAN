'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

const ACCOUNT = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const response = identifier => ({ notification: { request: { identifier, content: { data: {} } } } });

async function fixture() {
  const cold = deferred(), listeners = new Set(), navigations = [];
  const session = { user: { id: ACCOUNT }, accountRevision: 1, sessionEpoch: 1 };
  let coldReads = 0, clears = 0;
  const h = createHarness({
    'react-native': { AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) }, Platform: { OS: 'android' } },
    'expo-router': { router: { navigate: route => navigations.push(route) } },
    'expo-notifications': {
      setNotificationHandler() {},
      addNotificationResponseReceivedListener: listener => { listeners.add(listener); return { remove: () => listeners.delete(listener) }; },
      addPushTokenListener: () => ({ remove() {} }),
      getLastNotificationResponseAsync: () => { coldReads++; return cold.promise; },
      clearLastNotificationResponseAsync: async () => { clears++; },
    },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/pendingRoute.ts': { pendingRoute: { remember: () => null, delivered() {} } },
    'src/store/messagePushIntent.ts': { messagePushIntent: { snapshot: () => null, clear() {} } },
    'src/ui/notifications/pushTarget.ts': { publicPushTarget: () => ({ kind: 'INBOX' }) },
    'src/data/nativePushDevice.ts': { nativePushDevice: async () => ({ kind: 'PERMISSION_REQUIRED' }) },
    'src/data/pushDeviceClientService.ts': { pushDeviceClientService: { sessionDevice: async () => ({ ok: true, podatak: { kind: 'NONE' } }) } },
    'src/data/notificationPreferencesClientService.ts': { notificationPreferencesClientService: {} },
    'src/ui/notifications/foregroundAlertPolicy.ts': { createForegroundAlertPolicy: () => () => ({}) },
    'src/data/foregroundNotificationAudio.ts': { foregroundNotificationAudio: { load: async () => {}, snapshot: () => ({}) } },
    'src/data/inboxClientService.ts': { ownsForegroundEvent: async () => false },
    'src/ui/notifications/publicInboxCopy.ts': { isPublicInboxNotification: () => false },
  });
  const Runtime = h.load('src/ui/notifications/PushRuntime.tsx').PushRuntime;
  const tree = await mount(Runtime, { ready: true });
  return { session, navigations, cold, get coldReads() { return coldReads; }, get clears() { return clears; },
    render: (ready = true) => RTR.act(async () => tree.update(React.createElement(Runtime, { ready }))),
    resolve: value => RTR.act(async () => cold.resolve(value)),
    tap: value => RTR.act(async () => { for (const listener of [...listeners]) listener(value); }),
    dispose: () => unmount(tree) };
}

test('cold push survives token renewal for the same account and is consumed only once', async () => {
  const f = await fixture();
  try {
    f.session.sessionEpoch++; await f.render();
    f.session.sessionEpoch++; await f.render();
    await f.resolve(response('cold'));
    assert.equal(f.coldReads, 1, 'reattach to the original native request');
    assert.deepEqual(f.navigations, ['/obavestenja']);
    assert.equal(f.clears, 1);
    await f.tap(response('cold'));
    f.session.sessionEpoch++; await f.render();
    assert.equal(f.navigations.length, 1, 'listeners and later renewals cannot replay it');
  } finally { await f.dispose(); }
});

test('a newer tap wins over a delayed cold response across token renewal', async () => {
  const f = await fixture();
  try {
    await f.tap(response('warm'));
    f.session.sessionEpoch++; await f.render();
    await f.resolve(response('cold'));
    assert.equal(f.navigations.length, 1);
    assert.equal(f.clears, 1, 'only the explicitly received warm tap was consumed');
  } finally { await f.dispose(); }
});

test('cold push cannot follow another account or the same account after sign-out and sign-in', async () => {
  for (const nextAccount of ['bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', ACCOUNT]) {
    const f = await fixture();
    try {
      f.session.user = null; f.session.accountRevision++; f.session.sessionEpoch++; await f.render(false);
      f.session.user = { id: nextAccount }; f.session.accountRevision++; f.session.sessionEpoch++; await f.render();
      await f.resolve(response('old-account'));
      assert.equal(f.coldReads, 1);
      assert.equal(f.navigations.length, 0);
      assert.equal(f.clears, 0);
    } finally { await f.dispose(); }
  }
});

test('temporarily unready runtime waits to consume a cold response for the same account', async () => {
  const f = await fixture();
  try {
    await f.render(false); await f.resolve(response('cold'));
    assert.equal(f.navigations.length, 0);
    await f.render();
    assert.deepEqual(f.navigations, ['/obavestenja']);
    assert.equal(f.coldReads, 1);
  } finally { await f.dispose(); }
});
