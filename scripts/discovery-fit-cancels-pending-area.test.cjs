'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('choosing a search place retires pending area and ignores an older quiet camera settle', async () => {
  const areas = [], fits = [], viewports = [], mapReads = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ fitBounds: bounds => fits.push(bounds), jumpTo: () => {}, easeTo: () => {} }));
    return React.createElement('Camera', props);
  });
  Camera.displayName = 'TestCamera';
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
      publicBounds: bounds => bounds, publicPoint: () => null, publicViewport: event => event.viewport,
      pointKey: () => '', pinLabel: () => ({}) },
  });
  const DiscoveryMap = h.load('src/ui/v2/DiscoveryMap.tsx').DiscoveryMap;
  const base = { items: [], selectedId: null, viewport: { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] },
    scopeKey: 'account', cameraLayoutReady: true, onSelect: () => {}, onViewport: value => viewports.push(value),
    onArea: bounds => areas.push(bounds), onList: () => {} };
  const props = fitTo => ({ ...base, fitTo, p6Server: { markers: [], selectedKey: null, selectedMarker: null,
    wholeBounds: base.viewport.bounds, onSelect: () => {}, onViewportSettled: bounds => mapReads.push(bounds) } });
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props(null))); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    const oldArea = [18, 43, 20, 45], searchArea = [21, 45, 22, 46];
    await RTR.act(async () => {
      tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
        viewport: { center: [19, 44], zoom: 10, bounds: oldArea }, userInteraction: true,
      } });
    });
    assert.deepEqual(areas, [], 'the hand-driven area is still waiting to settle');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props({ key: 1, bounds: searchArea, bottom: 100 }))); });
    assert.deepEqual(fits.at(-1), searchArea, 'the search destination was dispatched');
    const viewportsBeforeLateSettle = viewports.length, mapReadsBeforeLateSettle = mapReads.length;
    // A prior camera animation can finish at a slightly different region than the earlier hand settle.
    // This must not be mistaken for the new search destination or hidden by exact-viewport deduplication.
    const staleViewport = { center: [19.2, 44.2], zoom: 10, bounds: [18.2, 43.2, 20.2, 45.2] };
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: staleViewport } }); });
    assert.equal(viewports.length, viewportsBeforeLateSettle, 'a late settle from the former camera cannot replace the search destination');
    assert.equal(mapReads.length, mapReadsBeforeLateSettle, 'a late settle cannot launch a MAP read for obsolete bounds');
    const fittedViewport = { center: [21.5, 45.5], zoom: 10, bounds: searchArea };
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: fittedViewport } }); });
    assert.equal(viewports.length, viewportsBeforeLateSettle + 1, 'the requested destination becomes the saved viewport');
    assert.deepEqual(viewports.at(-1), fittedViewport);
    assert.equal(mapReads.length, mapReadsBeforeLateSettle + 1, 'the MAP read follows the requested destination once');
    assert.deepEqual(mapReads.at(-1), searchArea);
    await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, 500)); });
    assert.deepEqual(areas, [], 'the older map area cannot replace the chosen search place');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
