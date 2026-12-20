import assert from 'node:assert/strict'
import test from 'node:test'
import { defaults, searchBody } from '../../src/discovery/filters.ts'
import { enoughPins, pinRequest, pinWindow, sameBox } from '../../src/discovery/focus.ts'

const frame = { zoom: 14, bounds: { west: 19.84238, east: 19.85642, south: 45.24911, north: 45.26781 } }
const box = { west: 19.84, east: 19.86, south: 45.245, north: 45.27 }
const page = {
  asOf: '2026-12-20T09:00:00+00:00', onSite: 570,
  pins: [
    { id: 'grid-1-1', count: 177, latitude: 45.22, longitude: 19.84,
      bounds: { west: 19.8, east: 19.88, south: 45.15, north: 45.29 } },
    { id: 'grid-14-8', count: 393, latitude: 44.87, longitude: 20.4,
      bounds: { west: 20.35, east: 20.45, south: 44.84, north: 44.91 } },
  ],
}
const base = searchBody({ ...defaults, mode: 'ALL', query: 'Krečenje', forMe: true, market: 'RS',
  withPrice: true, minimum: { minAmount: 200_000, currency: 'RSD' }, day: 'TODAY', basis: 'HOURLY' })

test('only an intentional zoom or cluster press can start coarse window reads, never GPS or automatic positioning', () => {
  for (const reason of ['command', 'initial', 'layout'] as const) assert.equal(pinWindow(frame, reason), undefined)
  assert.equal(pinWindow(frame, 'command', box), undefined)
  assert.equal(pinWindow({ ...frame, zoom: 13.999 }, 'gesture', box), undefined)
  assert.equal(pinWindow({ ...frame, bounds: { ...box, east: NaN } }, 'gesture', box), undefined)
  assert.equal(pinWindow(frame, 'layout', box), box)
  assert.deepEqual(pinWindow(frame, 'gesture'), box)
  assert.deepEqual(pinWindow(frame, 'cluster'), box)
  const moved = { ...frame, bounds: { ...frame.bounds, west: 19.843 } }
  assert.equal(pinWindow(moved, 'gesture', box), box)
  assert.equal(sameBox(undefined, box), false)
})

test('refinement preserves filters and snapshot without changing list, fetching a single mandatory card only', () => {
  const original = JSON.stringify([page, base])
  const wanted = pinRequest(base, page, box)
  assert.deepEqual(wanted, { ...base, limit: 1, mode: 'ON_SITE', asOf: page.asOf, bounds: box })
  assert.equal(JSON.stringify([page, base]), original)
  assert.equal(JSON.stringify(wanted).includes('19.84238'), false)
  const bounds = { ...box, east: box.east - .005, south: box.south - .2 }
  assert.deepEqual(pinRequest({ ...base, bounds }, page, box)?.bounds, { ...box, east: bounds.east })
})

test('skip complete, invisible, stale or non-refinable grids and remote-only listings', () => {
  assert.equal(pinRequest(base, page, undefined), undefined)
  assert.equal(pinRequest(base, undefined, box), undefined)
  assert.equal(pinRequest(base, { ...page, onSite: 300 }, box), undefined)
  assert.equal(pinRequest(base, { ...page, pins: null }, box), undefined)
  assert.equal(pinRequest(base, { ...page, pins: page.pins.map(pin => ({ ...pin, count: 1 })) }, box), undefined)
  assert.equal(pinRequest(base, page, { ...box, west: 20, east: 21 }), undefined)
  assert.equal(pinRequest(base, page, { west: 19, south: 44, east: 21, north: 46 }), undefined)
  assert.equal(pinRequest({ ...base, mode: 'REMOTE' }, page, box), undefined)
  assert.equal(pinRequest({ ...base, map: false }, page, box), undefined)
  const line = { west: 19.85, east: 19.85, north: 45.25, south: 45.25 }
  assert.ok(pinRequest(base, { ...page, pins: [{ ...page.pins[0]!, bounds: line }, page.pins[1]!] }, box))
})

test('do not duplicate pending windows or narrow a complete set of 300 individual pins', () => {
  assert.equal(enoughPins(box, { ...box }), true)
  assert.equal(enoughPins(box, frame.bounds, 300), true)
  assert.equal(enoughPins(box, frame.bounds, 0), true)
  assert.equal(enoughPins(box, frame.bounds, 301), false)
  assert.equal(enoughPins(frame.bounds, box, 300), false)
  assert.equal(enoughPins(undefined, box, 0), false)
})
