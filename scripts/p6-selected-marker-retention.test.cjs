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

test('quiet MAP replacement keeps the selected native source, while closing the card removes it', async () => {
  let tree;
  const props = { markers: [marker], selectedKey: marker.key, selectedMarker: marker, items: [], onSelect: () => {} };
  await RTR.act(async () => { tree = RTR.create(React.createElement(Layer, props)); });
  const first = source(tree);
  assert.ok(first, 'the selected pin is mounted');
  const publicPoint = JSON.parse(first.props.data).geometry.coordinates;

  await RTR.act(async () => { tree.update(React.createElement(Layer, { ...props, markers: [] })); });
  const retained = source(tree);
  assert.ok(retained, 'a quiet MAP with no selected bucket keeps the native source mounted');
  assert.deepEqual(JSON.parse(retained.props.data).geometry.coordinates, publicPoint, 'only the original public point is used');

  await RTR.act(async () => { tree.update(React.createElement(Layer, { ...props, markers: [], selectedKey: null })); });
  assert.equal(source(tree), undefined, 'the selected source leaves when its card closes');
  await RTR.act(async () => { tree.unmount(); });
});
