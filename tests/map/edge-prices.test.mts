import assert from 'node:assert/strict'
import test from 'node:test'
import { project, worldSize } from '../../src/map/geometry.ts'
import { clusterTarget, markerData, pinDelta, pinHit, pinPixels } from '../../src/map/markers.ts'
import { browseGroups, browseTarget } from '../../src/map/spread.ts'
import type { MapMarker, MapPoint } from '../../src/map/types.ts'

const center = { latitude: 45, longitude: 0 }

function at(x: number, y: number, zoom = 16, point: MapPoint = center) {
  const p = project(point), scale = worldSize(zoom)
  return {
    longitude: ((p.x + x / scale) * 360 + 360) % 360 - 180,
    latitude: Math.atan(Math.sinh((1 - 2 * (p.y + y / scale)) * Math.PI)) * 180 / Math.PI,
  }
}

function scene(n: number, point = center): MapMarker[] {
  // Two to twelve jobs on one public point, plus one independent pin on either side.
  return Array.from({length:n}, (_,i) => {
    const side = i < n - 2 ? 0 : i === n - 2 ? -1 : 1
    return { ...at(side * 80.5, side * -1.2, 16, point), id: side < 0 ? 'left' : side > 0 ? 'right' : 'p' + i,
      price: (side < 0 ? '6.300' : side > 0 ? '6.400' : (5100 + i * 100).toLocaleString('de-DE')) + ' RSD' }
  })
}

type Feature = { geometry: { coordinates: number[] }; properties: {
  key: string; price?: string; pinOffset?: number[]; priceOffset?: number[]
} }

test('fitted price captions stay attached and tappable as more jobs arrive without another zoom', () => {
  for (const point of [center, { ...center, longitude: 179.99995 }]) {
    const first = scene(4, point)
    const frame = { width: 720 / 1.75, height: 550, center: point }
    const group = browseGroups(first, 12.5, null, frame)[0]!
    const target = browseTarget(group, 12.5, frame, first)!
    assert.deepEqual(target, clusterTarget(group, 12.5, frame))
    for (const height of [550, 425]) for (const n of [4, 7, 14]) {
      const jobs = scene(n, point)
      const view = { ...frame, height, center:target.center }
      const zoom = target.zoom, scale = pinPixels(zoom, view)
      for (const id of [null, jobs[0]!.id, jobs[n-2]!.id, jobs[n-1]!.id]) {
        const groups = browseGroups(jobs.toReversed(), zoom, id, view)
        const { byKey, data } = markerData(groups)
        const features: Feature[] = JSON.parse(data).features
        assert.equal(features.filter(f => f.properties.price).length, n)
        const keys = [...byKey.keys()].toReversed()
        const boxes: number[][] = []
        function reserve(left:number, top:number, right:number, bottom:number) {
          assert.ok(left >= -view.width / 2 + 2.99 && right <= view.width / 2 - 2.99)
          assert.ok(top >= -height / 2 && bottom <= height / 2)
          for (const b of boxes) assert.ok(right <= b[0]! || left >= b[2]! || bottom <= b[1]! || top >= b[3]!)
          boxes.push([left,top,right,bottom])
        }
        for (const { properties:p, geometry } of features) {
          const g = byKey.get(p.key)!, job = jobs.find(m => m.id === g.ids[0])!
          const tip = pinDelta(g.anchor, project(view.center), scale)
          const layout = g.layout!, label = layout.label!
          const x = tip.x + layout.x, y = tip.y + layout.y
          const priceX = tip.x + (p.priceOffset?.[0] ?? 0) * (g.selected ? 14 : 12.5)
          assert.deepEqual(geometry.coordinates, [job.longitude, job.latitude])
          assert.equal(p.price, job.price)
          reserve(x - 24, y - 56, x + 24, y + 2)
          reserve(priceX - label.width / 2, y + 3, priceX + label.width / 2, y + label.height)
          if (Math.abs(tip.x) > 100) {
            assert.equal(x, tip.x)
            assert.equal(y, tip.y)
            assert.ok(Math.abs(priceX) < Math.abs(x) && Math.abs(priceX - x) <= 14)
            assert.deepEqual(p.pinOffset ?? [0,0], [0,0])
          }
          const hit = (px:number, py:number) => pinHit(byKey, keys, at(px, py, zoom, target.center), zoom, view)
          assert.equal(hit(x, y - 25), g)
          for (const dx of [0, 2 - label.width / 2, label.width / 2 - 2]) assert.equal(hit(priceX + dx, y + 13), g)
        }
      }
    }
  }
})

test('a clipped price must not evict a centred label or escape its own marker', () => {
  const width = 320, frame = { width, height: 500, center }
  for (const x of [38, 26]) {
    const jobs = [ ...scene(4).slice(0, 2), { ...at(x - width / 2, x === 26 ? 120 : 0), id:'a', price:'5.300 RSD' } ]
    const shown = browseGroups(jobs, 16, null, frame)
    assert.equal(shown.length, 3)
    assert.deepEqual(shown.filter(g => g.layout?.label).map(g => g.ids[0]), ['p0','p1'])
    assert.equal(shown[0]?.layout?.x, 0)
  }
})

test('an inner end of a shifted edge caption does not select the next price', () => {
  const frame = { width: 360, height: 550, center }
  const jobs = scene(4)
  const cluster = browseGroups(jobs, 12.5, null, frame)[0]!
  const target = browseTarget(cluster, 12.5, frame, jobs)!
  const view = { ...frame, center: target.center }
  const { byKey } = markerData(browseGroups(jobs, target.zoom, null, view))
  assert.equal([...byKey.values()].filter(g => g.layout?.label).length, 4)
  for (const side of [-1, 1]) {
    const point = at(side * 92, 13, target.zoom, view.center)
    const key = side < 0 ? 'left' : 'right'
    assert.equal(pinHit(byKey, [...byKey.keys()].toReversed(), point, target.zoom, view)?.ids[0], key)
  }
})
