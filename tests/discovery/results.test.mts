import assert from 'node:assert/strict'
import test from 'node:test'
import { areaCamera, firstPinTargets, initialCamera, revealPin } from '../../src/discovery/camera.ts'
import { chooseMode, defaults, listOnlyFor, modeCounts, searchBody, toggleMode, type Pin, type SearchPage } from '../../src/discovery/filters.ts'
import { groupScope, heights, markerFor, needsTaskLookup, nextClosing, nextLevel, uniqueItems } from '../../src/discovery/results.ts'
import { nativeCamera, viewport, visibleFrame } from '../../src/map/geometry.ts'
import { browseGroups, browseTarget } from '../../src/map/spread.ts'
import { clusterPin } from '../../src/map/symbols.ts'
import { searchPlaces } from '../../src/places/index.ts'
import type { JobCardData } from '../../src/jobs/models.ts'
import type { Translator } from '../../src/i18n/index.tsx'

const id = (n: number) => 'ddee1199-0000-4000-8000-' + String(n).padStart(12, '0')
test('mixed results use the server totals, with a draggable map only for real locations', () => {
  const both=modeCounts('ALL',{total:1500,onSite:322})
  assert.deepEqual(both,{ON_SITE:322,REMOTE:1178})
  assert.equal(listOnlyFor('ALL',both),false)
  assert.equal(listOnlyFor('ALL',modeCounts('ALL',{total:3,onSite:0})),true)
  assert.equal(listOnlyFor('ALL',modeCounts('ALL',{total:0,onSite:0})),false)
  assert.equal(listOnlyFor('REMOTE'),true)
  assert.equal(listOnlyFor('ON_SITE'),false)
  assert.equal(modeCounts('REMOTE',{total:3,onSite:0}),undefined)
})

const point = { latitude: 44.0123, longitude: 20.9012 }
const pin: Pin = { ...point, id: id(1), count: 1, amount: 123401, currency: 'RSD', basis: 'PER_PERSON' }
const echo: Translator = (key, params) => key.replace('{amount}', String(params?.amount ?? ''))

test('turning off the local capsule leaves a full remote list and no map or device coordinates in its query', () => {
  const start = { ...defaults, area: { kind: 'near' as const, center: point, radiusKm: 10 } }
  const both = chooseMode(start, toggleMode(start.mode, 'REMOTE'))
  assert.equal(both.mode, 'ALL')
  assert.equal(listOnlyFor(both.mode, modeCounts('ALL', { total: 12, onSite: 1 })), false)
  const remote = chooseMode(both, toggleMode(both.mode, 'ON_SITE'))
  assert.equal(remote.mode, 'REMOTE')
  assert.equal(listOnlyFor(remote.mode), true)
  assert.deepEqual(searchBody(remote), { ...searchBody(defaults), mode: 'REMOTE', map: false })
  const restored = chooseMode(remote, toggleMode(remote.mode, 'ON_SITE'))
  assert.deepEqual(restored, both)
  assert.deepEqual(chooseMode(restored, toggleMode(restored.mode, 'REMOTE')), {...start,modeSource:'manual'})
})

test('a selected task is fetched separately only for incomplete pages or a known individual pin', () => {
  const page = { total: 1, pins: [pin] }
  assert.equal(needsTaskLookup(null, page, 1, true), false)
  assert.equal(needsTaskLookup(id(1), undefined, 0, false), false)
  assert.equal(needsTaskLookup(id(2), page, 1, false), false)
  assert.equal(needsTaskLookup(id(1), page, 1, false), true)
  assert.equal(needsTaskLookup(id(2), page, 0, false), true)
  assert.equal(needsTaskLookup(id(2), page, 1, true), true)
  assert.equal(needsTaskLookup(id(1), { total: 1, pins: [{ ...pin, count: 9 }] }, 1, false), false)
})

test('tap on coincident pins returns the precise public id subset, retaining other filters', () => {
  const pins = [pin, { ...pin, id: id(2) }, { ...pin, id: id(3) }]
  const group = groupScope([id(2), id(1)], pins)
  assert.deepEqual(group, { ids: [id(1), id(2)] })
  const f = { ...defaults, mode: 'ALL' as const, day: 'TODAY' as const, forMe: true }
  assert.deepEqual(searchBody(f, group!), { ...searchBody(f), mode: 'ON_SITE', ...group })
  assert.equal(groupScope([id(4)], pins), null)
  assert.equal(groupScope([], pins), null)
})

test('a server bucket with a single public coordinate always produces valid intersected bounds', () => {
  const bounds = { west: point.longitude, east: point.longitude, north: point.latitude, south: point.latitude }
  const cell = { ...point, id: 'grid-1-2', count: 900, bounds }
  const scope = groupScope([cell.id], [cell], { ...bounds, east: point.longitude + 1, north: point.latitude + 1 })
  assert.ok(scope && 'bounds' in scope)
  assert.equal(scope.bounds.west, bounds.west)
  assert.equal(scope.bounds.south, bounds.south)
  assert.ok(scope.bounds.east > bounds.east && scope.bounds.north > bounds.north)
  assert.equal(markerFor(cell, 'en', echo).price, undefined)
})

test('pin prices retain their basis, currency and cents without projecting job data', () => {
  const input = { ...pin, privateLabel: 'Skriveno' }
  assert.deepEqual(markerFor(input, 'sr-Latn', echo), { ...point, id: pin.id, count: 1, price: '1.234,01 RSD po osobi' })
  assert.equal(markerFor({ ...pin, amount: null }, 'en', echo).price, 'Ponude')
  assert.equal(markerFor({ ...pin, basis: 'HOURLY' }, 'en', echo).price, '1,234.01 RSD po satu po osobi')
})

test('the map, split and full list stops are ordered and leave the toolbar unobstructed', () => {
  for (const [size, top, low] of [[760, 124, 69], [610, 105, 84], [520, 170, 96], [300, 104, 89]]) {
    const stops = heights(size, top, low)
    assert.equal(stops[0], low)
    assert.ok(stops[0] < stops[1] && stops[1] < stops[2])
    assert.equal(stops[2] + top, size)
  }
  assert.equal(nextLevel(nextLevel(nextLevel(0))), 0)
})

test('city selection centers once on the exact public anchor and expands for a larger radius', () => {
  const selected = searchPlaces('Novi Sad')[0]
  const area = { kind: 'city', placeId: selected.id } as const
  const frame = { width: 350, height: 430 }
  assert.deepEqual(initialCamera('RS', area, frame).center,
    { latitude: selected.latitude, longitude: selected.longitude })
  const small = areaCamera({ ...area, radiusKm: 1 }, frame)
  const large = areaCamera({ ...area, radiusKm: 80 }, frame)
  assert.ok(small && large && small.zoom > large.zoom)
  assert.equal(areaCamera(undefined, frame), undefined)
})

test('pages are deduplicated by job and a pending close uses server time instead of the device clock', () => {
  const now = '2026-12-20T09:00:00+00:00'
  const job = { id: id(1), closesAt: null } as JobCardData
  const page: SearchPage = { items: [job], serverTime: now, asOf: now, total: 2, onSite: 0, pins: null, next: null }
  const later = { ...page, items: [job, { ...job, id: id(2), closesAt: '2026-12-20T10:00:57+01:00' }] }
  assert.deepEqual(uniqueItems([page, later]).map(v => v.id), [id(1), id(2)])
  assert.equal(nextClosing([page]), Infinity)
  assert.equal(nextClosing([page, later]), 57_000)
})

test('the first visible on-site cards set the frame once, with a public bucket fallback', () => {
  const other = { ...pin, id: id(2), latitude: 45.26, longitude: 19.84 }
  const pins = [pin, other, { ...other, id: id(3), latitude: NaN }]
  const items = [{ id: pin.id, mode: 'REMOTE' }, { id: other.id, mode: 'ON_SITE' }] as JobCardData[]
  assert.deepEqual(firstPinTargets({ items, pins }), [{ latitude: 45.26, longitude: 19.84 }])
  assert.deepEqual(firstPinTargets({ items, pins: null }), [])
  assert.deepEqual(firstPinTargets({ items, pins: [{ ...pin, id: 'group', count: 327 }] }), [point])
})

test('the split fits the first card above the tabs, reserving space for a pin, price, credits and touch target', () => {
  // Logical dimensions of the small 360×760 Android test device.
  const bar = 71, summary = 72, card = 258
  const [low, split, full] = heights(684, 127, summary, bar, card)
  assert.equal(low, 72)
  assert.ok(split - summary - bar - card >= 12)
  assert.ok(full - split >= 140)
  const long = heights(684, 127, summary, bar, 477)
  assert.ok(long[2] - long[1] >= 140)
})

test('lifting a list only reframes a clipped single pin, preserving the previous zoom', () => {
  const size = { width: 360, height: 708 }
  const low = visibleFrame(size, { top: 127, bottom: 96 })!
  const half = visibleFrame(size, { top: 127, bottom: 441 })!
  const camera = nativeCamera({ center: point, zoom: 12.5 }, low)!
  const cropped = viewport(camera, half)!
  assert.equal(revealPin(viewport(camera, low)!, [pin], low), null)
  const next = revealPin(cropped, [pin], half)
  assert.deepEqual(next, { center: point, zoom: 12.5 })
  const adjusted = viewport(nativeCamera(next!, half)!, half)!
  assert.equal(revealPin(adjusted, [pin], half), null)
  assert.equal(revealPin(cropped, [pin, { ...pin, id: id(2) }], half), null)
  assert.equal(revealPin(cropped, [{ ...pin, count: 2 }], half), null)
  assert.equal(revealPin(cropped, null, half), null)
})

test('a newly covered count follows the actual grouping, keeping scale and horizontal position', () => {
  const size = { width: 412, height: 845 }
  const low = visibleFrame(size, { top: 123, bottom: 84 })!
  const half = visibleFrame(size, { top: 123, bottom: 441 })!
  const initial = { center: { ...point, longitude: point.longitude - .003 }, zoom: 12.5 }
  const camera = nativeCamera(initial, low)!
  const cropped = viewport(camera, half)!
  const nearby = { ...pin, id: id(2), longitude: pin.longitude + .0003 }
  const pins = [{ ...pin, count: 9 }, nearby, { ...pin, id: id(3) }]
  const group = browseGroups(pins, cropped.zoom, null, { ...half, ...cropped })[0]!
  assert.equal(group.count, 11)
  const target = browseTarget(group, cropped.zoom, half, pins)
  assert.ok(target && target.zoom > cropped.zoom)
  for (const same of [pins, [nearby, pin], [{ ...pin, count: 11 }]]) {
    const next = revealPin(cropped, same, half, low.height)
    assert.deepEqual(next, { center: { latitude: point.latitude, longitude: cropped.center.longitude }, zoom: cropped.zoom })
    const native = nativeCamera(next!, half)!
    const adjusted = viewport(native, half)!
    const shown = browseGroups(same, adjusted.zoom, null, { ...half, ...adjusted })
    assert.equal(shown.length, 1)
    assert.ok(half.height / 2 > clusterPin.height)
    assert.equal(revealPin(adjusted, same, half, low.height), null)
    assert.equal(revealPin(viewport(native, low)!, same, low, low.height), null)
  }
  assert.deepEqual(browseTarget(group, cropped.zoom, half, pins), target)
  assert.equal(revealPin(cropped, [pin, { ...nearby, longitude: pin.longitude + .008 }], half, low.height), null)
  assert.equal(revealPin(cropped, pins, half, half.height), null)
  assert.equal(revealPin(cropped, pins, { ...half, height: 110 }, low.height), null)
  assert.equal(revealPin(cropped, [{ ...pin, count: 5, latitude: 0 }], half, low.height), null)
  assert.equal(revealPin(cropped, [{ ...pin, count: 5, longitude: 0 }], half, low.height), null)
  assert.equal(revealPin(cropped, [pin, pin], half, low.height), null)
  const detail = viewport(nativeCamera({ center: point, zoom: 16 }, low)!, half)!
  assert.equal(revealPin(detail, [pin, { ...pin, id: id(2) }], half, low.height), null)
  assert.equal(revealPin(cropped, pins, half, NaN), null)
})
