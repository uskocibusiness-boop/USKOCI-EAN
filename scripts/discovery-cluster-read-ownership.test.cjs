'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred } = require('./ux-component-harness.cjs');

test('a late legacy cluster answer cannot move the camera after a newer map tap', async () => {
  const moves = [], pending = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ jumpTo: options => moves.push(options), easeTo: options => moves.push(options), fitBounds: () => {} }));
    return React.createElement('Camera', props);
  });
  const GeoJSONSource = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ getClusterExpansionZoom: () => {
      const gate = deferred(); pending.push(gate); return gate.promise;
    } }));
    return React.createElement('GeoJSONSource', props, props.children);
  });
  let clears = 0;
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-constants': { __esModule: true, default: { expoConfig: { android: { package: 'test' } } } },
    'react-native-reanimated': { useAnimatedReaction: () => {}, runOnJS: fn => fn },
    '@maplibre/maplibre-react-native': { Camera, Map: props => React.createElement('Map', props, props.children),
      GeoJSONSource, Images: 'Images', Layer: 'Layer', ViewAnnotation: 'ViewAnnotation' },
    'src/ui/location/mapStyle.ts': { useMapStyle: () => 'test-style' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
    'src/ui/system/tokens.ts': { sys: { color: {}, motion: { camera: 0 }, space: {} } },
    'src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx': { DISCOVERY_V1_PIN_IMAGES: {}, DiscoveryV1ServerMarkerLayer: 'ServerMarkers' },
    'src/ui/v2/discovery/PricePill.tsx': { PricePill: 'PricePill', pinRelationWords: () => '' },
    'src/ui/v2/discovery/MapCredits.tsx': { MapCredits: 'MapCredits', MapSources: 'MapSources' },
    'src/ui/v2/discovery/mapClearBand.ts': { clearBandBounds: bounds => bounds },
    'src/data/discoveryV1Trace.ts': { traceDiscoveryV1: () => {} },
    'src/data/marketplaceView.ts': {
      publicFeatures: () => '{}', pinPlaces: () => new Map(), publicInitialBounds: () => null,
      publicBounds: bounds => bounds, publicPoint: () => null, publicViewport: () => null, pointKey: () => '', pinLabel: () => ({}),
    },
  });
  const DiscoveryMap = h.load('src/ui/v2/DiscoveryMap.tsx').DiscoveryMap;
  const viewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  let tree;
  await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, {
    items: [], selectedId: null, viewport, scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: () => {}, onArea: () => {}, onList: () => {}, onClear: () => { clears++; },
  })); });
  const cluster = () => tree.root.findByType('GeoJSONSource').props.onPress({ stopPropagation() {}, nativeEvent: { features: [{
    geometry: { type: 'Point', coordinates: [20, 45] }, properties: { cluster: true, cluster_id: 7, point_count: 3 },
  }] } });
  try {
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    await RTR.act(async () => { cluster(); await Promise.resolve(); });
    assert.equal(pending.length, 1);
    await RTR.act(async () => { pending[0].resolve(13); await Promise.resolve(); });
    assert.equal(moves.length, 1, 'an undisputed cluster answer still expands it');

    await RTR.act(async () => { cluster(); await Promise.resolve(); });
    assert.equal(pending.length, 2);
    await RTR.act(async () => { tree.root.findByType('Map').props.onPress(); });
    assert.equal(clears, 1, 'the newer ground tap clears the selection');
    await RTR.act(async () => { pending[1].resolve(14); await Promise.resolve(); });
    assert.equal(moves.length, 1, 'the old cluster no longer owns the camera');
  } finally {
    for (const gate of pending) gate.resolve(13);
    await RTR.act(async () => { tree.unmount(); });
  }
});
