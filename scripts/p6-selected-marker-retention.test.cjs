'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness } = require('./ux-component-harness.cjs');

const h = createHarness({
  '@maplibre/maplibre-react-native': { GeoJSONSource: 'GeoJSONSource', Layer: 'Layer' },
  'src/data/discoveryV1Trace.ts': { traceDiscoveryV1: () => {} },
});
const Layer = h.load('src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx').DiscoveryV1ServerMarkerLayer;
const taskId = '70000000-0000-4000-8000-000000000001';
const marker = { kind: 'TASK', key: `task:${taskId}`, taskId, taskCount: 1, point: { lat: 45.25, lng: 19.84 } };
const source = tree => tree.root.findAllByType('GeoJSONSource').find(node => node.props.id === 'p6-selected');

test('pin selection changes only source data and keeps the native selected layer mounted', async () => {
  let tree;
  const presses = [];
  const props = { markers: [marker], selectedKey: marker.key, selectedMarker: marker, items: [], onSelect: value => presses.push(value.key) };
  await RTR.act(async () => { tree = RTR.create(React.createElement(Layer, { ...props, selectedKey: null, selectedMarker: null })); });
  const empty = source(tree);
  assert.deepEqual(JSON.parse(empty.props.data), { type: 'FeatureCollection', features: [] },
    'the native selected source exists before the first card opens');
  await RTR.act(async () => { tree.update(React.createElement(Layer, props)); });
  const first = source(tree);
  assert.equal(first, empty, 'opening the card updates the same native source');
  assert.ok(first, 'the selected pin is mounted');
  const publicPoint = JSON.parse(first.props.data).geometry.coordinates;

  await RTR.act(async () => { tree.update(React.createElement(Layer, { ...props, markers: [] })); });
  const retained = source(tree);
  assert.ok(retained, 'a quiet MAP with no selected bucket keeps the native source mounted');
  assert.deepEqual(JSON.parse(retained.props.data).geometry.coordinates, publicPoint, 'only the original public point is used');

  await RTR.act(async () => { tree.update(React.createElement(Layer, { ...props, markers: [], selectedKey: null })); });
  const closed = source(tree);
  assert.equal(closed, first, 'closing the card keeps the same native source');
  assert.ok(closed, 'closing the card does not remove the native source and layers');
  assert.deepEqual(JSON.parse(closed.props.data), { type: 'FeatureCollection', features: [] },
    'there is no selected pin or retained private data after close');
  closed.props.onPress({ stopPropagation() {} });
  assert.deepEqual(presses, [], 'an empty selected source cannot reselect a retired pin');
  await RTR.act(async () => { tree.update(React.createElement(Layer, props)); });
  assert.deepEqual(JSON.parse(source(tree).props.data).geometry.coordinates, publicPoint,
    'the next selection uses the same source at the confirmed public point');
  await RTR.act(async () => { tree.unmount(); });
});
