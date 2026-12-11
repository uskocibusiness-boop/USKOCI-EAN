'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');
const { clients, rpcFor, syntheticServer, id } = require('./p6-discovery-integration-harness.cjs');

const tick = () => new Promise(resolve => setImmediate(resolve));

test('failed exact read of a new map pin cannot restore the previous card or fail the loaded list', async () => {
  const server = syntheticServer(100);
  const first = { kind: 'TASK', key: 'task:' + id(100), taskId: id(100), taskCount: 1, point: { lat: 45.25, lng: 19.84 } };
  const next = { kind: 'TASK', key: 'task:' + id(1), taskId: id(1), taskCount: 1, point: { lat: 45.3, lng: 19.9 } };
  let failNext = true;
  const rpc = rpcFor(request => {
    if (failNext && request.mode === 'EXACT_PUBLIC' && request.needId === next.taskId) throw Error('temporary network failure');
    const response = server.answer(request);
    if (request.mode === 'MAP') return { ...response, wholeBounds: [19.84, 45.25, 19.9, 45.3], buckets: [
      { kind: 'PLACE', key: '45.25,19.84', point: first.point, taskCount: 99 },
      { kind: 'TASK', key: next.key, point: next.point, taskId: next.taskId },
    ] };
    if (request.mode === 'EXACT_PUBLIC' && request.needId === next.taskId) return { ...response,
      items: response.items.map(item => ({ ...item, pin: { ...item.pin, ...next.point } })) };
    return response;
  });
  const integration = clients(rpc.client), coordinator = integration.coordinator();
  let bridge;
  const h = createHarness({
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/data/discoveryV1ClientTransport.ts': { createDiscoveryV1SupabaseTransport: () => integration.transport, DISCOVERY_V1_FOR_ME_REFUSED: 'refused' },
    'src/data/discoveryV1Trace.ts': { discoveryV1ErrorCode: () => 'error', traceDiscoveryV1: () => {} },
    'src/data/discoveryV1OverlayOwner.ts': { createDiscoveryV1ExistingOverlayLoaders: () => ({}) },
    'src/data/discoveryV1RouteCoordinator.ts': { createDiscoveryV1RouteCoordinator: () => coordinator,
      discoveryV1RouteIntentKey: value => JSON.stringify([value.query ?? '', value.place ?? null, value.where ?? 'any']) },
    'src/data/marketplaceView.ts': { pointKey: p => `${p.lat},${p.lng}` },
    'src/data/discoveryWorkMode.ts': { discoveryWorkMode: value => value },
    'src/data/discoveryV1PresentationBridge.tsx': { DiscoveryV1PresentationBridge: props => { bridge = props; return React.createElement('Bridge', props); } },
    'src/data/discoveryV1PresentationBridge.ts': { DiscoveryV1PresentationBridge: props => { bridge = props; return React.createElement('Bridge', props); } },
    'src/ui/v2/discovery/DiscoveryListState.tsx': { DiscoveryListState: () => React.createElement('ListState') },
    'src/ui/v2/discovery/discoveryWords.ts': { CLEAR_ALL: 'Clear' },
  });
  const Screen = h.load('src/ui/v2/discovery/DiscoveryV1Screen.tsx').DiscoveryV1Screen;
  const props = { activity: {}, source: {}, scopeKey: 'account:visit',
    initialView: integration.view({ where: 'onsite', area: [19, 45, 20, 46] }), isCurrent: () => true,
    onPersistView: () => {}, onOpen: () => {}, onProfile: () => {}, onNew: () => {}, onNotifications: () => {} };
  let tree;
  try {
    tree = await mount(Screen, props);
    await RTR.act(async () => { await tick(); await tick(); });
    assert.ok(bridge);
    assert.equal(bridge.snapshot.mapMarkers.length, 2);
    assert.ok(bridge.snapshot.items.some(item => item.id === first.taskId));
    assert.ok(!bridge.snapshot.items.some(item => item.id === next.taskId));
    await RTR.act(async () => { bridge.actions.onSelectMarker(first); await tick(); await tick(); });
    assert.equal(bridge.snapshot.peek?.item.id, first.taskId);
    assert.equal(bridge.error, false);

    await RTR.act(async () => { bridge.actions.onSelectMarker(next); await tick(); await tick(); });
    assert.equal(rpc.calls.filter(call => call.request.mode === 'EXACT_PUBLIC').length, 2);
    assert.equal(bridge.snapshot.peek, null, 'the old card cannot reappear for the failed new choice');
    assert.equal(bridge.selectedMarkerKey, null, 'the failed choice leaves no selected pin');
    assert.equal(bridge.error, false, 'a pin-only read failure does not replace the valid PAGE with a list error');
    assert.equal(bridge.snapshot.items.length, 50, 'the loaded list remains available');
    failNext = false;
    await RTR.act(async () => { bridge.actions.onSelectMarker(next); await tick(); await tick(); });
    assert.equal(bridge.snapshot.peek?.item.id, next.taskId, 'the same pin can be retried explicitly');
    assert.equal(bridge.selectedMarkerKey, next.key);
    assert.equal(rpc.calls.filter(call => call.request.mode === 'PAGE').length, 1, 'retry does not restart the loaded list');
  } finally {
    if (tree) await unmount(tree);
    coordinator.retire();
  }
});
