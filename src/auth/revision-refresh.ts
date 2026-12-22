import type { Query, QueryClient } from '@tanstack/react-query'
import type { Revisions, Signal } from './revisions.ts'

// One foreground subscription. The cursor lives across subscriptions, the
// pending reads belong only to the account and query instances visible now.
export function watchRevisions(cache: QueryClient, revisions: Revisions) {
  // Android can resume focus before the previous subscription finishes
  // closing. Recover a cancelled initial read even if focus already fired.
  void cache.refetchQueries({
    type: 'active', fetchStatus: 'idle',
    predicate: q => q.state.isInvalidated && q.state.status === 'pending',
  }, { cancelRefetch: false })
  let live = true
  let timer: ReturnType<typeof setTimeout> | undefined
  const waiting = new Map<Query, Promise<unknown>>()

  function follow(query: Query, read: Promise<unknown>) {
    if (waiting.get(query) === read) return
    waiting.set(query, read)
    const settled = () => {
      if (waiting.get(query) !== read) return
      waiting.delete(query)
      // A replacement request already started after this batch. Do not
      // retry a permission failure or wake a disabled/unmounted observer.
      if ((query.promise && query.promise !== read) || cache.getQueryCache().get(query.queryHash) !== query) return
      void cache.invalidateQueries({
        predicate: candidate => candidate === query,
        refetchType: live && query.state.status !== 'error' ? 'active' : 'none',
      }, { cancelRefetch: false })
    }
    void read.then(settled, settled)
  }

  function flush() {
    timer = undefined
    const match = revisions.drain()
    if (!match) return
    const predicate = (query: Query) => match(query.queryKey)
    for (const query of cache.getQueryCache().findAll({ predicate })) {
      // An imperative fetchQuery (e.g. resolving a route) has its own
      // caller. Only screen observations can be replaced by refetchQueries.
      if (query.state.fetchStatus !== 'idle' && query.getObserversCount() && !query.isStatic()) {
        if (live && match.coalesce && query.isActive() && query.promise) {
          // A fetch started before the signal may return an earlier snapshot.
          // In particular, invalidation alone joins a pending first page.
          follow(query, query.promise)
        } else {
          // A gap or access change must also replace an unfinished first
          // load. Its old result must never clear the new invalidation.
          waiting.delete(query)
          void query.cancel({ revert: true })
        }
      }
      query.invalidate()
    }
    if (live) void cache.refetchQueries({ predicate, type: 'active', fetchStatus: 'idle' }, { cancelRefetch: false })
  }

  function accept(row: Signal) {
    if (!live || !revisions.accept(row) || timer !== undefined) return
    timer = setTimeout(flush, 120)
  }

  function close() {
    if (!live) return
    live = false
    clearTimeout(timer)
    // Mark both unflushed and in-flight batches stale before backgrounding.
    // A reconnect snapshot of the same revision will be ignored.
    flush()
    for (const [query,read] of waiting) {
      if (query.promise && query.promise !== read) continue
      void query.cancel({ revert: true })
      query.invalidate()
    }
    waiting.clear()
  }

  return { accept, close }
}
