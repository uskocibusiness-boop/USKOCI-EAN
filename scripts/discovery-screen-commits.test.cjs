'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

function screenHarness() {
  const initialView = { mode: 'all', pages: 1, sheet: 'closed', forMe: false };
  let view = initialView;
  let loadingMore = false;
  let renders = 0;
  let bridgeProps;
  let resolvePage;
  let holdUpdates = false;
  const pendingUpdates = [];
  const persisted = [];
  const screen = () => ({ active: true, view, items: [], mapMarkers: [], mapRead: null, peek: null });
  const coordinator = {
    snapshot: () => ({ active: true, view, screen: screen(), overlay: {}, search: {}, selectedMarkerKey: null, replacing: false, loadingMore }),
    restore: async next => { view = next; return { kind: 'applied' }; },
    updateView: next => { view = next; return holdUpdates
      ? new Promise(resolve => pendingUpdates.push(resolve)) : Promise.resolve({ kind: 'passive' }); },
    nextPage: () => resolvePage ? (loadingMore = true, new Promise(resolve => { resolvePage = resolve; })) : Promise.resolve({ kind: 'noop' }),
    retire: () => {},
  };
  const h = createHarness({
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/data/discoveryV1ClientTransport.ts': { createDiscoveryV1SupabaseTransport: () => ({}), DISCOVERY_V1_FOR_ME_REFUSED: 'refused' },
    'src/data/discoveryV1Trace.ts': { discoveryV1ErrorCode: () => 'error', traceDiscoveryV1: () => {} },
    'src/data/discoveryV1OverlayOwner.ts': { createDiscoveryV1ExistingOverlayLoaders: () => ({}), discoveryV1OverlayRelation: () => ({ kind: 'NONE' }) },
    'src/data/discoveryV1RouteCoordinator.ts': { createDiscoveryV1RouteCoordinator: () => coordinator },
    'src/data/marketplaceView.ts': { pointKey: p => `${p.lat},${p.lng}` },
    'src/data/discoveryWorkMode.ts': { discoveryWorkMode: next => next },
    'src/data/discoveryV1PresentationBridge.tsx': { DiscoveryV1PresentationBridge: props => { renders++; bridgeProps = props; return React.createElement('Bridge', props); } },
    'src/data/discoveryV1PresentationBridge.ts': { DiscoveryV1PresentationBridge: props => { renders++; bridgeProps = props; return React.createElement('Bridge', props); } },
    'src/ui/v2/discovery/DiscoveryListState.tsx': { DiscoveryListState: () => React.createElement('ListState') },
    'src/ui/v2/discovery/discoveryWords.ts': { CLEAR_ALL: 'Clear' },
  });
  const { DiscoveryV1Screen } = h.load('src/ui/v2/discovery/DiscoveryV1Screen.tsx');
  const props = { activity: {}, source: {}, scopeKey: 'account:visit', initialView, isCurrent: () => true,
    onPersistView: next => persisted.push(next), onOpen: () => {}, onProfile: () => {}, onNew: () => {}, onNotifications: () => {} };
  return { DiscoveryV1Screen, props, persisted, get bridge() { return bridgeProps; }, get renders() { return renders; },
    holdUpdates() { holdUpdates = true; }, settleUpdate(index, kind) { pendingUpdates[index]({ kind }); },
    pendingPage() { resolvePage = true; }, settlePage(kind) { assert.equal(typeof resolvePage, 'function'); loadingMore = false; resolvePage({ kind }); resolvePage = null; } };
}

test('Discovery screen publishes one passive view and skips a rejected paging request', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  assert.equal(h.persisted.length, 1, 'initial restore persists its view');
  const next = { ...h.bridge.snapshot.view, sheet: 'half' };
  await RTR.act(async () => h.bridge.onView(next));
  assert.deepEqual(h.persisted, [h.props.initialView, next], 'passive view reaches route once');
  assert.equal(h.bridge.snapshot.view.sheet, 'half');
  const renders = h.renders;
  await RTR.act(async () => h.bridge.actions.onNextPage());
  assert.equal(h.renders, renders, 'no-op paging does not remount or rerender the map presentation');
  assert.equal(h.persisted.length, 2, 'no-op paging does not persist the same view');
  await unmount(tree);
});

test('paging that starts and then returns no-op clears its pending indicator', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  // The coordinator exposes the synchronous pending state before its read settles.
  h.pendingPage();
  const nextPage = h.bridge.actions.onNextPage;
  await RTR.act(async () => { nextPage(); });
  assert.equal(h.bridge.loadingMore, true, 'the started read shows its pending state');
  await RTR.act(async () => h.settlePage('noop'));
  assert.equal(h.bridge.loadingMore, false);
  assert.equal(h.persisted.length, 1, 'settling a no-op does not persist the same view');
  await unmount(tree);
});

test('late stale view completion cannot republish or replace the newer view', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  h.holdUpdates();
  await RTR.act(async () => h.bridge.onView({ ...h.bridge.snapshot.view, sheet: 'half' }));
  await RTR.act(async () => h.bridge.onView({ ...h.bridge.snapshot.view, sheet: 'open' }));
  const renders = h.renders;
  await RTR.act(async () => h.settleUpdate(0, 'stale'));
  assert.equal(h.renders, renders, 'stale completion does not republish the presentation');
  assert.equal(h.bridge.snapshot.view.sheet, 'open');
  assert.equal(h.persisted.length, 3, 'the stale completion does not persist again');
  await RTR.act(async () => h.settleUpdate(1, 'passive'));
  await unmount(tree);
});
