import assert from 'node:assert/strict'
import test from 'node:test'
import {
  commandCamera, fitPoints, nativeCamera, project, sameCamera, validPoint, viewport, visibleFrame, worldSize,
} from '../../src/map/geometry.ts'
import type { MapCamera } from '../../src/map/types.ts'

const size = { width: 360, height: 708 }
const city: MapCamera = { center: { latitude: 44.82, longitude: 20.45 }, zoom: 12.5 }
const visible = visibleFrame(size, { top: 112, bottom: 260, left: 16, right: 8 })!
function close(a: number, b: number, margin = 1e-8) {
  assert.ok(Math.abs(a - b) < margin, a + ' vs ' + b)
}

test('a chosen city lands between the controls, with no zoom drift after leaving and returning', () => {
  for (const zoom of [7, 12.5, 18, 20]) {
    const target = { ...city, zoom }
    const raw = commandCamera({ key: 3, ...target }, visible)!
    const center = project(target.center)
    const camera = project(raw.center)
    close((center.x - camera.x) * worldSize(zoom) + size.width / 2, visible.left + visible.width / 2, .00001)
    close((center.y - camera.y) * worldSize(zoom) + size.height / 2, visible.top + visible.height / 2, .00001)
    const initial = viewport(raw, visible)!
    assert.ok(sameCamera(initial, target))
    const measured = viewport(raw, visible, initial.frame)!
    assert.ok(sameCamera(measured, target))
    const restored = nativeCamera(measured, visible)!
    assert.ok(sameCamera(restored, raw))
    assert.ok(measured.bounds.south > initial.frame.south && measured.bounds.north < initial.frame.north)
    assert.ok(measured.bounds.west > initial.frame.west && measured.bounds.east < initial.frame.east)
  }
})

test('sheet-only changes crop the frame without moving the native camera', () => {
  const low = visibleFrame(size, { top: 112, bottom: 126 })!
  const high = visibleFrame(size, { top: 112, bottom: 388 })!
  const raw = nativeCamera(city, low)!
  const lower = viewport(raw, low)!
  const upper = viewport(raw, high)!
  assert.deepEqual(upper.frame, lower.frame)
  assert.equal(upper.zoom, lower.zoom)
  close(upper.bounds.north, lower.bounds.north)
  assert.ok(upper.bounds.south > lower.bounds.south)
  assert.ok(upper.center.latitude > lower.center.latitude)
  assert.equal(visibleFrame(size, { top: 112, bottom: 590 }), null)
  assert.equal(visibleFrame({ width: 0, height: 0 }), null)
  assert.equal(visibleFrame({ width: 240, height: NaN }), null)
})

test('route framing keeps the original order, pads endpoints and caps coincident points', () => {
  const points = [
    { latitude: 45.26, longitude: 19.83 },
    city.center,
    { latitude: 44.02, longitude: 20.92 },
  ]
  const raw = commandCamera({ key: 'route', fit: points }, visible)!
  const { bounds } = viewport(raw, visible)!
  for (const point of points) {
    assert.ok(bounds.west < point.longitude && point.longitude < bounds.east)
    assert.ok(bounds.south < point.latitude && point.latitude < bounds.north)
  }
  assert.equal(points[0]?.latitude, 45.26)
  assert.equal(fitPoints([city.center, city.center], visible, 16)?.zoom, 16)
  assert.equal(fitPoints([], visible), null)
  assert.equal(fitPoints([city.center, { latitude: 99, longitude: 40 }], visible), null)
  const wrap = fitPoints([{ latitude: 0, longitude: 179.9 }, { latitude: 0, longitude: -179.9 }], visible)!
  close(Math.abs(wrap.center.longitude), 180)
  assert.ok(wrap.zoom > 8)
})

test('bad geometry never substitutes a real place', () => {
  for (const latitude of [NaN, Infinity, -90, 90, 97]) {
    const center = { latitude, longitude: 10 }
    assert.equal(validPoint(center), false)
    assert.equal(nativeCamera({ center, zoom: 12 }, visible), null)
    assert.equal(viewport({ center, zoom: 12 }, visible), null)
  }
  assert.equal(nativeCamera({ ...city, zoom: Infinity }, visible), null)
  assert.equal(validPoint({ latitude: 0, longitude: 181 }), false)
})
