'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');
const { clients, rpcFor, syntheticServer, deferred } = require('./p6-discovery-integration-harness.cjs');

const tick = () => new Promise(resolve => setImmediate(resolve));

test('the mounted Discovery screen does not reread PAGE and MAP for an already settled identical area', async () => {
  const server = syntheticServer(12);
  let nextPageGate = null;
  const rpc = rpcFor(async request => {
    if (request.mode === 'PAGE' && nextPageGate) {
      const gate = nextPageGate; nextPageGate = null;
      await gate.promise;
    }
    return server.answer(request);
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
    'src/data/discoveryWorkMode.ts': { discoveryWorkMode: next => next },
    'src/data/discoveryV1PresentationBridge.tsx': { DiscoveryV1PresentationBridge: props => { bridge = props; return React.createElement('Bridge', props); } },
    'src/data/discoveryV1PresentationBridge.ts': { DiscoveryV1PresentationBridge: props => { bridge = props; return React.createElement('Bridge', props); } },
    'src/ui/v2/discovery/DiscoveryListState.tsx': { DiscoveryListState: () => React.createElement('ListState') },
    'src/ui/v2/discovery/discoveryWords.ts': { CLEAR_ALL: 'Clear' },
  });
  const Screen = h.load('src/ui/v2/discovery/DiscoveryV1Screen.tsx').DiscoveryV1Screen;
  const initialView = integration.view({ where: 'onsite', area: [19, 45, 20, 46] });
  const props = { activity: {}, source: {}, scopeKey: 'account:visit', initialView, isCurrent: () => true,
    onPersistView: () => {}, onOpen: () => {}, onProfile: () => {}, onNew: () => {}, onNotifications: () => {} };
  let tree;
  try {
    tree = await mount(Screen, props);
    await RTR.act(async () => { await tick(); await tick(); });
    assert.ok(bridge, 'the main screen is mounted after its first PAGE/MAP');
    const listBounds = [19.1, 45.1, 19.9, 45.9], mapBounds = [19, 45, 20, 46];
    await RTR.act(async () => { bridge.actions.onArea(listBounds, mapBounds); await tick(); await tick(); });
    const count = mode => rpc.calls.filter(call => call.request.mode === mode).length;
    const afterFirst = { page: count('PAGE'), map: count('MAP') };
    assert.deepEqual(bridge.snapshot.view.area, listBounds);

    await RTR.act(async () => { bridge.actions.onArea([...listBounds], [...mapBounds]); await tick(); await tick(); });
    assert.equal(count('PAGE'), afterFirst.page, 'same visible area does not reissue PAGE');
    assert.equal(count('MAP'), afterFirst.map, 'same map frame does not reissue MAP');

    const sameWireArea = [19.10000001, 45.1, 19.9, 45.9];
    await RTR.act(async () => { bridge.actions.onArea(sameWireArea, [...mapBounds]); await tick(); await tick(); });
    assert.equal(count('PAGE'), afterFirst.page, 'native sub-grid jitter does not reissue the same PAGE bounds');
    assert.equal(count('MAP'), afterFirst.map, 'native sub-grid jitter does not reissue the same MAP frame');

    const movedFrame = [19.2, 45, 20.2, 46];
    const gate = deferred(); nextPageGate = gate;
    await RTR.act(async () => { bridge.actions.onArea([...listBounds], movedFrame); await tick(); });
    const duringMove = { page: count('PAGE'), map: count('MAP') };
    await RTR.act(async () => { bridge.actions.onArea(sameWireArea, [...movedFrame]); await tick(); });
    assert.equal(count('PAGE'), duringMove.page, 'a second native report shares the pending PAGE');
    assert.equal(count('MAP'), duringMove.map, 'a second native report shares the pending MAP');
    gate.resolve();
    await RTR.act(async () => { await tick(); await tick(); });
    assert.equal(count('MAP'), afterFirst.map + 1, 'a genuinely changed map frame still refreshes markers');

    await RTR.act(async () => { await coordinator.showPoint({ lat: 45.25, lng: 19.84 }); });
    const pageAtPoint = count('PAGE');
    assert.ok(coordinator.snapshot().view.pinPlace, 'the list is now scoped to one point');
    await RTR.act(async () => { bridge.actions.onArea([...listBounds], movedFrame); await tick(); await tick(); });
    assert.equal(count('PAGE'), pageAtPoint + 1, 'a map move leaves the point-only list even for the same bounds');
  } finally {
    if (tree) await unmount(tree);
    coordinator.retire();
  }
});
