'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');
const { clients, rpcFor, syntheticServer, id } = require('./p6-discovery-integration-harness.cjs');

const tick = () => new Promise(resolve => setImmediate(resolve));

test('touching the already open map pin keeps its card and does not repeat the exact read', async () => {
  const server = syntheticServer(1);
  const taskId = id(1);
  const marker = { kind: 'TASK', key: `task:${taskId}`, taskId, taskCount: 1, point: { lat: 45.25, lng: 19.84 } };
  const rpc = rpcFor(request => {
    const response = server.answer(request);
    return request.mode === 'MAP' ? { ...response, buckets: [marker] } : response;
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
    await RTR.act(async () => { bridge.actions.onSelectMarker(marker); await tick(); await tick(); });
    assert.equal(bridge.snapshot.peek?.item.id, taskId);
    assert.equal(bridge.snapshot.exactTaskId, taskId);
    const openCard = bridge.snapshot.peek;
    assert.equal(rpc.calls.filter(call => call.request.mode === 'EXACT_PUBLIC').length, 1);

    await RTR.act(async () => {
      bridge.actions.onSelectMarker(marker);
      assert.equal(coordinator.snapshot().screen.exactTaskId, taskId, 'the open card keeps its exact proof during the touch');
      await tick(); await tick();
    });
    assert.equal(rpc.calls.filter(call => call.request.mode === 'EXACT_PUBLIC').length, 1, 'no redundant exact network read');
    assert.equal(bridge.snapshot.peek, openCard, 'the same card remains open');
    await RTR.act(async () => { bridge.actions.onSelectMarker({ ...marker, point: { ...marker.point } }); await tick(); });
    assert.equal(rpc.calls.filter(call => call.request.mode === 'EXACT_PUBLIC').length, 1,
      'a refreshed MAP marker object for the same task is still the open choice');
    await RTR.act(async () => { bridge.actions.onSelectMarker({ ...marker, point: { lat: 45.252, lng: 19.842 } }); await tick(); });
    assert.equal(rpc.calls.filter(call => call.request.mode === 'EXACT_PUBLIC').length, 2,
      'a changed public point for the same task must revalidate the card');
  } finally {
    if (tree) await unmount(tree);
    coordinator.retire();
  }
});
