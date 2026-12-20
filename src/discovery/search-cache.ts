import type { InfiniteData, QueryClient } from '@tanstack/react-query'
import { sameSearch, type Filters, type Scope, type SearchBody, type SearchPage } from './filters.ts'
import { nextClosing } from './results.ts'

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
