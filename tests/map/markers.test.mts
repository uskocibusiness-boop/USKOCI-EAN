import assert from 'node:assert/strict'
import test from 'node:test'
import { clusterTarget, markerData, markerGroups } from '../../src/map/markers.ts'
import type { MapMarker } from '../../src/map/types.ts'

const point = { latitude: 44.82, longitude: 20.45 }
const a = { ...point, id: 'a', price: '2.000 RSD' }
const b = { ...point, id: 'b', price: '4.000 RSD' }
const frame = { width: 360, height: 340 }

test('same public coordinate opens a list even at maximum zoom, including weighted server buckets', () => {
  const [group] = markerGroups([b, { ...a, count: 25 }], 20, null)
  assert.ok(group)
  assert.equal(group.count, 26)
  assert.equal(group.price, null)
  assert.deepEqual(group.ids, ['a', 'b'])
  assert.deepEqual(group.points, [point, point])
  assert.equal(clusterTarget(group, 11, frame), null)
  const [server] = markerGroups([{ ...a, count: 1045 }], 10, null)
  assert.ok(server)
  assert.equal(clusterTarget(server, 10, frame), null)
  const hit = markerData([server])
  assert.equal(JSON.parse(hit.data).features[0].properties.label, '999+')
  assert.deepEqual([...hit.byKey.values()][0]?.ids, ['a'])
})

test('nearby points expand by explicit cluster tap and marker bytes do not depend on server order', () => {
  const next = { ...b, longitude: b.longitude + .002 }
  const groups = markerGroups([a, next], 11, null)
  assert.equal(groups.length, 1)
  assert.equal(markerData(groups).data, markerData(markerGroups([next, a], 11, null)).data)
  const target = clusterTarget(groups[0]!, 11, frame)!
  assert.ok(target.zoom > 11)
  assert.equal(markerGroups([a, next], target.zoom, null).length, 2)
  assert.equal(markerGroups([a, next], 11, 'a').find(group => group.selected)?.price, a.price)
})

test('no personal data or device position becomes an extra GeoJSON field', () => {
  const sample = { ...a, privateNote: 'fixture', privatePoint: { latitude: 8, longitude: 2 } }
  const groups = markerGroups([sample, b], 12, 'a')
  const data = markerData(groups).data
  assert.ok(!data.includes('private') && !data.includes('fixture'))
  const selected = JSON.parse(data).features.find((feature: { properties: { selected: boolean } }) => feature.properties.selected)
  assert.equal(selected.properties.image, 'selected')
  assert.equal(selected.properties.price, a.price)
  assert.deepEqual(selected.geometry.coordinates, [a.longitude, a.latitude])
  const route: MapMarker[] = [{ ...a, role: 'start' }, { ...b, role: 'end' }]
  assert.deepEqual(markerGroups(route, 13, null, true).map(group => group.role), ['start', 'end'])
})

test('invalid rows, duplicates and non-positive bucket counts cannot inflate displayed results', () => {
  const list = [a, a, { ...b, count: 0 }, { ...b, latitude: 100 }, { ...b, id: '' }, { ...b, count: 1.5 }]
  assert.deepEqual(markerGroups(list, 13, null).map(group => group.count), [1])
  const many = Array.from({ length: 150 }, (_, i) => ({ ...a, id: String(i), latitude: a.latitude + i / 1_000 }))
  for (const zoom of [5, 11, 17, 20]) {
    const groups = markerGroups(many, zoom, null)
    assert.equal(groups.reduce((sum, group) => sum + group.count, 0), 150)
    assert.equal(new Set(groups.flatMap(group => group.ids)).size, 150)
  }
})
