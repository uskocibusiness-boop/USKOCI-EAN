import assert from 'node:assert/strict'
import test from 'node:test'
import { InfiniteQueryObserver, QueryClient } from '@tanstack/react-query'
import { applyInFrame, areaQueue, inFrame, visibleArea, visiblePin } from '../../src/discovery/focus.ts'
import { defaults, mapSurface, searchBody, type Filters } from '../../src/discovery/filters.ts'
import { discoveryKey } from '../../src/discovery/search-cache.ts'

const frame = { west: 19.84238, east: 19.85642, south: 45.24911, north: 45.26781 }
const box = { west: 19.8423, east: 19.8565, south: 45.2491, north: 45.2679 }

test('only deliberate map changes start one bounded card + marker search at any zoom', () => {
  for (const reason of ['command', 'initial', 'layout'] as const) assert.equal(visibleArea(frame, reason), undefined)
  for (const reason of ['gesture', 'cluster'] as const) {
    assert.deepEqual(visibleArea(frame, reason), box)
    assert.deepEqual(visibleArea({ west: 18, east: 24, north: 47, south: 41 }, reason),
      { west: 18, east: 24, north: 47, south: 41 })
    for (const east of [NaN, Infinity, frame.west, 181]) {
      assert.equal(visibleArea({ ...frame, east }, reason), undefined)
    }
  }
})

test('one burst, a return to the same box and a cancelled gesture do not cause extra reads', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const queue = areaQueue()
  const requests: Filters[] = []
  let current = defaults
  const commit = (bounds: typeof frame) => {
    const next = inFrame(current, bounds)
    if (next !== current) requests.push(next)
    current = next
  }
  for (let i = 4; i >= 0; i--) {
    queue.settle(visibleArea({ ...frame, east: frame.east + i }, 'gesture'), commit)
    t.mock.timers.tick(200)
  }
  assert.equal(requests.length, 0)
  t.mock.timers.tick(60)
  assert.equal(requests.length, 1)
  assert.deepEqual(searchBody(current).bounds, box)
  queue.settle(visibleArea({ ...frame, east: frame.east + .000001 }, 'gesture'), commit)
  t.mock.timers.tick(400)
  queue.settle({ ...box, east: 21 }, commit)
  queue.take()
  t.mock.timers.tick(400)
  assert.equal(requests.length, 1)
  queue.settle({ ...box, east: 22 }, commit)
  current = inFrame({ ...current, forMe: true }, queue.take())
  t.mock.timers.tick(800)
  assert.equal(requests.length, 1)
  assert.equal(searchBody(current).bounds?.east, 22)
  assert.ok(current.forMe)
})

test('panning replaces only the geographic area and preserves the query, date, offer and distance order', () => {
  const before: Filters = { ...defaults, forMe: true, query: 'Krečenje', market: 'RS', mode: 'ALL', day: 'TODAY',
    area: { kind: 'city', placeId: 'gn:792680' }, order: 'NEAR', withPrice: true, basis: 'HOURLY',
    minimum: { currency: 'RSD', minAmount: 200000 } }
  const next = inFrame(before, box)
  assert.deepEqual(next, { ...before, area: { kind: 'bounds', bounds: box } })
  const query = searchBody(next)
  assert.equal(query.limit, 20)
  assert.equal(query.map, undefined)
  assert.equal(query.placeId, undefined)
  assert.deepEqual(query.bounds, box)
  assert.equal(query.order, 'NEAR')
  assert.equal(query.forMe, true)
  const remote = { ...before, mode: 'REMOTE' as const }
  assert.equal(inFrame(remote, box), remote)
  assert.equal(searchBody(remote).bounds, undefined)
  assert.equal(inFrame(before, undefined), before)
  const onlyRemote = { ON_SITE: 0, REMOTE: 12 }
  assert.equal(mapSurface('ALL', onlyRemote, false, true, true, true), 'map')
  assert.equal(mapSurface('REMOTE', onlyRemote, false, true, true, true), 'list')
  assert.equal(mapSurface('ALL', onlyRemote, false, false, true), 'list')
})

test('late responses for a previous area cannot replace the active list or pins', async () => {
  const cache = new QueryClient({ defaultOptions: { queries: { gcTime: Infinity, retry: false } } })
  const requests: AbortSignal[] = []
  let finish!: (value: string) => void
  const slow = new Promise<string>(resolve => { finish = resolve })
  const options = (east: number) => ({
    queryKey: discoveryKey(searchBody(inFrame(defaults, { ...box, east }))),
    initialPageParam: null, getNextPageParam: () => undefined,
    queryFn: async ({ signal }: { signal: AbortSignal }) => {
      requests.push(signal)
      return east === 21 ? slow : 'latest'
    },
  })
  const observer = new InfiniteQueryObserver(cache, options(21))
  const received: string[] = []
  const unsubscribe = observer.subscribe(result => {
    if (result.data) received.push(...result.data.pages)
  })
  try {
    observer.setOptions(options(22))
    assert.equal(requests.length, 2)
    assert.equal(requests[0]?.aborted, true)
    await observer.refetch({ cancelRefetch: false })
    finish('outdated')
    await slow
    await new Promise(resolve => setImmediate(resolve))
    assert.equal(requests.length, 2)
    assert.equal(received.at(-1), 'latest')
    assert.ok(!received.includes('outdated'))
  } finally {
    unsubscribe()
    cache.clear()
  }
})

test('a pin tap consumes a pending viewport once; later camera commands cannot replace it', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const queue = areaQueue()
  let commits = 0
  const tap = () => {
    const bounds = queue.take()
    if (!bounds) return
    commits++
    return inFrame(defaults, bounds)
  }
  queue.settle(box, () => { commits++ })
  assert.deepEqual(tap()?.area, { kind: 'bounds', bounds: box })
  assert.equal(tap(), undefined)
  for (const reason of ['layout', 'command', 'initial'] as const) {
    queue.settle(visibleArea(frame, reason), () => { commits++ })
  }
  t.mock.timers.tick(2000)
  assert.equal(commits, 1)
  assert.equal(visiblePin(box, { longitude: box.east, latitude: box.south }), true)
  assert.equal(visiblePin(box, { longitude: 19.85, latitude: 45.25 }), true)
  assert.equal(visiblePin(box, { longitude: 20.3, latitude: 45.25 }), false)
  assert.equal(visiblePin(box), false)
})

test('a map settling under the filter editor waits for close and yields to an explicit place', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const queue = areaQueue()
  const before: Filters = { ...defaults, area: { kind: 'city', placeId: 'gn:792680' } }
  const date: Filters = { ...before, day: 'TODAY' }
  const city: Filters = { ...before, area: { kind: 'city', placeId: 'gn:3194360' } }
  queue.settle(frame, () => assert.fail('previous search was not cancelled'))
  queue.settle(box)
  t.mock.timers.tick(3000)
  const saved = queue.take()
  assert.deepEqual(saved, box)
  assert.deepEqual(inFrame(before, saved).area, { kind: 'bounds', bounds: box })
  assert.deepEqual(applyInFrame(before, date, saved, false), { ...date, area: { kind: 'bounds', bounds: box } })
  assert.equal(applyInFrame(before, city, saved, true), city)
  assert.equal(applyInFrame(before, before, saved, true), before)
  assert.equal(applyInFrame(before, defaults, saved, false), defaults)
  assert.equal(queue.take(), undefined)
})

test('a deliberate nearby view replaces the old city once without sending a precise position', t => {
  t.mock.timers.enable({apis:['setTimeout']})
  const queue=areaQueue()
  const filters:Filters={...defaults,mode:'ON_SITE',day:'TODAY',forMe:true,area:{kind:'city',placeId:'gn:792680'}}
  const received:Filters[]=[]
  const apply=(value:typeof frame)=>{received.push(inFrame(filters,value))}
  queue.settle(visibleArea(frame,'nearby'),apply)
  t.mock.timers.tick(259)
  assert.equal(received.length,0)
  t.mock.timers.tick(1)
  assert.equal(received.length,1)
  const next=received[0]!
  const query=searchBody(next)
  assert.deepEqual(query.bounds,{west:19.842,east:19.857,south:45.249,north:45.268})
  assert.equal(query.placeId,undefined)
  assert.equal(query.center,undefined)
  assert.equal(next.day,'TODAY')
  assert.equal(next.forMe,true)
  assert.equal(inFrame(next,visibleArea(frame,'nearby')),next)
  assert.equal(visibleArea({...frame,north:NaN},'nearby'),undefined)
  // A pan during the animation takes precedence over the device position.
  queue.settle(visibleArea(frame,'nearby'),apply)
  queue.settle(visibleArea({...frame,west:19.8351},'gesture'),apply)
  t.mock.timers.tick(500)
  assert.equal(received.length,2)
  assert.deepEqual(searchBody(received[1]!).bounds,visibleArea({...frame,west:19.8351},'gesture'))
})
