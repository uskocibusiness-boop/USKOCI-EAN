'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('opening a server cluster from a pin preview keeps the cluster camera when the card closes', async () => {
  const moves = [], fits = [], remembered = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({
      jumpTo: options => moves.push(options), easeTo: options => moves.push(options),
      fitBounds: bounds => fits.push(bounds),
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
      publicBounds: bounds => bounds, publicPoint: () => null, publicViewport: event => event.viewport,
      pointKey: () => '', pinLabel: () => ({}) },
  });
  const DiscoveryMap = h.load('src/ui/v2/DiscoveryMap.tsx').DiscoveryMap;
  const key = 'task:70000000-0000-4000-8000-000000000001';
  const marker = { kind: 'TASK', key, taskId: key.slice(5), taskCount: 1, point: { lng: 19.84, lat: 45.25 } };
  const clusterBounds = [20, 44.5, 21, 45.5];
  const cluster = { kind: 'CLUSTER', key: 'cluster:1', taskCount: 4, distinctPointCount: 4,
    point: { lng: 20.5, lat: 45 }, memberBounds: clusterBounds };
  const baseViewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const clusterViewport = { center: [20.5, 45], zoom: 11, bounds: [19.8, 44.4, 21.2, 45.6] };
  const props = (selectedKey, viewport = baseViewport, fitTo = null) => ({ items: [], selectedId: null, viewport, fitTo,
    scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: value => remembered.push(value), onArea: () => {}, onList: () => {},
    p6Server: { markers: [marker, cluster], selectedKey, selectedMarker: selectedKey ? marker : null,
      wholeBounds: baseViewport.bounds, onSelect: () => {} } });
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props(null))); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    assert.equal(moves.length, 1, 'the selected pin starts its preview');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
      viewport: { center: [19.84, 45.25], zoom: 12, bounds: [19.7, 45.1, 20, 45.4] },
    } }); });
    await RTR.act(async () => { tree.root.findByType('ServerMarkers').props.onSelect(cluster); });
    assert.deepEqual(fits.at(-1), clusterBounds, 'the cluster tap asks the camera to show its members');
    const afterCluster = fits.length;
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    assert.equal(fits.length, afterCluster, 'clearing the selected card does not restore the pre-preview area');
    const beforeLatePin = remembered.length;
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
      viewport: { center: [19.84, 45.25], zoom: 12, bounds: [19.7, 45.1, 20, 45.4] },
    } }); });
    assert.equal(remembered.length, beforeLatePin, 'a late pin settle cannot overwrite the cluster destination');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: clusterViewport } }); });
    assert.deepEqual(remembered.at(-1), clusterViewport, 'the opened cluster becomes the browse viewport');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key, clusterViewport))); });
    const searchBounds = [21, 43, 22, 44];
    const searchFit = { key: 1, bounds: searchBounds, bottom: 100 };
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null, clusterViewport, searchFit))); });
    assert.deepEqual(fits.at(-1), searchBounds, 'a search destination supersedes the newer pin preview');
    const afterSearch = fits.length;
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null, clusterViewport, searchFit))); });
    assert.equal(fits.length, afterSearch, 'the retired preview cannot later pull the map back');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
