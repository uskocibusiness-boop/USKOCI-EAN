'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('push device reconciliation runs on a real foreground return or token rotation, not duplicate active signals', async () => {
  const activity = new Set(), tokenListeners = new Set();
  let reads = 0;
  const app = { currentState: 'active', addEventListener: (_event, callback) => {
    activity.add(callback); return { remove: () => activity.delete(callback) };
  } };
  const session = { user: { id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' }, accountRevision: 1, sessionEpoch: 1 };
  const h = createHarness({
    'react-native': { AppState: app, Platform: { OS: 'android' } },
    'expo-router': { router: { navigate: () => {} } },
    'expo-notifications': {
      setNotificationHandler: () => {},
      addNotificationResponseReceivedListener: () => ({ remove() {} }),
      addPushTokenListener: callback => { tokenListeners.add(callback); return { remove: () => tokenListeners.delete(callback) }; },
      getLastNotificationResponseAsync: async () => null,
    },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/pendingRoute.ts': { pendingRoute: {} },
    'src/store/messagePushIntent.ts': { messagePushIntent: { snapshot: () => null } },
    'src/ui/notifications/pushTarget.ts': { publicPushTarget: () => null },
    'src/data/nativePushDevice.ts': { nativePushDevice: async () => ({ kind: 'PERMISSION_REQUIRED' }) },
    'src/data/pushDeviceClientService.ts': { pushDeviceClientService: {
      sessionDevice: async () => { reads++; return { ok: true, podatak: { kind: 'NONE' } }; },
    } },
    'src/data/notificationPreferencesClientService.ts': { notificationPreferencesClientService: {} },
    'src/ui/notifications/foregroundAlertPolicy.ts': { createForegroundAlertPolicy: () => () => ({}) },
    'src/data/foregroundNotificationAudio.ts': { foregroundNotificationAudio: { load: async () => {}, snapshot: () => ({}) } },
    'src/data/inboxClientService.ts': { ownsForegroundEvent: async () => false },
    'src/ui/notifications/publicInboxCopy.ts': { isPublicInboxNotification: () => false },
    'src/hooks/useSyncRef.ts': { useSyncRef: (ref, value) => { React.useInsertionEffect(() => { ref.current = value; }); } },
  });
  const Runtime = h.load('src/ui/notifications/PushRuntime.tsx').PushRuntime;
  const tree = await mount(Runtime, { ready: true });
  const emit = async state => RTR.act(async () => {
    app.currentState = state;
    for (const listener of [...activity]) listener(state);
  });
  try {
    assert.equal(reads, 1);
    await emit('active');
    await emit('active');
    assert.equal(reads, 1, 'an active signal without a departure does not reread the device');
    await emit('background');
    await emit('active');
    assert.equal(reads, 2, 'returning from background reconciles the device');
    await RTR.act(async () => { for (const listener of [...tokenListeners]) listener({}); });
    assert.equal(reads, 3, 'a genuine token event reconciles while already active');
  } finally { await unmount(tree); }
  assert.equal(activity.size, 0);
  assert.equal(tokenListeners.size, 0);
});

test('a runtime mounted in the background waits for the first foreground visit before reading the device', async () => {
  const activity = new Set(), tokens = new Set();
  let reads = 0;
  const app = { currentState: 'background', addEventListener: (_event, callback) => {
    activity.add(callback); return { remove: () => activity.delete(callback) };
  } };
  const session = { user: { id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' }, accountRevision: 1, sessionEpoch: 1 };
  const h = createHarness({
    'react-native': { AppState: app, Platform: { OS: 'android' } },
    'expo-router': { router: { navigate: () => {} } },
    'expo-notifications': {
      setNotificationHandler: () => {},
      addNotificationResponseReceivedListener: () => ({ remove() {} }),
      addPushTokenListener: callback => { tokens.add(callback); return { remove: () => tokens.delete(callback) }; },
      getLastNotificationResponseAsync: async () => null,
    },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/pendingRoute.ts': { pendingRoute: {} },
    'src/store/messagePushIntent.ts': { messagePushIntent: { snapshot: () => null } },
    'src/ui/notifications/pushTarget.ts': { publicPushTarget: () => null },
    'src/data/nativePushDevice.ts': { nativePushDevice: async () => ({ kind: 'PERMISSION_REQUIRED' }) },
    'src/data/pushDeviceClientService.ts': { pushDeviceClientService: {
      sessionDevice: async () => { reads++; return { ok: true, podatak: { kind: 'NONE' } }; },
    } },
    'src/data/notificationPreferencesClientService.ts': { notificationPreferencesClientService: {} },
    'src/ui/notifications/foregroundAlertPolicy.ts': { createForegroundAlertPolicy: () => () => ({}) },
    'src/data/foregroundNotificationAudio.ts': { foregroundNotificationAudio: { load: async () => {}, snapshot: () => ({}) } },
    'src/data/inboxClientService.ts': { ownsForegroundEvent: async () => false },
    'src/ui/notifications/publicInboxCopy.ts': { isPublicInboxNotification: () => false },
    'src/hooks/useSyncRef.ts': { useSyncRef: (ref, value) => { React.useInsertionEffect(() => { ref.current = value; }); } },
  });
  const Runtime = h.load('src/ui/notifications/PushRuntime.tsx').PushRuntime;
  const tree = await mount(Runtime, { ready: true });
  const emit = async state => RTR.act(async () => {
    app.currentState = state;
    for (const listener of [...activity]) listener(state);
  });
  try {
    assert.equal(reads, 0, 'background mounting cannot check the push device');
    await RTR.act(async () => { for (const listener of [...tokens]) listener({}); });
    assert.equal(reads, 0, 'a token event in the background also waits for foreground');
    await emit('active');
    assert.equal(reads, 1, 'the first foreground visit checks it once');
    await emit('active');
    assert.equal(reads, 1);
  } finally { await unmount(tree); }
});
