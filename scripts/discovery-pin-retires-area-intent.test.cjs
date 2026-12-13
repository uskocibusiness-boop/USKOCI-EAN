'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('tapping the already selected pin retires the previous pan area; a later hand pan still reads its own area', async () => {
  const areas = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({ jumpTo: () => {}, easeTo: () => {}, fitBounds: () => {} }));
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
  const { DiscoveryMap, AREA_SETTLE_MS } = h.load('src/ui/v2/DiscoveryMap.tsx');
  const key = 'task:70000000-0000-4000-8000-000000000002';
  const marker = { kind: 'TASK', key, taskId: key.slice(5), taskCount: 1, point: { lng: 19.84, lat: 45.25 } };
  const baseViewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const firstPan = { center: [20.2, 45], zoom: 11, bounds: [19.2, 44.2, 21.2, 46.2] };
  const secondPan = { center: [20.8, 45], zoom: 11, bounds: [19.8, 44.2, 21.8, 46.2] };
  const props = selectedKey => ({ items: [], selectedId: null, viewport: baseViewport,
    scopeKey: 'account', cameraLayoutReady: true, onSelect: () => {}, onViewport: () => {},
    onArea: (_seen, bounds) => areas.push(bounds), onList: () => {},
    p6Server: { markers: [marker], selectedKey, selectedMarker: selectedKey ? marker : null,
      wholeBounds: baseViewport.bounds, onSelect: () => {} } });
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props(key))); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
      userInteraction: true, viewport: firstPan,
    } }); });
    await RTR.act(async () => { tree.root.findByType('ServerMarkers').props.onSelect(marker); });
    // The same confirmed pin is a no-op in the screen session, so there is no new selection render
    // whose camera effect could happen to cancel the older pan timer for us.
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, AREA_SETTLE_MS + 30)); });
    assert.deepEqual(areas, [], 'the previous pan must not refresh list/map after a newer pin choice');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: {
      userInteraction: true, viewport: secondPan,
    } }); });
    await RTR.act(async () => { await new Promise(resolve => setTimeout(resolve, AREA_SETTLE_MS + 30)); });
    assert.deepEqual(areas, [secondPan.bounds], 'a later deliberate pan still refreshes its settled area');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
