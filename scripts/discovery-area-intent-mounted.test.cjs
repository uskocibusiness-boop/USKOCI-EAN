'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('a newer list scope retires an earlier pending map area', async () => {
  const areas = [], intent = { current: 0 };
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ fitBounds: () => {}, jumpTo: () => {}, easeTo: () => {} }));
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
  const viewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const props = { items: [], selectedId: null, viewport, scopeKey: 'account', cameraLayoutReady: true, areaIntentVersion: intent,
    onSelect: () => {}, onViewport: () => {}, onArea: bounds => areas.push(bounds), onList: () => {},
    p6Server: { markers: [], selectedKey: null, selectedMarker: null, wholeBounds: viewport.bounds, onSelect: () => {} } };
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props)); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    const pan = [18, 43, 20, 45];
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
      viewport: { center: [19, 44], zoom: 10, bounds: pan }, userInteraction: true,
    } }); });
    assert.deepEqual(areas, [], 'the hand-driven area is pending');
    intent.current++; // The later "show all" or filter choice owns the list now.
    await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, 500)); });
    assert.deepEqual(areas, [], 'the older map settle cannot narrow the later list choice');
    const nextPan = [20, 44, 22, 46];
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
      viewport: { center: [21, 45], zoom: 10, bounds: nextPan }, userInteraction: true,
    } }); });
    await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, 500)); });
    assert.deepEqual(areas, [nextPan], 'a later genuine pan still updates the list');
  } finally { if (tree) await RTR.act(async () => tree.unmount()); }
});
