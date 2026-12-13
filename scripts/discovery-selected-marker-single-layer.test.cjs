'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, React, RTR, mount, unmount } = require('./ux-component-harness.cjs');

test('a chosen P6 bucket leaves every ordinary pin layer without replacing bulk geometry', async () => {
  const h = createHarness({
    '@maplibre/maplibre-react-native': { GeoJSONSource: 'GeoJSONSource', Layer: 'Layer' },
    'src/data/discoveryV1Trace.ts': { traceDiscoveryV1: () => {} },
  });
  const { DiscoveryV1ServerMarkerLayer, SERVER_MARKER_SOURCE_ID, SERVER_SELECTED_SOURCE_ID } =
    h.load('src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx');
  const selected = { kind: 'TASK', key: 'task:00000000-0000-4000-8000-000000000001',
    taskId: '00000000-0000-4000-8000-000000000001', taskCount: 1, point: { lat: 45.25, lng: 19.84 } };
  const other = { ...selected, key: 'task:00000000-0000-4000-8000-000000000002',
    taskId: '00000000-0000-4000-8000-000000000002', point: { lat: 45.26, lng: 19.85 } };
  const props = { markers: [selected, other], selectedKey: null, selectedMarker: null, items: [], onSelect: () => {} };
  const tree = await mount(DiscoveryV1ServerMarkerLayer, props);
  const source = id => tree.root.findAllByType('GeoJSONSource').find(node => node.props.id === id);
  const layer = id => tree.root.findAllByType('Layer').find(node => node.props.id === id);
  try {
    const bulk = source(SERVER_MARKER_SOURCE_ID).props.data;
    await RTR.act(async () => tree.update(React.createElement(DiscoveryV1ServerMarkerLayer,
      { ...props, selectedKey: selected.key, selectedMarker: selected })));
    assert.equal(source(SERVER_MARKER_SOURCE_ID).props.data, bulk);
    assert.equal(JSON.parse(source(SERVER_SELECTED_SOURCE_ID).props.data).geometry.coordinates[0], selected.point.lng);
    for (const id of ['p6-pins', 'p6-place-far', 'p6-place-spread']) {
      assert.deepEqual(layer(id).props.filter[1], ['!=', ['get', 'key'], selected.key], `${id} excludes the chosen bucket`);
    }
    await RTR.act(async () => tree.update(React.createElement(DiscoveryV1ServerMarkerLayer, props)));
    assert.equal(source(SERVER_MARKER_SOURCE_ID).props.data, bulk, 'closing a card also leaves ordinary geometry mounted');
    assert.deepEqual(layer('p6-pins').props.filter[1], ['!=', ['get', 'key'], '']);
  } finally {
    await unmount(tree);
  }
});
