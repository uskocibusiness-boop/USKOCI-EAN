import { hashKey, type InfiniteData, type QueryClient } from '@tanstack/react-query'
import { sameSearch, validBounds, type Filters, type Scope, type SearchBody, type SearchPage } from './filters.ts'
import { visiblePin } from './focus.ts'
import { validPoint } from '../map/geometry.ts'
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

function audience(body: SearchBody) {
  return hashKey([{ ...body, bounds:undefined, center:undefined, placeId:undefined, radiusKm:undefined }])
}

function usable(page: StampedPage, now: number) {
  return page.requested <= now && page.requested + nextClosing([page]) > now
}

// While a new area is in flight keep only the map drawing. Never treat
// the previous count, cards or cursor as the result of a different query.
export function panPreview<Data extends FrameData>(next: SearchBody, key: readonly unknown[] | undefined,
  previous: Data | undefined, invalidated: boolean, now = Date.now()) {
  if (invalidated || !previous?.pages[0]?.pins?.length || !next.bounds || next.ids ||
    next.mode === 'REMOTE' || key?.[0] !== 'tasks.search' || key[1] !== 'discovery') return
  const before = key[2] as SearchBody
  if (!before || before.ids || audience(before) !== audience(next) ||
    previous.pages.some(page => !usable(page, now))) return
  return previous
}

// SQL returns all public points up to 300, independently of pagination.
// A narrower viewport can be answered locally only if every visible
// point has a card, all remote cards are known and ordering is unchanged.
function inCache(cache: QueryClient, body: SearchBody, now: number) {
  const bounds = body.bounds
  if (!validBounds(bounds) || body.mode === 'REMOTE' || body.map === false || body.ids ||
    body.placeId || body.radiusKm || body.order === 'NEAR' || cache.getQueryState(discoveryKey(body))) return
  const match = audience(body)
  const stored = cache.getQueryCache().findAll({ queryKey: ['tasks.search','discovery'] })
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
