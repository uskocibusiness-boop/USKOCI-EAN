'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('legacy map load reads visible pins once, and an unchanged native settle does not read them again', async () => {
  let queries = 0, mapRenders = 0;
  const Map = React.forwardRef((props, ref) => {
    mapRenders++;
    React.useImperativeHandle(ref, () => ({ queryRenderedFeatures: async () => {
      queries++;
      return [{ properties: { needId: 'task-1' } }];
    } }));
    return React.createElement('Map', props, props.children);
  });
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ fitBounds: () => {}, jumpTo: () => {}, easeTo: () => {} }));
    return React.createElement('Camera', props);
  });
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-constants': { __esModule: true, default: { expoConfig: { android: { package: 'test' } } } },
    'react-native-reanimated': { useAnimatedReaction: () => {}, runOnJS: fn => fn },
    '@maplibre/maplibre-react-native': { Camera, Map, GeoJSONSource: 'GeoJSONSource', Images: 'Images',
      Layer: 'Layer', ViewAnnotation: 'ViewAnnotation' },
    'src/ui/location/mapStyle.ts': { useMapStyle: () => 'test-style' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
    'src/ui/system/tokens.ts': { sys: { color: {}, motion: { camera: 0 }, space: {} } },
    'src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx': { DISCOVERY_V1_PIN_IMAGES: {}, DiscoveryV1ServerMarkerLayer: 'ServerMarkers' },
    'src/ui/v2/discovery/PricePill.tsx': { PricePill: 'PricePill', pinRelationWords: () => '' },
    'src/ui/v2/discovery/MapCredits.tsx': { MapCredits: 'MapCredits', MapSources: 'MapSources' },
    'src/ui/v2/discovery/mapClearBand.ts': { clearBandBounds: bounds => bounds },
    'src/data/discoveryV1Trace.ts': { traceDiscoveryV1: () => {} },
    'src/data/marketplaceView.ts': { publicFeatures: () => '{}', pinPlaces: () => new globalThis.Map(), publicInitialBounds: () => null,
      publicBounds: bounds => bounds, publicPoint: () => null, publicViewport: event => event.viewport,
      pointKey: () => '', pinLabel: () => ({}) },
  });
  const DiscoveryMap = h.load('src/ui/v2/DiscoveryMap.tsx').DiscoveryMap;
  const viewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const props = { items: [], selectedId: null, viewport, scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: () => {}, onArea: () => {}, onList: () => {} };
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props)); });
    await RTR.act(async () => { tree.root.findByType('Map').props.onDidFinishLoadingMap(); });
    await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, 350)); });
    assert.equal(queries, 1, 'the ready-state timer is the one load-time pin query');
    const rendersAfterFirstRead = mapRenders;
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport } }); });
    assert.equal(queries, 2, 'a newly settled viewport reads the visible pins');
    assert.equal(mapRenders, rendersAfterFirstRead, 'the same visible IDs do not redraw the native map');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport } }); });
    assert.equal(queries, 2, 'a repeated native settle with the same camera does not query again');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
