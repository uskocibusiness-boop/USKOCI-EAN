'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

test('system audio readback keeps the current result on duplicate active and refreshes after a real return', async () => {
  const listeners = new Set(), reads = [];
  const timers = new Map(); let nextTimer = 0;
  const app = { currentState: 'active', addEventListener: (_event, listener) => {
    listeners.add(listener); return { remove: () => listeners.delete(listener) };
  } };
  const audio = { messageSounds: true, notificationSounds: true, confirmed: true, pending: false, error: false };
  const h = createHarness({
    'react-native': { AppState: app, Platform: { OS: 'android' }, View: 'View' },
    'expo-router': { useFocusEffect: effect => React.useEffect(effect, [effect]) },
    'src/data/foregroundNotificationAudio.ts': { foregroundNotificationAudio: {
      subscribe: () => () => {}, snapshot: () => audio,
      load: async () => {}, save: async () => {}, refresh: async () => {},
    } },
    'src/data/nativeNotificationAudio.ts': { readNativeNotificationAudio: () => {
      const result = deferred(); reads.push(result); return result.promise;
    } },
    'src/ui/settings/SettingsPresentation.tsx': { SettingsGroup: hNode('SettingsGroup') },
    'src/ui/system/SystemSettingsAction.tsx': { SystemSettingsAction: hNode('SystemSettingsAction') },
    'src/ui/notifications/NoticeSwitchRow.tsx': { NoticeSwitchRow: hNode('NoticeSwitchRow') },
  }, { 'src/ui/notifications/NotificationAudioPreferences.tsx': {
    setTimeout: (callback, ms) => { assert.equal(ms, 3000); const id = ++nextTimer; timers.set(id, callback); return id; },
    clearTimeout: id => { timers.delete(id); },
  } });
  const Component = h.load('src/ui/notifications/NotificationAudioPreferences.tsx').NotificationAudioPreferences;
  const tree = await mount(Component, {});
  const status = () => tree.toJSON().children.filter(node => node.type === 'T').map(node => node.children?.[0]).find(value => typeof value === 'string' &&
    (value.startsWith('Sistemski kanal:') || value.startsWith('Proveravamo sistemska')));
  const emit = async state => RTR.act(async () => { app.currentState = state; for (const listener of [...listeners]) listener(state); });
  try {
    assert.equal(reads.length, 1, 'focus reads once');
    await RTR.act(async () => reads[0].resolve({ kind: 'CHANNEL', enabled: true, sound: true, vibration: true }));
    assert.equal(status(), 'Sistemski kanal: zvuk uključen, vibracija uključena.');
    await emit('active');
    assert.equal(reads.length, 1, 'duplicate active event cannot restart the native read');
    assert.equal(status(), 'Sistemski kanal: zvuk uključen, vibracija uključena.');
    await emit('background');
    await emit('active');
    assert.equal(reads.length, 2, 'returning from background reads again');
    assert.equal(status(), 'Proveravamo sistemska podešavanja…');
    await RTR.act(async () => reads[1].resolve({ kind: 'CHANNEL', enabled: true, sound: false, vibration: false }));
    assert.equal(status(), 'Sistemski kanal: zvuk isključen, vibracija isključena.', 'a real setting change is visible');
    await emit('inactive');
    await emit('active');
    assert.equal(reads.length, 3, 'inactive to active also refreshes');
    assert.equal(timers.size, 1);
    await RTR.act(async () => [...timers.values()][0]());
    assert.match(JSON.stringify(tree.toJSON()), /Sistemska podešavanja nisu potvrđena/);
    await RTR.act(async () => reads[2].resolve({ kind: 'CHANNEL', enabled: true, sound: true, vibration: true }));
    assert.match(JSON.stringify(tree.toJSON()), /Sistemska podešavanja nisu potvrđena/, 'late native answer cannot replace timeout');
  } finally { await unmount(tree); }
});

function hNode(name) { return props => React.createElement(name, props, props.children); }
