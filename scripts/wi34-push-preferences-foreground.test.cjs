'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('push preferences rereads denied permission only after a foreground return', async () => {
  const listeners = new Set();
  const calls = { preferences: 0, native: 0, readiness: 0, device: 0 };
  let permission = 'DENIED';
  const app = { currentState: 'active', addEventListener: (_event, callback) => {
    listeners.add(callback); return { remove: () => listeners.delete(callback) };
  } };
  const session = { user: { id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' }, accountRevision: 1 };
  const settings = { in_app_enabled: true, push_enabled: false, opportunities_enabled: true, responses_enabled: true,
    dogovor_enabled: true, execution_enabled: true, recovery_enabled: true, account_enabled: true,
    quiet_hours_enabled: false, quiet_start: null, quiet_end: null, quiet_timezone: 'Europe/Belgrade' };
  const h = createHarness({
    'react-native': { AppState: app, Platform: { OS: 'android' }, View: 'View', ScrollView: 'ScrollView', ActivityIndicator: 'ActivityIndicator',
      StyleSheet: { create: value => value }, AccessibilityInfo: { announceForAccessibility() {} } },
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/hooks/useSyncRef.ts': { useSyncRef: (ref, value) => { React.useInsertionEffect(() => { ref.current = value; }); } },
    'src/data/notificationPreferencesClientService.ts': { notificationPreferencesClientService: {
      read: async (_account, role) => { calls.preferences++; return { revision: 1, settings, roleContext: role }; },
    } },
    'src/data/nativePushDevice.ts': { nativePushDevice: async () => { calls.native++; return permission === 'READY'
      ? { kind: 'READY', token: 'ExpoPushToken[abc]', platform: 'ANDROID' } : { kind: permission }; } },
    'src/data/pushDeviceClientService.ts': { pushDeviceClientService: { read: async () => {
      calls.device++; return { ok: true, podatak: { active: false, sessionBound: false } };
    } } },
    'src/data/pushReadinessClientService.ts': { pushReadinessClientService: { read: async () => {
      calls.readiness++; return { ok: true, podatak: null };
    } } },
    'src/ui/notifications/NotificationAudioPreferences.tsx': { NotificationAudioPreferences: () => null },
    'src/ui/notifications/NoticeSwitchRow.tsx': { NoticeSwitchRow: () => null },
    'src/ui/calendar/CalendarControls.tsx': { CivilField: () => null },
    'src/ui/settings/SettingsPresentation.tsx': {
      SettingsFooter: p => React.createElement('SettingsFooter', p, p.children),
      SettingsGroup: p => React.createElement('SettingsGroup', p, p.children),
      SettingsInfo: p => React.createElement('SettingsInfo', p, p.children),
    },
    'src/ui/system/Disclosure.tsx': { Disclosure: p => React.createElement('Disclosure', p, p.children) },
    'src/ui/system/InfoButton.tsx': { InfoButton: () => null },
    'src/ui/system/StateView.tsx': { StateView: () => null },
    'src/ui/system/SystemSettingsAction.tsx': { SystemSettingsAction: () => null },
    'src/ui/notifications/NotificationLoading.tsx': { NotificationLoading: () => null },
  });
  const Component = h.load('src/ui/notifications/PushPreferences.tsx').PushPreferences;
  const tree = await mount(Component, {});
  const emit = async state => RTR.act(async () => {
    app.currentState = state;
    for (const callback of [...listeners]) callback(state);
  });
  try {
    assert.deepEqual(calls, { preferences: 2, native: 1, readiness: 1, device: 0 });
    await emit('active');
    await emit('active');
    assert.deepEqual(calls, { preferences: 2, native: 1, readiness: 1, device: 0 }, 'duplicate active must not reread DENIED');
    await emit('inactive');
    await emit('active');
    assert.deepEqual(calls, { preferences: 4, native: 2, readiness: 2, device: 0 }, 'OS dialog return rereads permission');
    await emit('background');
    permission = 'READY';
    await emit('active');
    assert.deepEqual(calls, { preferences: 6, native: 3, readiness: 3, device: 1 }, 'settings return sees the granted permission and device');
  } finally { await unmount(tree); }
  assert.equal(listeners.size, 0);
});
