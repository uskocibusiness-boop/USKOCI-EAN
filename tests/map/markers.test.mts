import assert from 'node:assert/strict'
import test from 'node:test'
import { clusterTarget, markerData, markerGroups, pinHit } from '../../src/map/markers.ts'
import { project, worldSize } from '../../src/map/geometry.ts'
import { pinScale, selectedScale } from '../../src/map/symbols.ts'
import type { MapMarker } from '../../src/map/types.ts'

const point = { latitude: 44.82, longitude: 20.45 }
const a = { ...point, id: 'a', price: '2.000 RSD' }
const b = { ...point, id: 'b', price: '4.000 RSD' }
const frame = { width: 360, height: 340 }

function offset(latitude: number, distance: number, degrees: number) {
  const angle = degrees * Math.PI / 180
  const dy = distance * Math.sin(angle) / 111_320
  const dx = distance * Math.cos(angle) / (111_320 * Math.cos(latitude * Math.PI / 180))
  return { ...b, latitude: latitude + dy, longitude: point.longitude + dx }
}

test('400 m across Serbia remains separate at city zoom even with two 50 m shifts towards each other', () => {
  for (const latitude of [42.3, 43.32, 44.82, 45.25, 46.1]) {
    for (const metres of [400, 300]) for (const zoom of [11, 11.5, 12.5, 13, 14, 16, 18]) {
      for (let angle = 0; angle < 360; angle += 45) {
        const pins = [{ ...a, latitude }, offset(latitude, metres, angle)]
        const groups = markerGroups(pins, zoom, null)
        assert.deepEqual(groups.map(group => group.price), [a.price, b.price], [latitude, metres, angle, zoom].join('/'))
        assert.deepEqual(groups.map(group => group.anchor), pins.map(({ latitude, longitude }) => ({ latitude, longitude })))
      }
    }
  }
})

test('a midpoint must not pull two distinct jobs into the same city group', () => {
  const west = offset(point.latitude, 200, 180)
  const east = { ...offset(point.latitude, 200, 0), id: 'c' }
  const groups = markerGroups([a, west, east], 11, null)
  assert.equal(groups.length, 2)
  assert.ok(groups.every(group => !(group.ids.includes('b') && group.ids.includes('c'))))
})

test('overlapping hitboxes favour the touched pin, keeping a single tap and the original coordinates', () => {
  const zoom = 15
  const nearby = { ...b, longitude: point.longitude + 16 * 360 / worldSize(zoom) }
  const { byKey } = markerData(markerGroups([a, nearby], zoom, 'a'))
  const keys = [...byKey.keys()]
  assert.equal(keys.length, 2)
  assert.equal(pinHit(byKey, [null, ...keys, keys[0]], nearby, zoom)?.price, b.price)
  assert.equal(pinHit(byKey, keys.toReversed(), a, zoom)?.price, a.price)
  for (const [pin, height] of [[a, 192 * selectedScale], [nearby, 168 * pinScale]] as const) {
    const latitude = pin.latitude + height / 2 * Math.cos(pin.latitude * Math.PI / 180) * 360 / worldSize(zoom)
    const tap = { latitude, longitude: pin.longitude }
    assert.equal(pinHit(byKey, keys, tap, zoom)?.price, pin.price)
  }
  assert.equal(pinHit(byKey, ['missing', undefined], point, zoom), undefined)
})

test('street-level pins separate at 8 px, merge at one and expand on tap only when separable', () => {
  const zoom = 16
  const at = (px: number) => ({ ...b, longitude: point.longitude + px * 360 / worldSize(zoom) })
  assert.equal(markerGroups([a, at(8)], zoom, null).length, 2)
  const group = markerGroups([a, at(1)], zoom, null)[0]!
  assert.equal(group.count, 2)
  const target = clusterTarget(group, zoom, frame)!
  assert.ok(target.zoom > zoom)
  assert.equal(markerGroups([a, at(1)], target.zoom, null).length, 2)
  assert.equal(clusterTarget(markerGroups([a, at(.1)], zoom, null)[0]!, zoom, frame), null)
})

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

test('a narrow split separates vertical neighbours without a second tap even near the maximum zoom', () => {
  const pairs = [a, offset(a.latitude, 1, 90)]
  const group = markerGroups(pairs, 16, null)[0]!
  assert.equal(group.count, 2)
  for (const height of [90, 140, 260]) {
    const next = clusterTarget(group, 16, { width: 320, height })!
    assert.ok(next.zoom > 16 && next.zoom <= 20)
    assert.equal(markerGroups(pairs, next.zoom, null).length, 2)
  }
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

test('indexed groups keep the original first-fit order, weights and complete distance rule on 300 public pins', () => {
  // Deliberately slow independent reference for synthetic, valid rows.
  function expected(pins: MapMarker[], zoom: number, selected: string | null) {
    const radius = zoom < 11 ? Math.min(42, 10 * 2 ** (11 - zoom)) : Math.max(5, 10 - (zoom - 11) * .6)
    const groups: MapMarker[][] = []
    for (const pin of pins) {
      const u = project(pin)
      const matches = pin.id !== selected && groups.find(group => group.every(other => {
        if (other.id === selected) return false
        const v = project(other)
        const dx = Math.abs(u.x - v.x)
        return Math.hypot(Math.min(dx, 1 - dx), u.y - v.y) * worldSize(zoom) < radius
      }))
      if (matches) matches.push(pin)
      else groups.push([pin])
    }
    return groups.map(group => ({
      ids: group.map(pin => pin.id),
      count: group.reduce((total, pin) => total + (pin.count || 1), 0),
    }))
  }
  for (const zoom of [6.5, 10.5, 11, 14.4, 20]) {
    const span = 360 / worldSize(zoom)
    const pins = Array.from({length: 300}, (_, i) => ({
      id: String(i).padStart(3, '0'), count: i % 13 === 0 ? 14 : 1,
      longitude: i < 2 ? (i ? -180 : 180) : point.longitude + (i * 71 % 139) * span,
      latitude: i < 2 ? 45 : point.latitude + (i * 33 % 91) * span,
    }))
    const groups = markerGroups(pins.toReversed(), zoom, '023')
    assert.deepEqual(groups.map(({ids, count}) => ({ ids, count })), expected(pins, zoom, '023'))
    assert.deepEqual(groups[0].ids, ['000', '001'])
  }
})
