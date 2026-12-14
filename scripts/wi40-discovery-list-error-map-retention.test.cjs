'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('a failed list refresh keeps the mounted native map and its pins', async () => {
  let mapMounts = 0, mapUnmounts = 0;
  function NativeMap() {
    React.useEffect(() => { mapMounts++; return () => { mapUnmounts++; }; }, []);
    return React.createElement('NativeMap');
  }
  const host = name => props => React.createElement(name, props, props.children);
  const shared = initial => ({ value: initial, get() { return this.value; }, set(next) { this.value = typeof next === 'function' ? next(this.value) : next; } });
  const h = createHarness({
    'react-native': {
      View: 'View', Text: 'Text', ActivityIndicator: 'ActivityIndicator', Keyboard: { dismiss() {} },
      BackHandler: { addEventListener: () => ({ remove() {} }) }, AccessibilityInfo: { announceForAccessibility() {} },
      AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) },
      Animated: { View: 'AnimatedView', Value: class { constructor(value) { this.value = value; } setValue(value) { this.value = value; } },
        timing: () => ({ start: callback => callback?.({ finished: true }), stop() {} }) },
      Easing: { linear: x => x, bezier: () => x => x }, Platform: { OS: 'android' },
      StyleSheet: { create: x => x, absoluteFill: {}, hairlineWidth: 1 }, useWindowDimensions: () => ({ width: 390, height: 800, fontScale: 1 }),
    },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView', SafeAreaInsetsContext: React.createContext({ bottom: 0 }) },
    'expo-router': { useIsFocused: () => true },
    'react-native-reanimated': { __esModule: true, default: { View: 'AnimatedView' }, runOnJS: fn => fn,
      useAnimatedReaction: () => {}, useAnimatedStyle: () => ({}), useSharedValue: shared },
    'react-native-gesture-handler': { State: { ACTIVE: 4 } },
    '@gorhom/bottom-sheet': { ANIMATION_STATUS: { RUNNING: 1 }, BottomSheetFlatList: 'BottomSheetFlatList',
      SCROLLABLE_STATUS: { UNLOCKED: 1 }, SHEET_STATE: { EXTENDED: 1 },
      useBottomSheetInternal: () => ({}), useScrollEventsHandlersDefault: () => ({}) },
    'phosphor-react-native': { Crosshair: host('Crosshair') },
    '@react-native-async-storage/async-storage': { __esModule: true, default: { getItem: async () => null, setItem: async () => {} } },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw Error('No API in mounted UI test'); } },
    'src/data/confirmedDiscoveryMapPlace.ts': { readSettledMapPlace: async () => null, settledMapPlaceMatches: () => false, writeSettledMapPlace: async () => {} },
    'src/ui/v2/DiscoveryMap.tsx': { DiscoveryMap: NativeMap },
    'src/ui/v2/discovery/DiscoveryListSheet.tsx': { DiscoveryListSheet: host('DiscoveryListSheet'), SNAP: { peek: 0, half: 1, full: 2 } },
    'src/ui/v2/discovery/DiscoveryPeek.tsx': { DiscoveryPeek: host('DiscoveryPeek') },
    'src/ui/v2/discovery/DiscoveryListState.tsx': { DiscoveryListState: host('DiscoveryListState') },
    'src/ui/v2/discovery/DiscoverySearchBar.tsx': { BAR_TOP: 12,
      DiscoverySearchBar: props => React.createElement('DiscoverySearchBar', props, props.modes, props.chips, props.children),
      ForMeNotice: host('ForMeNotice'), NearbyNotice: host('NearbyNotice') },
    'src/ui/v2/discovery/DiscoveryChipRow.tsx': { DiscoveryChipRow: host('DiscoveryChipRow'), DiscoveryModeRow: host('DiscoveryModeRow') },
    'src/ui/v2/discovery/DiscoverySearchPanel.tsx': { DiscoverySearchPanel: host('DiscoverySearchPanel') },
    'src/ui/v2/discovery/useNearbyMap.ts': { useNearbyMap: () => ({ busy: false, me: null, target: null, consume() {}, find: async () => {} }) },
    'src/ui/v2/discovery/recentSearches.ts': { useRecentSearches: () => ({ searches: [], add() {} }) },
    'src/ui/v2/discovery/zadaciBar.ts': { useZadaciBar: () => null, useZadaciBarMotion: () => ({ announce() {} }) },
  });
  const { DiscoveryPresentation } = h.load('src/ui/v2/DiscoveryPresentation.tsx');
  const { initialMarketplaceView } = h.load('src/data/marketplaceView.ts');
  const item = { id: '70000000-0000-4000-8000-000000000001', naslov: 'Čas francuskog',
      detalji: { rezimLokacije: 'STATIONARY' }, priblizno: { lat: 45.25, lng: 19.84 },
      uslovi: [], rezimCene: 'OFFERS', pokrivenost: { preostalo: 1 } };
  const marker = { kind: 'TASK', key: `task:${item.id}`, taskId: item.id, taskCount: 1,
      point: { lat: 45.25, lng: 19.84 } };
  const seam = { map: { markers: [marker], selectedKey: null, wholeBounds: [19, 45, 20, 46], onSelect() {} },
      peek: null, counts: { listed: 1, mapped: 1, withoutPoint: 0, undated: 0 },
      pageHasMore: false, onArea() {}, onClearPeek() {}, onShowPlace() {}, onShowAll() {}, onNextPage() {} };
  const loaded = { items: [item], loading: false, refreshing: false, error: false, p6Seam: seam,
    scopeKey: 'test-account', view: initialMarketplaceView(), onView() {}, onRefresh() {}, onOpen() {}, onProfile() {} };
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryPresentation, loaded)); });
    assert.equal(mapMounts, 1, 'the P6 page mounts its map once');
    assert.deepEqual(tree.root.findByType(NativeMap).props.items, [item], 'the loaded page supplies map prices');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryPresentation, { ...loaded, error: true })); });
    assert.deepEqual(tree.root.findByType(NativeMap).props.items, [item],
      'a list read failure leaves the last public task facts with the retained map');
    assert.equal(mapMounts, 1, 'a list read failure does not remount the native map');
    assert.equal(mapUnmounts, 0, 'a list read failure does not retire the independent native map');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryPresentation, loaded)); });
    assert.equal(mapMounts, 1, 'retry reuses the map and camera instead of reloading tiles and pins');
    const place = { kind: 'PLACE', key: '45.25,19.84', point: marker.point, taskCount: 2 };
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryPresentation, {
      ...loaded, p6Seam: { ...seam, map: { ...seam.map, markers: [place], selectedKey: place.key },
        peek: { key: 'place:45.25:19.84', item: null, place: [item], placeTotalCount: 1 } },
    })); });
    assert.equal(tree.root.findAllByType('DiscoveryPeek').length, 1,
      'a live place with one remaining task still opens a card the person can use or close');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryPresentation, loaded)); });
    assert.equal(tree.root.findAllByType('DiscoveryPeek').length, 0, 'clearing the place closes the card');
    assert.equal(mapMounts, 1, 'closing the card keeps the same native map and its other pins');

    // V17: each mode capsule toggles its membership in the existing union.
    // The last enabled mode stays on; neither click invents a second reader or a location.
    for (const where of ['any', 'onsite', 'remote', undefined]) {
      for (const clicked of ['onsite', 'remote']) {
        const changes = [];
        const scope = { ...loaded, view: { ...loaded.view, where, query: 'čas', forMe: true, price: 'MY_PRICE' },
          onView: value => changes.push(value) };
        await RTR.act(async () => tree.update(React.createElement(DiscoveryPresentation, scope)));
        const chips = tree.root.findByType('DiscoveryModeRow').props.chips;
        const onsite = chips.find(chip => chip.key === 'where:onsite');
        const remote = chips.find(chip => chip.key === 'where:remote');
        assert.equal(onsite.selected, where !== 'remote', `onsite membership in ${where ?? 'legacy any'}`);
        assert.equal(remote.selected, where !== 'onsite', `remote membership in ${where ?? 'legacy any'}`);
        const before = changes.length, beforeTapMounts = mapMounts;
        await RTR.act(async () => (clicked === 'onsite' ? onsite : remote).onPress());
        if (where === clicked) {
          assert.equal(changes.length, before, 'the last enabled mode stays selected without another read intent');
        } else {
          const next = changes.at(-1), both = where == null || where === 'any';
          assert.equal(next.where, both ? clicked === 'onsite' ? 'remote' : 'onsite' : 'any');
          assert.equal(next.query, 'čas');assert.equal(next.forMe, true);assert.equal(next.price, 'MY_PRICE');
          assert.equal(next.selectedId, null);assert.equal(next.selectedPlace, null);
        }
        assert.equal(mapMounts, beforeTapMounts, 'a capsule emits only a view choice; it does not mount a second map');
      }
    }
    // The existing REMOTE presentation omits the map; returning to a physical scope mounts it normally.
    const mapMountsAfterScopes = mapMounts;

    // V17: a valid empty choice can be edited in place, including while its next read is pending.
    const changes = [];
    const filtered = { ...loaded, items: [], view: { ...loaded.view, query: 'krečenje', where: 'onsite', price: 'MY_PRICE', forMe: true },
      onView: value => changes.push(value), p6Seam: { ...seam, counts: { listed: 0, mapped: 0, withoutPoint: 0, undated: 0 } } };
    await RTR.act(async () => tree.update(React.createElement(DiscoveryPresentation, filtered)));
    await RTR.act(async () => tree.update(React.createElement(DiscoveryPresentation, { ...filtered, refreshing: true })));
    const emptyState = tree.root.findByType('BottomSheetFlatList').props.ListEmptyComponent.props.children.props.state;
    assert.equal(emptyState.kind, 'filtered');
    const beforeEditing = changes.length;
    await RTR.act(async () => emptyState.onEdit());
    const panel = tree.root.findByType('DiscoverySearchPanel');
    assert.equal(panel.props.mode, 'filters');
    assert.deepEqual(panel.props.view, filtered.view, 'editing starts from the exact applied choice and profile scope');
    await RTR.act(async () => panel.props.onClose());
    assert.equal(changes.length, beforeEditing, 'opening and cancelling the edit does not clear conditions or change the view');
    assert.equal(mapMounts, mapMountsAfterScopes, 'editing an empty choice retains the native map');
  } finally {
    if (tree) await RTR.act(async () => { tree.unmount(); });
  }
});
