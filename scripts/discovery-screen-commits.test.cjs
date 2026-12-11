'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

function screenHarness() {
  const initialView = { mode: 'all', pages: 1, sheet: 'closed', forMe: false };
  let view = initialView;
  let loadingMore = false;
  let peek = null;
  let selectedMarkerKey = null;
  let renders = 0;
  let bridgeProps;
  let resolvePage;
  let holdUpdates = false;
  let holdSelection = false;
  let failRefresh = false;
  let failPreview = false;
  let previews = 0;
  const pendingUpdates = [];
  const pendingSelections = [];
  const persisted = [];
  const screen = () => ({ active: true, view, items: [], mapMarkers: [], mapRead: null, peek });
  const coordinator = {
    snapshot: () => ({ active: true, view, screen: screen(), overlay: {}, search: {}, selectedMarkerKey, replacing: false, loadingMore }),
    peekNow: () => peek,
    selectMarker: marker => { peek = { kind: 'TASK', item: { id: marker.taskId } }; selectedMarkerKey = marker.key;
      return holdSelection ? new Promise(resolve => pendingSelections.push(resolve)) : Promise.resolve({ kind: 'TASK', applied: true }); },
    clearPeek: () => { peek = null; selectedMarkerKey = null; },
    restore: async next => { view = next; return { kind: 'applied' }; },
    open: async () => { if (failRefresh) throw Error('PAGE unavailable'); return { kind: 'applied' }; },
    previewSearch: async () => { previews++; if (failPreview) throw Error('preview unavailable'); return { kind: 'applied' }; },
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
    'src/data/discoveryV1RouteCoordinator.ts': { createDiscoveryV1RouteCoordinator: () => coordinator,
      discoveryV1RouteIntentKey: value => JSON.stringify([value.query ?? '', value.place ?? null, value.where ?? 'any']) },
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
    get previews() { return previews; }, failRefresh(value) { failRefresh = value; }, failPreview(value) { failPreview = value; },
    holdUpdates() { holdUpdates = true; }, settleUpdate(index, kind) { pendingUpdates[index]({ kind }); },
    holdSelection() { holdSelection = true; }, settleSelection() { pendingSelections.shift()({ kind: 'TASK', applied: true }); },
    pendingPage() { resolvePage = true; }, settlePage(kind) { assert.equal(typeof resolvePage, 'function'); loadingMore = false; resolvePage({ kind }); resolvePage = null; } };
}

test('search preview cannot clear or create a main PAGE failure', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  const preview = async query => {
    await RTR.act(async () => {
      h.bridge.actions.onSearchDraft({ query }, null);
      await new Promise(resolve => setTimeout(resolve, 320));
    });
  };
  try {
    h.failRefresh(true);
    await RTR.act(async () => h.bridge.onRefresh());
    assert.equal(h.bridge.error, true, 'failed main PAGE remains visible');
    await preview('selidba');
    assert.equal(h.previews, 1);
    assert.equal(h.bridge.error, true, 'preview success does not repair the main PAGE');

    h.failRefresh(false);
    await RTR.act(async () => h.bridge.onRefresh());
    assert.equal(h.bridge.error, false, 'a successful main PAGE does repair its own error');
    h.failPreview(true);
    await preview('ciscenje');
    assert.equal(h.previews, 2);
    assert.equal(h.bridge.error, false, 'preview failure does not invalidate the main PAGE');
  } finally { await unmount(tree); }
});

test('applying a search retires its queued draft preview while sheet changes leave preview intact', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  try {
    await RTR.act(async () => h.bridge.actions.onSearchDraft({ query: 'selidba' }, null));
    await RTR.act(async () => h.bridge.onView({ ...h.bridge.snapshot.view, sheet: 'half' }));
    await RTR.act(async () => new Promise(resolve => setTimeout(resolve, 320)));
    assert.equal(h.previews, 1, 'a passive sheet change does not cancel an open search preview');

    await RTR.act(async () => h.bridge.actions.onSearchDraft({ query: 'ciscenje' }, null));
    await RTR.act(async () => h.bridge.onView({ ...h.bridge.snapshot.view, query: 'ciscenje' }));
    await RTR.act(async () => new Promise(resolve => setTimeout(resolve, 320)));
    assert.equal(h.previews, 1, 'the closed panel does not issue a draft PAGE/PLACES after the applied filter');
  } finally { await unmount(tree); }
});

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

test('a known pin card still appears on the next frame while its exact read is pending', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  const previousFrame = globalThis.requestAnimationFrame;
  const frames = [];
  globalThis.requestAnimationFrame = callback => { frames.push(callback); return frames.length; };
  try {
    h.holdSelection();
    await RTR.act(async () => { h.bridge.actions.onSelectMarker({ kind: 'TASK', key: 'task:one', taskId: 'one' }); });
    assert.equal(frames.length, 1);
    const beforeCard = h.renders;
    await RTR.act(async () => { frames.shift()(); });
    assert.equal(h.renders, beforeCard + 1);
    assert.equal(h.bridge.snapshot.peek?.item.id, 'one');
    await RTR.act(async () => { h.settleSelection(); await new Promise(resolve => setImmediate(resolve)); });
  } finally {
    globalThis.requestAnimationFrame = previousFrame;
    await unmount(tree);
  }
});

test('a completed exact pin read does not publish the same card again on the next frame', async () => {
  const h = screenHarness();
  const tree = await mount(h.DiscoveryV1Screen, h.props);
  const previousFrame = globalThis.requestAnimationFrame;
  const frames = [];
  globalThis.requestAnimationFrame = callback => { frames.push(callback); return frames.length; };
  try {
    await RTR.act(async () => { h.bridge.actions.onSelectMarker({ kind: 'TASK', key: 'task:one', taskId: 'one' });
      await new Promise(resolve => setImmediate(resolve)); });
    assert.equal(h.bridge.snapshot.peek?.item.id, 'one');
    assert.equal(frames.length, 1);
    const afterRead = h.renders;
    await RTR.act(async () => { frames.shift()(); });
    assert.equal(h.renders, afterRead, 'the authoritative read already published this card');
  } finally {
    globalThis.requestAnimationFrame = previousFrame;
    await unmount(tree);
  }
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
