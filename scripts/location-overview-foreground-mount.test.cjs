'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('duplicate active event keeps the confirmed location map mounted', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  let mounts = 0, onAppState;
  const NativeMap = ({ children, ...props }) => {
    React.useEffect(() => { mounts++; }, []);
    return React.createElement('NativeMap', props, children);
  };
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
    'src/ui/system/tokens.ts': { sys: { space: {}, radius: {}, color: {}, elevation: { soft: {} } } },
    'src/ui/location/mapStyle.ts': { useMapStyle: () => ({ version: 8, sources: {}, layers: [] }) },
    'src/ui/v2/discovery/MapCredits.tsx': { MapCredits: () => null, MapSources: () => null },
    '@maplibre/maplibre-react-native': { Map: NativeMap, Camera: 'Camera', Marker: 'Marker' },
  });
  h.native.AppState = { currentState: 'active', addEventListener: (_event, handler) => {
    onAppState = handler; return { remove() {} };
  } };
  h.native.Linking = { openURL: async () => {} };
  const C = h.load('src/ui/location/LocationOverviewMap.tsx').LocationOverviewMap;
  const props = { scopeKey: 'task-a', points: [{ id: 'point-a', label: 'Novi Sad', latitude: 45.25, longitude: 19.84 }],
    coarse: true, interactive: false, height: 240 };
  const tree = await mount(C, props);
  try {
    assert.equal(mounts, 1);
    await RTR.act(async () => onAppState('active'));
    assert.equal(mounts, 1, 'a repeated active event must not reload native map/tile state');
    await RTR.act(async () => { h.native.AppState.currentState = 'background'; onAppState('background'); });
    await RTR.act(async () => { h.native.AppState.currentState = 'active'; onAppState('active'); });
    assert.equal(mounts, 2, 'a real return creates a fresh authorized map session');
  } finally { await unmount(tree); }
});

test('selecting a confirmed point updates its marker without remounting either pin', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const mounts = new Map();
  const Marker = ({ id, children }) => {
    React.useEffect(() => { mounts.set(id, (mounts.get(id) ?? 0) + 1); }, []);
    return React.createElement('Marker', { id }, children);
  };
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
    'src/ui/system/tokens.ts': { sys: { space: {}, radius: {}, color: {}, elevation: { soft: {} } } },
    'src/ui/location/mapStyle.ts': { useMapStyle: () => ({ version: 8, sources: {}, layers: [] }) },
    'src/ui/v2/discovery/MapCredits.tsx': { MapCredits: () => null, MapSources: () => null },
    '@maplibre/maplibre-react-native': { Map: 'NativeMap', Camera: 'Camera', Marker },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove() {} }) };
  const C = h.load('src/ui/location/LocationOverviewMap.tsx').LocationOverviewMap;
  const base = { scopeKey: 'task-a', points: [
    { id: 'point-a', label: 'Prvo mesto', latitude: 45.25, longitude: 19.84 },
    { id: 'point-b', label: 'Drugo mesto', latitude: 45.26, longitude: 19.85 },
  ], coarse: true, interactive: true, height: 240 };
  const tree = await mount(C, { ...base, selectedId: 'point-a' });
  try {
    assert.deepEqual([...mounts.values()], [1, 1]);
    await RTR.act(async () => tree.update(React.createElement(C, { ...base, selectedId: 'point-b' })));
    assert.deepEqual([...mounts.values()], [1, 1], 'selection is styling, not a new native pin');
  } finally { await unmount(tree); }
});
