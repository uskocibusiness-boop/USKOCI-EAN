'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');
const { clients, rpcFor, item } = require('./p6-discovery-integration-harness.cjs');

const tick = () => new Promise(resolve => setImmediate(resolve));

test('a newer PAGE revision or MAP bucket count refreshes the selected place card through POINT_MEMBERS', async () => {
  let revision = 1, members = 2, memberReads = 0, bridge;
  const point = { lat: 45.25, lng: 19.84 }, key = '45.25,19.84';
  const marker = { kind: 'PLACE', key, point, taskCount: 2 };
  const asOf = '2026-11-08T12:01:01.123456Z';
  const rpc = rpcFor(request => {
    const filterKey = require('node:crypto').createHash('md5').update(JSON.stringify(request.filter)).digest('hex');
    const anchor = request.anchor ?? { version: 'DISCOVERY_V1', filterKey,
      timeAt: '2026-11-08T12:01:00.000001Z', publishedThrough: '2026-11-08T12:01:00.000001Z', expiresAt: '2026-11-08T12:31:00.000001Z' };
    const rows = [item(1, { revision }), item(2), ...(members === 3 ? [item(3)] : [])];
    if (request.mode === 'MAP') return { version: 'DISCOVERY_V1', mode: 'MAP', asOf, filterKey, anchor,
      coverageBounds: request.bounds, effectiveGrid: 8, wholeBounds: [19.8, 45.2, 19.9, 45.3], buckets: [{ ...marker, taskCount: members }],
      counts: { kind: 'exact_live', observedAt: asOf, mapped: members, withoutPoint: 0 } };
    assert.equal(request.mode, 'PAGE');
    if (request.scope.kind === 'POINT_MEMBERS') memberReads++;
    return { version: 'DISCOVERY_V1', mode: 'PAGE', asOf, filterKey, anchor, items: rows, hasMore: false, nextCursor: null,
      counts: { kind: 'exact_live', observedAt: asOf, mapped: members, listed: members, inArea: members, withoutPoint: 0, undated: members },
      availability: { hasKnownWorkMode: true, hasKnownSchedule: false, priceModes: ['MY_PRICE'] } };
  });
  const integration = clients(rpc.client);
  let coordinator;
  const h = createHarness({
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/data/discoveryV1ClientTransport.ts': { createDiscoveryV1SupabaseTransport: () => integration.transport, DISCOVERY_V1_FOR_ME_REFUSED: 'refused' },
    'src/data/discoveryV1Trace.ts': { discoveryV1ErrorCode: () => 'error', traceDiscoveryV1: () => {} },
    'src/data/discoveryV1OverlayOwner.ts': { createDiscoveryV1ExistingOverlayLoaders: () => ({}) },
    'src/data/discoveryV1RouteCoordinator.ts': { createDiscoveryV1RouteCoordinator: (...args) => {
      coordinator = integration.load('src/data/discoveryV1RouteCoordinator.ts').createDiscoveryV1RouteCoordinator(...args);
      return coordinator;
    },
      discoveryV1RouteIntentKey: value => JSON.stringify([value.query ?? '', value.place ?? null, value.where ?? 'any']) },
    'src/data/marketplaceView.ts': { pointKey: p => `${p.lat},${p.lng}` },
    'src/data/discoveryWorkMode.ts': { discoveryWorkMode: value => value },
    'src/data/discoveryV1PresentationBridge.tsx': { DiscoveryV1PresentationBridge: props => { bridge = props; return React.createElement('Bridge', props); } },
    'src/data/discoveryV1PresentationBridge.ts': { DiscoveryV1PresentationBridge: props => { bridge = props; return React.createElement('Bridge', props); } },
    'src/ui/v2/discovery/DiscoveryListState.tsx': { DiscoveryListState: () => React.createElement('ListState') },
    'src/ui/v2/discovery/discoveryWords.ts': { CLEAR_ALL: 'Clear' },
  });
  const Screen = h.load('src/ui/v2/discovery/DiscoveryV1Screen.tsx').DiscoveryV1Screen;
  let tree;
  try {
    tree = await mount(Screen, { activity: {}, source: {}, scopeKey: 'account:visit',
      initialView: integration.view({ where: 'onsite', area: [19.8, 45.2, 19.9, 45.3] }), isCurrent: () => true,
      onPersistView: () => {}, onOpen: () => {}, onProfile: () => {}, onNew: () => {}, onNotifications: () => {} });
    await RTR.act(async () => { await tick(); await tick(); });
    await RTR.act(async () => { bridge.actions.onSelectMarker(marker); await tick(); await tick(); });
    assert.equal(bridge.snapshot.peek?.kind, 'PLACE');
    assert.equal(bridge.snapshot.peek.items[0].revision, 1);
    assert.equal(memberReads, 1);
    revision = 2;
    await RTR.act(async () => { bridge.actions.onArea([19.81, 45.21, 19.91, 45.31]); await tick(); await tick(); await tick(); });
    assert.equal(bridge.snapshot.peek?.items[0].revision, 2, 'the open card follows the newer public PAGE row');
    assert.equal(memberReads, 2, 'member ownership is revalidated by POINT_MEMBERS');
    members = 3;
    await RTR.act(async () => { bridge.actions.onViewportSettled([19.7, 45.1, 19.98, 45.4]); await tick(); await tick(); await tick(); await tick(); await tick(); });
    assert.equal(bridge.snapshot.peek?.totalCount, 3, 'a quiet MAP count change refreshes the open place card');
    assert.equal(bridge.snapshot.peek?.items.length, 3);
    assert.equal(memberReads, 3, 'the new bucket count requests current members once');
  } finally {
    if (tree) await unmount(tree);
    coordinator?.retire();
  }
});
