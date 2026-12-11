'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('pin focus after an initial fit refreshes MAP even if the first native fit never settled', async () => {
  const fits = [], moves = [], mapReads = [];
  const Camera = React.forwardRef((props, ref) => {
    React.useImperativeHandle(ref, () => ({
      fitBounds: bounds => fits.push(bounds), jumpTo: options => moves.push(options), easeTo: options => moves.push(options),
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
  const props = selectedKey => ({ items: [], selectedId: null, viewport: null, scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: () => {}, onArea: () => {}, onList: () => {},
    p6Server: { markers: [marker], selectedKey, selectedMarker: selectedKey ? marker : null,
      wholeBounds: initialBounds, onSelect: () => {}, onViewportSettled: bounds => mapReads.push(bounds) } });
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props(null))); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    assert.equal(fits.length, 1, 'initial fit dispatched');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    assert.equal(moves.length, 1, 'selected pin camera dispatched before a native settle');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: pinViewport } }); });
    assert.deepEqual(mapReads, [pinViewport.bounds], 'the selected pin region gets its MAP buckets');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
