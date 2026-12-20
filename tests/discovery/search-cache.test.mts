import assert from 'node:assert/strict'
import test from 'node:test'
import { QueryClient } from '@tanstack/react-query'
import { initialCamera } from '../../src/discovery/camera.ts'
import { defaults, fromRoute, mapSurface, modeCounts, searchBody, type Mode } from '../../src/discovery/filters.ts'
import { discoveryKey, freshness, initialSearch, matchesRoute, type StampedPage } from '../../src/discovery/search-cache.ts'
import type { JobCardData } from '../../src/jobs/models.ts'
import { fitPoints } from '../../src/map/geometry.ts'
import { searchPlaces } from '../../src/places/index.ts'

const server = '2026-12-20T12:00:00Z'
const task = (id: string, mode: JobCardData['mode']) => ({ id, mode, closesAt: null }) as JobCardData
const page = (requested: number): StampedPage => ({
  serverTime: server, asOf: server, requested, total: 3, onSite: 2, next: null,
  items: [task('A', 'ON_SITE'), task('B', 'REMOTE'), task('C', 'ON_SITE')],
  pins: ['A', 'C'].map(id => ({ id, count: 1, latitude: 44.8, longitude: 20.46 })),
})
const client = () => new QueryClient({ defaultOptions: { queries: { gcTime: Infinity, retry: false } } })
const body = (mode: Mode) => searchBody({ ...defaults, mode, forMe: true })

test('a warm tab waits for incoming filters instead of starting the old request first', () => {
  const incoming = fromRoute({ forMe: '1' }).filters
  assert.equal(matchesRoute(defaults, undefined, incoming), false)
  assert.equal(matchesRoute(incoming, { ids: ['A'] }, incoming), false)
  assert.equal(matchesRoute({ ...incoming, query: '  ' }, undefined, incoming), true)
  assert.equal(matchesRoute(defaults), true)
  assert.equal(matchesRoute(defaults, undefined, fromRoute({ placeId: 'gn:792680' }).filters), false)
})

test('ALL, on-site, ALL, remote and back need one successful read for a complete mixed page', async () => {
  const cache = client()
  const calls: Mode[] = []
  const request = async (mode: Mode) => {
    const filter = body(mode)
    const result = await cache.fetchInfiniteQuery({
      queryKey: discoveryKey(filter), ...initialSearch(cache, filter), staleTime: freshness,
      initialPageParam: null, getNextPageParam: () => undefined,
      queryFn: async () => {
        calls.push(mode)
        return page(Date.now())
      },
    })
    return result.pages[0]!
  }
  const mixed = await request('ALL')
  const local = await request('ON_SITE')
  assert.deepEqual(local.items.map(item => item.id), ['A','C'])
  assert.deepEqual(local.pins, mixed.pins)
  assert.deepEqual([local.onSite, local.total, local.next], [2,2,null])
  assert.deepEqual(await request('ALL'), mixed)
  const remote = await request('REMOTE')
  assert.deepEqual(remote.items.map(item => item.id), ['B'])
  assert.deepEqual([remote.onSite, remote.total, remote.pins, remote.next], [0,1,null,null])
  assert.deepEqual(await request('ALL'), mixed)
  assert.deepEqual(calls, ['ALL'])
  await cache.invalidateQueries({ queryKey: ['tasks.search'] })
  await request('ALL')
  assert.deepEqual(calls, ['ALL','ALL'])
})

test('never borrow another audience, city, group, price, account or invalidated result', async () => {
  const now = Date.now()
  const cache = client()
  cache.setQueryData(discoveryKey(body('ALL')), { pages: [page(now)], pageParams: [null] })
  const local = body('ON_SITE')
  assert.ok(initialSearch(cache, local, now))
  assert.equal(initialSearch(client(), local, now), undefined)
  for (const change of [{ forMe: false }, { placeId: 'gn:792680' }, { ids: ['A'] }, { withPrice: true },
    { query: 'Krečenje' }, { mode: 'ALL' as const }, { order: 'CLOSING' as const }]) {
    assert.equal(initialSearch(cache, { ...local, ...change }, now), undefined)
  }
  await cache.invalidateQueries({ queryKey: ['tasks.search'] })
  assert.equal(initialSearch(cache, local, now), undefined)
})

test('a new page cannot extend freshness, authorize a partial subset or postpone a closing deadline', () => {
  const cache = client()
  const requested = Date.now() - 10_000
  function seed(first: StampedPage) {
    cache.setQueryData(discoveryKey(body('ALL')), { pages: [first], pageParams: [null] })
  }
  const first = page(requested)
  seed(first)
  const local = body('ON_SITE')
  assert.equal(initialSearch(cache, local, requested + 1_000)?.initialDataUpdatedAt, requested)
  assert.equal(initialSearch(cache, local, requested + freshness), undefined)
  assert.equal(initialSearch(cache, local, requested - 100), undefined)
  seed({ ...first, items: first.items.slice(0,2), next: { id: 'B', key: '0' } })
  assert.equal(initialSearch(cache, local, requested), undefined)
  assert.equal(initialSearch(cache, body('REMOTE'), requested)?.initialData.pages[0].next, null)
  seed({ ...first, items: [first.items[0], first.items[1], first.items[0]] })
  assert.equal(initialSearch(cache, local, requested), undefined)
  seed({ ...first, pins: null })
  assert.equal(initialSearch(cache, local, requested), undefined)
  seed({ ...first, items: first.items.map(item => ({ ...item, closesAt: '2026-12-20T12:00:05Z' })) })
  assert.ok(initialSearch(cache, local, requested + 4_999))
  assert.equal(initialSearch(cache, local, requested + 5_000), undefined)
})

test('first map frame for Serbia matches the four priority cities without a text search', () => {
  const places = searchPlaces('', { market: 'RS', limit: 4 })
  for (const size of [{ width: 360, height: 520 }, { width: 770, height: 460 }]) {
    const view = fitPoints(places, size, 8)!
    assert.deepEqual(initialCamera('RS', undefined, size), { ...view, zoom: Math.max(view.zoom, 6.5) })
  }
})

test('a cold mixed search with remote results never starts native tiles, a running map stays ready while fetching', () => {
  const remote = modeCounts('ALL', { total: 8, onSite: 0 })
  const mixed = modeCounts('ALL', { total: 8, onSite: 5 })
  assert.equal(mapSurface('ALL', undefined, true, false, true), 'waiting')
  assert.equal(mapSurface('ALL', remote, false, false, true), 'list')
  assert.equal(mapSurface('ALL', mixed, false, false, true), 'map')
  assert.equal(mapSurface('ALL', undefined, true, true, true), 'map')
  assert.equal(mapSurface('ALL', undefined, false, false, true), 'map')
  assert.equal(mapSurface('ON_SITE', undefined, true, false, true), 'map')
  assert.equal(mapSurface('ON_SITE', undefined, false, false, false), 'waiting')
  assert.equal(mapSurface('ON_SITE', undefined, false, true, false), 'map')
  assert.equal(mapSurface('REMOTE', undefined, false, true, true), 'list')
})
