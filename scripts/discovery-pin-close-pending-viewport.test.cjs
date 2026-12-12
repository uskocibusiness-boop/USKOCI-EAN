'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

test('closing a first-visit pin restores the settled map while the route has not published its viewport yet', async () => {
  const moves = [], fits = [], remembered = [], mapReads = [];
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
  const baseViewport = { center: [20, 45], zoom: 10, bounds: [19, 44, 21, 46] };
  const pinViewport = { center: [19.84, 45.25], zoom: 12, bounds: [19.7, 45.1, 20, 45.4] };
  const props = selectedKey => ({ items: [], selectedId: null, viewport: null, scopeKey: 'account', cameraLayoutReady: true,
    onSelect: () => {}, onViewport: value => remembered.push(value), onArea: () => {}, onList: () => {},
    p6Server: { markers: [marker], selectedKey, selectedMarker: selectedKey ? marker : null,
      wholeBounds: baseViewport.bounds, onSelect: () => {}, onViewportSettled: bounds => mapReads.push(bounds) } });
  let tree;
  try {
    await RTR.act(async () => { tree = RTR.create(React.createElement(DiscoveryMap, props(null))); });
    await RTR.act(async () => {
      tree.root.find(node => node.props.onLayout && node.props.testID === undefined).props.onLayout({ nativeEvent: { layout: { width: 390, height: 750 } } });
      tree.root.findByType('Map').props.onDidFinishLoadingMap();
    });
    const beforeEarlyClose = fits.length;
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    assert.equal(fits.length, beforeEarlyClose + 1, 'a pin closed before the first native settle returns to the known browse bounds');
    assert.deepEqual(fits.at(-1), baseViewport.bounds);
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: pinViewport } }); });
    assert.equal(remembered.length, 0, 'the late preview settle cannot become the first browse viewport');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: baseViewport } }); });
    assert.equal(remembered.length, 1, 'the restored first viewport is published to the route');
    assert.deepEqual(mapReads.at(-1), baseViewport.bounds, 'the marker read follows the restored browse area');
    const readsAfterRestore = mapReads.length;
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: baseViewport } }); });
    assert.equal(remembered.length, 1, 'the duplicate settle does not publish another route viewport');
    assert.equal(mapReads.length, readsAfterRestore, 'the same native settle after a layer update does not repeat the MAP traversal');
    const beforeClose = fits.length;
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    assert.equal(moves.length, 2, 'each pin starts its preview camera');
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: pinViewport } }); });
    assert.equal(remembered.length, 1, 'the preview geometry is not saved as the browse viewport');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    assert.equal(fits.length, beforeClose + 1, 'closing restores the known pre-preview viewport');
    assert.deepEqual(fits.at(-1), baseViewport.bounds);
    // The next card is closed before the native preview settle arrives. A delayed
    // pin settle must not become the browsing viewport or start a MAP read.
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    const readsBeforeLateSettle = mapReads.length;
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: pinViewport } }); });
    assert.deepEqual(remembered, [baseViewport], 'the late preview cannot replace the saved browse area');
    assert.equal(mapReads.length, readsBeforeLateSettle, 'the late preview cannot read pin-area buckets after closing');
    const roundedRestore = { ...baseViewport, center: [20.005, 45.005], zoom: 10.05 };
    await RTR.act(async () => { tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: roundedRestore } }); });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    assert.deepEqual(fits.at(-1), baseViewport.bounds, 'native rounding still completes the return to the browse area');
    const movedViewport = { center: [20.4, 45.4], zoom: 10, bounds: [19.4, 44.4, 21.4, 46.4] };
    await RTR.act(async () => {
      tree.root.findByType('Map').props.onRegionWillChange({ nativeEvent: { userInteraction: true } });
      tree.root.findByType('Map').props.onRegionDidChange({ nativeEvent: { viewport: movedViewport, userInteraction: true } });
    });
    assert.equal(remembered.at(-1), movedViewport, 'a real map gesture supersedes the pending return flight');
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(key))); });
    await RTR.act(async () => { tree.update(React.createElement(DiscoveryMap, props(null))); });
    assert.deepEqual(fits.at(-1), movedViewport.bounds, 'the next card returns to the user-chosen area');
  } finally {
    if (tree) await RTR.act(async () => tree.unmount());
  }
});
