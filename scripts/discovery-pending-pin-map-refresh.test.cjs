'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('a selected public pin still receives its pending camera focus after MAP buckets refresh before layout readiness', async () => {
  const moves = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ jumpTo: options => moves.push(options), easeTo: options => moves.push(options), fitBounds: () => {} }));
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
      publicBounds: bounds => bounds, publicPoint: () => null, publicViewport: () => null, pointKey: () => '', pinLabel: () => ({}) },
  });
  const DiscoveryMap = h.load('src/ui/v2/DiscoveryMap.tsx').DiscoveryMap;
  const selectedKey = 'task:70000000-0000-4000-8000-000000000001';
  const selected = { kind: 'TASK', key: selectedKey, taskId: selectedKey.slice(5), taskCount: 1, point: { lng: 19.84, lat: 45.25 } };
  const other = { kind: 'TASK', key: 'task:70000000-0000-4000-8000-000000000002',
    taskId: '70000000-0000-4000-8000-000000000002', taskCount: 1, point: { lng: 20.2, lat: 45.5 } };
  const viewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const base = { items: [], selectedId: null, viewport, scopeKey: 'account', onSelect: () => {},
    onViewport: () => {}, onArea: () => {}, onList: () => {} };
  const props = (markers, key, ready) => ({ ...base, cameraLayoutReady: ready,
    p6Server: { markers, selectedKey: key, selectedMarker: key ? selected : null,
      wholeBounds: viewport.bounds, onSelect: () => {} } });
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props([selected], null, false))); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props([selected], selectedKey, false))); });
    assert.equal(moves.length, 0, 'selection waits for measured camera layout');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props([other], selectedKey, false))); });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props([other], selectedKey, true))); });
    assert.equal(moves.length, 1, 'the still selected pin receives its focus after an unrelated MAP update');
    assert.deepEqual(moves[0].center, [selected.point.lng, selected.point.lat]);
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props([other], selectedKey, true))); });
    assert.equal(moves.length, 1, 'later renders do not repeat the focus');
  } finally {
    if (tree) await RTR.act(async () => { tree.unmount(); });
  }
});
