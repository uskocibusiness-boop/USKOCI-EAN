'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, target, press, unmount } = require('./ux-component-harness.cjs');

// Production panel/state logic, with inert native drawing and no geocoder/API calls.
async function panel({ mode = 'filters', view: patch = {}, snapshot: override = {} } = {}) {
  const host = name => props => React.createElement(name, props, props.header, props.children, props.footer);
  const h = createHarness({
    'src/data/needClientService.ts': { readPublicNeedDetail() { throw Error('No API in this test'); } },
    'src/data/productionLocationResolver.ts': { createProductionLocationResolver: () => ({
      cancel() {}, search() { throw Error('No geocoder in this test'); },
    }) },
    'src/ui/system/textScale.ts': { useTextScale: () => 1 },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: host('ChromeIconButton') },
    'src/ui/system/Disclosure.tsx': { TurningCaret: host('TurningCaret') },
    'src/ui/system/FlowFooter.tsx': { FlowFooter: host('FlowFooter') },
    'src/ui/v2/discovery/DateRangeGrid.tsx': { DateRangeGrid: host('DateRangeGrid') },
    'src/ui/v2/discovery/PlacePicker.tsx': { PlacePicker: host('PlacePicker'), PLACE_WORDS: {} },
    'src/ui/v2/discovery/SearchBackdrop.tsx': { useReducedTransparency: () => true, searchBackdropKind: () => 'dim' },
    'src/ui/v2/discovery/SearchParts.tsx': Object.fromEntries(['Choice', 'GroupTitle', 'PlaceRow', 'SearchField'].map(name => [name, host(name)])),
    'src/ui/v2/discovery/SearchSheet.tsx': { SearchSheet: host('SearchSheet') },
  });
  h.native.Keyboard = { dismiss() {}, isVisible: () => false };
  h.native.useWindowDimensions = () => ({ width: 390 });
  const { initialMarketplaceView } = h.load('src/data/marketplaceView.ts');
  const { discoveryV1SearchPreviewKey } = h.load('src/data/discoveryV1SearchOwner.ts');
  const { DiscoverySearchPanel, draftOf } = h.load('src/ui/v2/discovery/DiscoverySearchPanel.tsx');
  const view = { ...initialMarketplaceView(), where: 'onsite', ...patch };
  const applied = [], drafts = [], closed = [];
  const onDraft = (draft, area) => { drafts.push({ draft, area }); };
  const props = { mode, view, now: new Date('2026-12-14T12:00:00Z'), reduced: true, mapArea: null,
    onApply: (...args) => applied.push(args), onClose: () => closed.push(true),
    p6Search: { onDraft, onNextPlaces() {}, snapshot: {
      active: true, generation: 1, key: discoveryV1SearchPreviewKey({ ...view, ...draftOf(view), placeSearch: '' }, null),
      status: 'ready', count: 0, undated: 0, availability: null, tasks: [], places: [], parts: [],
      placeHasMore: false, placePaging: false, everywhere: 0, inMapArea: 0, facetError: false, ...override,
    } },
  };
  const tree = await mount(DiscoverySearchPanel, props);
  return { tree, applied, drafts, closed, view, draftOf,
    async updateSnapshot(patch) {
      props.p6Search = { ...props.p6Search, snapshot: { ...props.p6Search.snapshot, ...patch } };
      await RTR.act(async () => tree.update(React.createElement(DiscoverySearchPanel, props)));
    },
    async confirmDraft(count = 0) {
      const latest = drafts.at(-1);
      await this.updateSnapshot({ status: 'ready', count,
        key: discoveryV1SearchPreviewKey({ ...view, ...latest.draft }, latest.area) });
    },
  };
}

test('V17 valid zero-result filters apply the same choice once, without resetting query, scope or camera', async () => {
  const h = await panel({ view: { query: 'krečenje', price: 'MY_PRICE', minBudgetRsd: 3000, when: 'today', forMe: true,
    viewport: { center: [19.84, 45.25], bounds: [19.8, 45.2, 19.9, 45.3], zoom: 12 } } });
  try {
    const action = target(h.tree, 'Prikažite 0 zadataka');
    assert.equal(action.props.disabled, false);
    await RTR.act(async () => { action.props.onPress(); action.props.onPress(); });
    assert.equal(h.applied.length, 1, 'repeated tap during close does not apply twice');
    assert.deepEqual(h.applied[0], [h.draftOf(h.view), { clearMapPlace: false }]);
    assert.equal(h.closed.length, 1);
    assert.equal(h.applied[0][0].query, 'krečenje');
    assert.equal(h.applied[0][0].minBudgetRsd, 3000);
    assert.ok(!Object.hasOwn(h.applied[0][0], 'forMe'), 'scope remains owned by the existing view');
    assert.ok(!Object.hasOwn(h.applied[0][0], 'viewport'), 'filter application does not replace the map camera');
  } finally { await unmount(h.tree); }
});

test('zero-result search can apply from the keyboard and keeps its query', async () => {
  const h = await panel({ mode: 'search', view: { query: 'popravka čembala', where: 'remote' } });
  try {
    const input = h.tree.root.findByType('SearchField');
    await RTR.act(async () => input.props.onSubmit());
    assert.equal(h.applied.length, 1);
    assert.equal(h.applied[0][0].query, 'popravka čembala');
    assert.equal(h.applied[0][0].where, 'remote');
  } finally { await unmount(h.tree); }
});

test('a stale or unknown count is never displayed or applied as an authoritative zero', async () => {
  const h = await panel({ snapshot: { key: 'an older choice' } });
  try {
    assert.equal(target(h.tree, 'Učitavamo zadatke…').props.disabled, true);
    await h.confirmDraft();
    assert.equal(target(h.tree, 'Prikažite 0 zadataka').props.disabled, false);
    await h.updateSnapshot({ status: 'loading', count: null });
    assert.equal(target(h.tree, 'Učitavamo zadatke…').props.disabled, true);
    for (const invalid of [null, -1, 0.5, NaN]) {
      await h.updateSnapshot({ status: 'ready', count: invalid });
      const before = h.drafts.length;
      await press(target(h.tree, 'Pokušajte ponovo'));
      assert.equal(h.drafts.length, before + 1, 'unknown membership retries the preview');
      assert.equal(h.applied.length, 0);
    }
    await h.updateSnapshot({ status: 'error', count: 0 });
    await press(target(h.tree, 'Pokušajte ponovo'));
    assert.equal(h.applied.length, 0, 'a failed read is not empty membership');
  } finally { await unmount(h.tree); }
});

test('invalid price and unconfirmed place still block an otherwise valid empty choice', async () => {
  const h = await panel();
  try {
    // V30 rows: a filter's choices are under its row, opened by tapping it.
    await RTR.act(async () => target(h.tree, 'Cena').props.onPress());
    const price = h.tree.root.findAll(n => n.type === 'TextInput' && n.props.testID === 'filters-min-budget-input')[0];
    await RTR.act(async () => price.props.onChangeText('0'));
    await h.confirmDraft();
    assert.equal(target(h.tree, 'Proverite najmanju cenu').props.disabled, true);
    await RTR.act(async () => price.props.onChangeText(''));
    await h.confirmDraft();
    await RTR.act(async () => target(h.tree, 'Mesto').props.onPress());
    const place = h.tree.root.findAll(n => n.type === 'TextInput' && n.props.testID === 'filters-place-input')[0];
    await RTR.act(async () => place.props.onChangeText('Novi Sad'));
    assert.equal(target(h.tree, 'Izaberite potvrđeno mesto').props.disabled, true);
    assert.equal(h.applied.length, 0);
  } finally { await unmount(h.tree); }
});

test('filtered empty state offers editing first and retains the distinct clear action', async () => {
  const h = createHarness({
    'src/ui/system/StateView.tsx': { StateView: props => React.createElement('StateView', props) },
    'src/ui/system/Skeleton.tsx': { SkeletonList: 'SkeletonList' },
  });
  const { DiscoveryListState } = h.load('src/ui/v2/discovery/DiscoveryListState.tsx');
  const events = [];
  const tree = await mount(DiscoveryListState, { compact: true, clearAllLabel: 'Poništite filtere', state: {
    kind: 'filtered', onEdit: () => events.push('edit'), onClear: () => events.push('clear'),
  } });
  try {
    const state = tree.root.findByType('StateView');
    assert.equal(state.props.title, 'Nema zadataka za ovaj izbor');
    assert.equal(state.props.primary.label, 'Izmenite filtere');
    assert.equal(state.props.quiet.label, 'Poništite filtere');
    await RTR.act(async () => state.props.primary.onPress());
    assert.deepEqual(events, ['edit'], 'editing does not reset the active choice');
    await RTR.act(async () => state.props.quiet.onPress());
    assert.deepEqual(events, ['edit', 'clear']);
  } finally { await unmount(tree); }
});
