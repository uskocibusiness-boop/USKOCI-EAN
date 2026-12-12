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
    'src/ui/v2/discovery/DiscoverySearchBar.tsx': { BAR_TOP: 12, DiscoverySearchBar: host('DiscoverySearchBar'), ForMeNotice: host('ForMeNotice'), NearbyNotice: host('NearbyNotice') },
    'src/ui/v2/discovery/DiscoveryChipRow.tsx': { DiscoveryChipRow: host('DiscoveryChipRow') },
    'src/ui/v2/discovery/DiscoverySearchPanel.tsx': { DiscoverySearchPanel: host('DiscoverySearchPanel') },
    'src/ui/v2/discovery/useNearbyMap.ts': { useNearbyMap: () => ({ busy: false, me: null, target: null, consume() {}, find: async () => {} }) },
    'src/ui/v2/discovery/recentSearches.ts': { useRecentSearches: () => ({ searches: [], add() {} }) },
    'src/ui/v2/discovery/zadaciBar.ts': { useZadaciBar: () => null, useZadaciBarMotion: () => ({ announce() {} }) },
  });
  const { DiscoveryPresentation } = h.load('src/ui/v2/DiscoveryPresentation.tsx');
  const { initialMarketplaceView } = h.load('src/data/marketplaceView.ts');
  const base = { items: [], loading: false, refreshing: false, error: false,
    scopeKey: 'test-account', view: initialMarketplaceView(), onView() {}, onRefresh() {}, onOpen() {}, onProfile() {} };
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryPresentation, base)); });
    assert.equal(mapMounts, 1, 'loaded list mounts map once');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryPresentation, { ...base, error: true })); });
    assert.equal(mapUnmounts, 0, 'list failure does not retire independent native map');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryPresentation, base)); });
    assert.equal(mapMounts, 1, 'retry reuses map and camera instead of reloading tiles and pins');
  } finally {
    if (tree) await RTR.act(async () => { tree.unmount(); });
  }
});
