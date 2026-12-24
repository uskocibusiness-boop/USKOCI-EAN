import { hashKey, type InfiniteData, type QueryClient } from '@tanstack/react-query'
import { pickedCity, sameSearch, validBounds, validRadius, type Filters, type Scope, type SearchBody, type SearchPage } from './filters.ts'
import { visiblePin } from './focus.ts'
import { validPoint } from '../map/geometry.ts'
import { instantMillis } from '../region/index.ts'
import { nextClosing, uniqueItems } from './results.ts'

export type StampedPage = SearchPage & { requested: number }
export const freshness = 20_000
export const discoveryKey = (body: SearchBody) => ['tasks.search', 'discovery', body] as const

// When a warm tab is targeted by a new link, its old search must not
// restart while the route effect is applying the new filters.
export function matchesRoute(filters: Filters, group?: Scope, incoming?: Filters) {
  return !incoming || (!group && (filters === incoming || sameSearch(filters, incoming)))
}

/** The server's ALL result is a disjoint union in the same sort order.
 * Reuse a complete subset within this session only. A partial result
 * cannot supply a cursor for a different mode, even when the page is full.
 */
export function initialSearch(cache: QueryClient, body: SearchBody, now = Date.now()) {
  if (body.bounds && !body.ids) {
    const frame = inCache(cache, body, now)
    if (frame) return frame
  }
  if (body.mode === 'ALL' || body.ids) return
  const mixed: SearchBody = { ...body, mode: 'ALL' }
  delete mixed.map
  const state = cache.getQueryState<InfiniteData<StampedPage>>(discoveryKey(mixed))
  if (state?.status !== 'success' || state.isInvalidated || state.fetchStatus !== 'idle') return
  const first = state.data?.pages[0]
  if (!first || first.total < first.onSite || first.onSite < 0) return
  // Fetching more pages may have advanced dataUpdatedAt. It must never
  // extend the freshness of the first page or a task's closing time.
  const stamp = Math.min(first.requested, state.dataUpdatedAt)
  if (!(stamp <= now && now - stamp < freshness) || first.requested + nextClosing([first]) <= now) return
  const local = body.mode === 'ON_SITE'
  const total = local ? first.onSite : first.total - first.onSite
  const items = first.items.filter(item => item.mode === body.mode)
  if (total !== items.length || new Set(items.map(item => item.id)).size !== total) return
  if (local && !first.pins) return
  const page: StampedPage = {
    ...first, total, items, next: null, onSite: local ? total : 0, pins: local ? first.pins : null,
  }
  return {
    initialData: { pages: [page], pageParams: [null] },
    initialDataUpdatedAt: stamp,
  }
}

type FrameData = InfiniteData<StampedPage>

// Expiration is independent of transport. A suspended timer, a failed
// refresh or a second page must not turn a closed job back into an offer.
export function openFrame(pages: readonly StampedPage[] | undefined, now = Date.now()) {
  const first = pages?.[0]
  const closed = new Set<string>()
  let next = Infinity
  for (const page of pages ?? []) {
    const server = instantMillis(page.serverTime)
    for (const job of page.items) {
      if (!job.closesAt) continue
      const end = page.requested + (instantMillis(job.closesAt) - server)
      if (end <= now) closed.add(job.id)
      else next = Math.min(next,end)
    }
  }
  const all = uniqueItems(pages)
  if (!first || !closed.size) return { first, items:all, next, expired:false }
  const items = all.filter(item => !closed.has(item.id))
  const local = all.filter(item => closed.has(item.id) && item.mode === 'ON_SITE').length
  const active = {
    ...first, items:first.items.filter(item => !closed.has(item.id)),
    onSite:Math.max(0,first.onSite-local), total:Math.max(0,first.total-closed.size),
    // A grid cell has no membership list. Do not present its old count
    // after a local task closed while awaiting the corrected grid.
    pins:local && first.pins
      ? first.pins.filter(pin => pin.count===1 && !closed.has(pin.id)) : first.pins,
  }
  return { first:active, items, next, expired:true }
}

function audience(body: SearchBody) {
  return hashKey([{ ...body, bounds:undefined }])
}

function usable(page: StampedPage, now: number) {
  return page.requested <= now && page.requested + nextClosing([page]) > now
}

// The first pan drops the city or radius restriction. Only the visible
// layer may bridge that transition. Counts, cards and cursors still need a
// server answer. This comparison must never be used to seed the cache.
function samePanFilters(before:SearchBody,next:SearchBody) {
  if (next.placeId || next.radiusKm || (next.center && next.order!=='NEAR')) return false
  const city=before.placeId && pickedCity({kind:'city',placeId:before.placeId})
  const radius=before.center && validPoint(before.center) && validRadius(before.radiusKm)
  const nearby=before.order==='NEAR' && validBounds(before.bounds)
  if (!city && !radius && !nearby) return false
  return audience({...before,placeId:undefined,radiusKm:undefined,center:undefined}) ===
    audience({...next,center:undefined})
}

// While a new area is in flight keep only the map drawing. Never treat
// the previous count, cards or cursor as the result of a different query.
export function panPreview<Data extends FrameData>(next: SearchBody, key: readonly unknown[] | undefined,
  previous: Data | undefined, invalidated: boolean, now = Date.now(), visible?: FrameData) {
  if (invalidated || !previous?.pages[0]?.pins?.length || !next.bounds || next.ids ||
    next.mode === 'REMOTE' || key?.[0] !== 'tasks.search' || key[1] !== 'discovery') return
  const before = key[2] as SearchBody
  // An older drawing may survive a continuous on-screen pan only. It
  // cannot be revived from history, after a tab switch or on a new filter.
  if (!before || before.ids || !validBounds(next.bounds) || previous.pages.some(page => page.requested > now)) return
  const same = audience(before) === audience(next)
  if (!same && (previous !== visible || !samePanFilters(before,next))) return
  if ((!same || previous !== visible) && (now - previous.pages[0].requested >= freshness ||
    previous.pages.some(page => !usable(page, now)))) return
  // The live layer is projected through openFrame even when offline.
  // Keep unrelated pins drawn while dropping only the known closed ones.
  return previous
}

function contains(area: SearchBody['bounds'], point: { latitude:number; longitude:number }) {
  return !area || visiblePin(area, point)
}

// A fresh read can prove that a job disappeared, moved or appeared in
// an overlap. Retire conflicting frames, including the exact keys to
// which the user might pan back. Keep disjoint and unchanged neighbours.
export function reconcileFrames(cache: QueryClient, body: SearchBody, page: StampedPage) {
  if (!page.pins || body.ids || body.placeId || body.radiusKm || body.center) return
  const group = audience({...body, mode:'ON_SITE'})
  const points = new Map(page.pins.map(pin => [pin.id, pin]))
  const aggregated = page.pins.some(pin => pin.count !== 1 || pin.bounds)
  for (const entry of cache.getQueryCache().findAll({queryKey:['tasks.search','discovery'],type:'inactive'})) {
    const source = entry.queryKey[2] as SearchBody
    const old = (entry.state.data as FrameData | undefined)?.pages[0]
    if (!old?.pins || !source || entry.getObserversCount() || entry.state.fetchStatus !== 'idle' ||
      old.requested > page.requested || source.ids || source.placeId || source.radiusKm || source.center ||
      audience({...source,mode:'ON_SITE'}) !== group) continue
    const a = source.bounds, b = body.bounds
    if (a && b && (a.east < b.west || a.west > b.east || a.north < b.south || a.south > b.north)) continue
    // Grid counts cannot prove continuity of individual jobs.
    const prior = new Set(old.pins.map(pin => pin.id))
    if (aggregated || old.pins.some(pin => {
      if (pin.count !== 1 || pin.bounds) return true
      const newer = points.get(pin.id)
      return newer ? newer.latitude !== pin.latitude || newer.longitude !== pin.longitude ||
        newer.amount !== pin.amount || newer.basis !== pin.basis || newer.currency !== pin.currency
        : contains(b,pin)
    }) || page.pins.some(pin => contains(a,pin) && !prior.has(pin.id)) ||
      (source.mode === 'ALL' && body.mode === 'ALL' && old.total-old.onSite !== page.total-page.onSite)) {
      cache.removeQueries({queryKey:entry.queryKey,exact:true})
    }
  }
}

// SQL returns all public points up to 300, independently of pagination.
// A narrower viewport can be answered locally only if every visible
// point has a card, all remote cards are known and ordering is unchanged.
function inCache(cache: QueryClient, body: SearchBody, now: number) {
  const bounds = body.bounds
  if (!validBounds(bounds) || body.mode === 'REMOTE' || body.map === false || body.ids ||
    body.placeId || body.radiusKm || body.order === 'NEAR' || cache.getQueryState(discoveryKey(body))) return
  const match = audience(body)
  const stored = cache.getQueryCache().findAll({queryKey:['tasks.search','discovery']})
    .sort((a,b) => b.state.dataUpdatedAt - a.state.dataUpdatedAt)
  for (const entry of stored) {
    const source = entry.queryKey[2] as SearchBody
    const state = entry.state
    if (!source || source.ids || source.placeId || source.radiusKm || source.center ||
      state.status !== 'success' || state.isInvalidated || state.fetchStatus !== 'idle' ||
      audience(source) !== match) continue
    const outer = source.bounds
    if (outer && (!validBounds(outer) || outer.west > bounds.west || outer.east < bounds.east ||
      outer.north < bounds.north || outer.south > bounds.south)) continue
    const pages = (state.data as FrameData | undefined)?.pages
    const first = pages?.[0]
    if (!pages || !first || !first.pins) continue
    const stamp = Math.min(first.requested, state.dataUpdatedAt)
    if (!(stamp <= now && now - stamp < freshness) ||
      pages.some(page => !usable(page, now) || page.asOf !== first.asOf)) return
    if (first.onSite > 300 || first.pins.length !== first.onSite || first.total < first.onSite ||
      first.pins.some(pin => pin.count !== 1 || pin.bounds || !validPoint(pin)) ||
      new Set(first.pins.map(pin => pin.id)).size !== first.onSite) return
    const pins = first.pins.filter(pin => visiblePin(bounds, pin))
    const ids = new Set(pins.map(pin => pin.id))
    const remote = first.total - first.onSite
    const total = pins.length + remote
    if ((body.mode === 'ON_SITE' && remote !== 0) || total > body.limit) return
    const items = uniqueItems(pages).filter(item => item.mode === 'REMOTE' || ids.has(item.id))
    if (items.length !== total || items.filter(item => item.mode === 'REMOTE').length !== remote) return
    const page: StampedPage = { ...first, total, onSite:pins.length, pins, items, next:null }
    if (!usable(page, now)) return
    return { initialData:{ pages:[page], pageParams:[null] }, initialDataUpdatedAt:stamp }
  }
}
