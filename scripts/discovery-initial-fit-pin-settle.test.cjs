'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

function firstVisitMap(initialProps = {}) {
  const fits = [], moves = [], mapReads = [], remembered = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({
      fitBounds: (bounds, options) => fits.push({ bounds: [...bounds], options: { ...options, padding: { ...options.padding } } }),
      jumpTo: options => moves.push(options), easeTo: options => moves.push(options),
    }));
    return React.createElement('Camera', props);
  });
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-constants': { __esModule: true, default: { expoConfig: { android: { package: 'test' } } } },
    'react-native-reanimated': { useAnimatedReaction: () => {}, runOnJS: fn => fn },
    '@maplibre/maplibre-react-native': { Camera, Map: props => React.createElement('Map', props, props.children),
      GeoJSONSource: 'GeoJSONSource', Images: 'Images', Layer: 'Layer', ViewAnnotation: 'ViewAnnotation' },
    'src/ui/location/mapStyle.ts': { useMapStyle: () => 'test-style' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
    'src/ui/system/tokens.ts': { sys: { color: {}, motion: { camera: 0 }, space: {} } },
    'src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx': { DISCOVERY_V1_PIN_IMAGES: {}, DiscoveryV1ServerMarkerLayer: 'ServerMarkers' },
    'src/ui/v2/discovery/PricePill.tsx': { PricePill: 'PricePill', pinRelationWords: () => '' },
    'src/ui/v2/discovery/MapCredits.tsx': { MapCredits: 'MapCredits', MapSources: 'MapSources' },
    'src/ui/v2/discovery/mapClearBand.ts': { clearBandBounds: bounds => bounds },
    'src/data/discoveryV1Trace.ts': { traceDiscoveryV1: () => {} },
    'src/data/marketplaceView.ts': { publicFeatures: () => '{}', pinPlaces: () => new Map(), publicInitialBounds: () => null,
      publicBounds: bounds => bounds, publicPoint: () => null, publicViewport: event => event.viewport, pointKey: () => '', pinLabel: () => ({}) },
  });
  const DiscoveryMap = h.load('src/ui/v2/DiscoveryMap.tsx').DiscoveryMap;
  const key = 'task:70000000-0000-4000-8000-000000000001';
  const marker = { kind: 'TASK', key, taskId: key.slice(5), taskCount: 1, point: { lng: 19.84, lat: 45.25 } };
  const initialBounds = [19, 44, 21, 46];
  const pinViewport = { center: [19.84, 45.25], zoom: 12, bounds: [19.7, 45.1, 20, 45.4] };
  let tree, extras = initialProps;
  const props = selectedKey => ({
    items: [], selectedId: null, viewport: null, scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: value => remembered.push(value), onArea: () => {}, onList: () => {},
    ...extras,
    p6Server: { markers: [marker], selectedKey, selectedMarker: selectedKey ? marker : null,
      wholeBounds: initialBounds, onSelect: () => {}, onViewportSettled: bounds => mapReads.push(bounds),
      ...extras.p6Server },
  });
  const native = () => tree.root.findByType('Map');
  const update = async (selectedKey, patch = {}) => {
    extras = { ...extras, ...patch };
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(selectedKey))); });
  };
  return {
    fits, moves, mapReads, remembered, key, initialBounds, pinViewport, native,
    get initialCamera() { return tree.root.findByType('Camera').props.initialViewState; },
    async mount() { await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props(null))); }); },
    async ready() {
      await RTR.act(async () => {
        tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({
          nativeEvent: { layout: { width: 390, height: 750 } },
        });
        native().props.onDidFinishLoadingMap();
      });
    },
    update,
    async settle(viewport, userInteraction = false) {
      await RTR.act(async () => { native().props.onRegionDidChange({ nativeEvent: { viewport, userInteraction } }); });
    },
    async dispose() { if (tree) await RTR.act(async () => tree.unmount()); },
  };
}

test('pin focus before the initial native settle refreshes MAP and closing restores the commanded browse camera', async () => {
  const h = firstVisitMap();
  try {
    await h.mount(); await h.ready();
    assert.equal(h.fits.length, 1, 'initial fit dispatched');
    const firstFit = h.fits[0];
    await h.update(h.key);
    assert.equal(h.moves.length, 1, 'selected pin camera dispatched before a native settle');
    await h.settle(h.pinViewport);
    assert.deepEqual(h.mapReads, [h.pinViewport.bounds], 'the selected pin region gets its MAP buckets');
    assert.deepEqual(h.remembered, [], 'preview geometry is never published as the browse viewport');

    await h.update(null);
    assert.equal(h.fits.length, 2, 'closing must return even when no native browse viewport was received');
    assert.deepEqual(h.fits[1], firstFit, 'restore the actual original browse bounds and padding');
    assert.deepEqual(h.remembered, [], 'a commanded camera is not invented viewport evidence');
    const returned = { center: [20, 45], zoom: 10, bounds: h.initialBounds };
    await h.settle(returned);
    assert.deepEqual(h.remembered, [returned], 'the actual return settle becomes the remembered viewport');
    assert.deepEqual(h.mapReads, [h.pinViewport.bounds, returned.bounds], 'the restored region refreshes MAP too');
  } finally { await h.dispose(); }
});

test('pin selection that defeats the measured first fit can return to the mounted initial camera', async () => {
  const h = firstVisitMap({ cameraLayoutReady: false });
  try {
    await h.mount(); await h.ready();
    const initial = h.initialCamera;
    assert.equal(h.fits.length, 0, 'the measured first fit is waiting for layout');
    await h.update(h.key);
    assert.equal(h.moves.length, 0, 'the selected pin also waits for layout');
    await h.update(h.key, { cameraLayoutReady: true });
    assert.equal(h.moves.length, 1);
    assert.equal(h.fits.length, 0, 'pin focus supersedes the still pending first fit');
    await h.settle(h.pinViewport);
    await h.update(null);
    assert.equal(h.fits.length, 1, 'the mounted initial target remains a real return destination');
    assert.deepEqual(h.fits[0].bounds, initial.bounds);
    assert.deepEqual(h.fits[0].options.padding, initial.padding);
    assert.deepEqual(h.remembered, []);
    const returned = { center: [20, 45], zoom: 10, bounds: h.initialBounds };
    await h.settle(returned);
    assert.deepEqual(h.remembered, [returned]);
    assert.deepEqual(h.mapReads, [h.pinViewport.bounds, returned.bounds]);
  } finally { await h.dispose(); }
});

for (const [name, target] of [
  ['saved work area', { initialWorkArea: { key: 'area:one', bounds: [19.6, 45, 20.1, 45.5] } }],
  ['explicit search fit', { fitTo: { key: 1, bounds: [20.1, 44.7, 20.6, 45.1], bottom: 120 } }],
  ['Nearby', { centerNearby: { key: 2, center: [20.45, 44.8] }, nearbyFitBottom: 140 }],
]) {
  test('first-visit pin close restores the dispatched ' + name + ' target with its own padding', async () => {
    const h = firstVisitMap(target);
    try {
      await h.mount(); await h.ready();
      assert.equal(h.fits.length, 1, 'the explicit browse destination wins over the generic first fit');
      const browse = h.fits[0];
      assert.notDeepEqual(browse.bounds, h.initialBounds);
      await h.update(h.key);
      assert.equal(h.moves.length, 1);
      await h.settle(h.pinViewport);
      await h.update(null);
      assert.equal(h.fits.length, 2);
      assert.deepEqual(h.fits[1], browse, 'the pin cannot replace the saved destination or padding');
      assert.deepEqual(h.remembered, [], 'no fake viewport is published during fallback restoration');
      const returned = { center: [(browse.bounds[0] + browse.bounds[2]) / 2, (browse.bounds[1] + browse.bounds[3]) / 2],
        zoom: 11, bounds: browse.bounds };
      await h.settle(returned);
      assert.deepEqual(h.remembered, [returned]);
      assert.deepEqual(h.mapReads, [h.pinViewport.bounds, returned.bounds]);
    } finally { await h.dispose(); }
  });
}

test('a manual map move retires the first-visit fallback instead of snapping back when the card closes', async () => {
  const h = firstVisitMap();
  try {
    await h.mount(); await h.ready(); await h.update(h.key); await h.settle(h.pinViewport);
    const manual = { center: [20.4, 44.8], zoom: 13, bounds: [20.3, 44.7, 20.5, 44.9] };
    await RTR.act(async () => { h.native().props.onRegionWillChange({ nativeEvent: { userInteraction: true } }); });
    await h.settle(manual, true);
    const fits = h.fits.length, moves = h.moves.length;
    await h.update(null);
    assert.equal(h.fits.length, fits, 'closing cannot replay the retired bounds');
    assert.equal(h.moves.length, moves, 'closing cannot replay a retired center');
    assert.deepEqual(h.remembered, [manual], 'the person owns the actual new map viewport');
  } finally { await h.dispose(); }
});

test('a changed account scope cannot restore a prior pin fallback or publish a retired native settle', async () => {
  const h = firstVisitMap();
  try {
    await h.mount(); await h.ready(); await h.update(h.key); await h.settle(h.pinViewport);
    const retiredSettle = h.native().props.onRegionDidChange;
    const previousFits = h.fits.length, previousReads = h.mapReads.length;
    const newBounds = [21, 43, 22, 44];
    await h.update(null, { scopeKey: 'different-account', p6Server: { markers: [], wholeBounds: newBounds } });
    await h.ready();
    assert.equal(h.fits.length, previousFits + 1, 'the new scope owns only its fresh initial fit');
    assert.deepEqual(h.fits.at(-1).bounds, newBounds);
    await RTR.act(async () => { retiredSettle({ nativeEvent: { viewport: h.pinViewport } }); });
    assert.deepEqual(h.remembered, [], 'a retired native callback cannot persist another account viewport');
    assert.equal(h.mapReads.length, previousReads, 'a retired callback cannot issue a fresh account MAP read');
  } finally { await h.dispose(); }
});
