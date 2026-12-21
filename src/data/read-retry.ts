import type { QueryClient } from '@tanstack/react-query'
import { Failure } from './rpc'

// A tab can remain mounted with enabled=false. TanStack stops scheduling
// new reads then, but an already scheduled retry still runs on that tab.
export function watchBusyReads(client: QueryClient) {
  const cache = client.getQueryCache()
  let live = true
  const stop = cache.subscribe(event => {
    if (event.type !== 'observerOptionsUpdated' && event.type !== 'observerRemoved' &&
      !(event.type === 'updated' && event.action.type === 'failed')) return
    const { query } = event
    const failure = query.state.fetchFailureReason
    if (!(failure instanceof Failure) || !failure.poolRetry || query.isActive() || !query.getObserversCount()) return
    const { until } = failure.poolRetry
    // Let another observer of this exact key take over in the same render.
    queueMicrotask(() => {
      if (!live || cache.get(query.queryHash) !== query || query.isActive() || !query.getObserversCount()) return
      const state = query.state
      if (state.fetchFailureReason !== failure || state.fetchStatus === 'idle') return
      // Never interrupt a second request which may already be on the wire.
      if (state.fetchStatus !== 'paused' && performance.now() >= until) return
      void query.cancel({ revert: true })
      query.invalidate()
    })
  })
  return () => { live = false; stop() }
}
