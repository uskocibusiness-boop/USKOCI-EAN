import { useEffect, useState } from 'react'
import { AppState } from 'react-native'
import { useQueryClient } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { Revisions, type Signal } from './revisions'

// One authorized subscription for the foreground account. If revisions have
// been skipped, refresh the active views instead of replaying stale events.
export function Changes({ userId, initialRevision }: { userId: string; initialRevision: number }) {
  const cache = useQueryClient()
  const [revisions] = useState(() => new Revisions(userId, initialRevision))
  const [active, setActive] = useState(AppState.currentState !== 'background')
  useEffect(() => {
    const watch = AppState.addEventListener('change', next => setActive(next === 'active'))
    return () => watch.remove()
  }, [])
  useEffect(() => {
    if (!active) return
    let live = true
    let timer: ReturnType<typeof setTimeout> | undefined
    function flush(background: boolean) {
      const match = revisions.drain()
      if (!match) return
      void cache.invalidateQueries({
        predicate: q => match(q.queryKey),
        refetchType: background ? 'none' : 'active',
      })
    }
    function accept(row: Signal) {
      if (!live || !revisions.accept(row) || timer) return
      timer = setTimeout(() => {
        timer = undefined
        if (live) flush(false)
      }, 120)
    }
    const api = backend()
    const channel = api.channel('changes-' + userId)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'changes',
        filter: 'user_id=eq.' + userId }, payload => accept(payload.new as Signal))
      .subscribe(status => {
        if (status === 'SUBSCRIBED' && live) {
          // Close the snapshot/subscription gap, also after losing the socket.
          void api.from('changes').select('user_id,revision,topic,ref').eq('user_id', userId).maybeSingle()
            .then(({ data }) => { if (data) accept(data as Signal) })
        }
      })
    return () => {
      live = false
      clearTimeout(timer)
      // A revision received just before blur has advanced the cursor. Mark
      // affected views stale now, or the reconnect snapshot would skip it.
      flush(true)
      void api.removeChannel(channel)
    }
  }, [userId, cache, active, revisions])
  return null
}
