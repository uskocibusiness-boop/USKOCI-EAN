'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('a newly selected retained public marker still receives one camera focus when the current MAP omits it', async () => {
  const moves = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ jumpTo: options => moves.push(options), fitBounds: () => {}, easeTo: options => moves.push(options) }));
    return React.createElement('Camera', props);
  });
  Camera.displayName = 'Camera';
  const h = createHarness({
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    'expo-constants': { __esModule: true, default: { expoConfig: { android: { package: 'test' } } } },
    'react-native-reanimated': { useAnimatedReaction: () => {}, runOnJS: fn => fn },
    '@maplibre/maplibre-react-native': { Camera, Map: hMap, GeoJSONSource: 'GeoJSONSource', Images: 'Images', Layer: 'Layer', ViewAnnotation: 'ViewAnnotation' },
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
  const key = 'task:70000000-0000-4000-8000-000000000001';
  const marker = { kind: 'TASK', key, taskId: key.slice(5), taskCount: 1, point: { lng: 19.84, lat: 45.25 } };
  const viewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const base = { items: [], selectedId: null, viewport, scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: () => {}, onArea: () => {}, onList: () => {} };
  const seam = (selectedKey, selectedMarker = marker, markers = []) => ({ markers, selectedKey, selectedMarker, wholeBounds: viewport.bounds, onSelect: () => {} });
  let tree;
  await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, { ...base, p6Server: seam(null) })); });
  await RTR.act(async () => {
    tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
    tree.root.findByType('Map').props.onDidFinishLoadingMap();
  });
  assert.equal(moves.length, 0, 'no focus before a selection');

  await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, { ...base, p6Server: seam(key) })); });
  assert.equal(moves.length, 1, 'one focus for the new selected key');
  assert.deepEqual(moves[0].center, [marker.point.lng, marker.point.lat], 'camera uses the retained public point');

  await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, { ...base, p6Server: seam(key) })); });
  assert.equal(moves.length, 1, 'an unchanged selection does not replay the flight');
  const movedMarker = { ...marker, point: { lng: 19.92, lat: 45.3 } };
  await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, { ...base, p6Server: seam(key, marker, [movedMarker]) })); });
  assert.equal(moves.length, 1, 'a quiet MAP update cannot move the camera away from the chosen public point');
  await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, { ...base, p6Server: seam(key, movedMarker) })); });
  assert.equal(moves.length, 2, 'the same task touched at a changed public point receives a new camera focus');
  assert.deepEqual(moves[1].center, [movedMarker.point.lng, movedMarker.point.lat]);
  await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, { ...base, p6Server: seam('task:different') })); });
  assert.equal(moves.length, 2, 'a retained marker for another key never drives the camera');
  await RTR.act(async () => { tree.unmount(); });
});

function hMap(props) { return React.createElement('Map', props, props.children); }

test('a quiet MAP point change keeps the selected task sprite at its chosen public point', async () => {
  const h = createHarness({
    '@maplibre/maplibre-react-native': { GeoJSONSource: 'GeoJSONSource', Layer: 'Layer' },
    'src/data/discoveryV1Trace.ts': { traceDiscoveryV1: () => {} },
  });
  const Layer = h.load('src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx').DiscoveryV1ServerMarkerLayer;
  const key = 'task:70000000-0000-4000-8000-000000000001';
  const chosen = { kind: 'TASK', key, taskId: key.slice(5), taskCount: 1, point: { lng: 19.84, lat: 45.25 } };
  const moved = { ...chosen, point: { lng: 19.92, lat: 45.3 } };
  const selections = [];
  const props = (markers, selectedMarker) => ({ markers, selectedKey: key, selectedMarker, items: [], onSelect: marker => selections.push(marker) });
  const source = (tree, id) => tree.root.findAllByType('GeoJSONSource').find(node => node.props.id === id);
  const point = (tree, id) => JSON.parse(source(tree, id).props.data).geometry?.coordinates;
  let tree;
  await RTR.act(async () => { tree = RTR.create(React.createElement(Layer, props([chosen], chosen))); });
  assert.deepEqual(point(tree, 'p6-selected'), [chosen.point.lng, chosen.point.lat]);
  await RTR.act(async () => { tree.update(React.createElement(Layer, props([moved], chosen))); });
  assert.deepEqual(point(tree, 'p6-selected'), [chosen.point.lng, chosen.point.lat],
    'the retained choice must not follow a newer MAP marker with the same key');
  assert.deepEqual(JSON.parse(source(tree, 'p6-buckets').props.data).features[0].geometry.coordinates,
    [moved.point.lng, moved.point.lat], 'bulk MAP geometry still follows the refreshed answer');
  await RTR.act(async () => { source(tree, 'p6-selected').props.onPress({ stopPropagation() {} }); });
  assert.equal(selections.at(-1), chosen, 'touching the retained sprite selects its visible public point');
  await RTR.act(async () => { source(tree, 'p6-buckets').props.onPress({
    stopPropagation() {}, nativeEvent: { features: [{ properties: { key } }] },
  }); });
  assert.equal(selections.at(-1), moved, 'touching the new MAP pin selects its changed public point');

  await RTR.act(async () => { tree.update(React.createElement(Layer, props([moved], moved))); });
  assert.deepEqual(point(tree, 'p6-selected'), [moved.point.lng, moved.point.lat],
    'a deliberate choice at the changed public point moves the selected sprite');
  await RTR.act(async () => { tree.unmount(); });
});
