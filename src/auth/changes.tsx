import { useEffect, useState } from 'react'
import { AppState } from 'react-native'
import { useQueryClient } from '@tanstack/react-query'
import { backend } from '@/data/client'
import { Revisions, type Signal } from './revisions'
import { watchRevisions } from './revision-refresh'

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
    const { accept, close } = watchRevisions(cache, revisions)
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
      close()
      void api.removeChannel(channel)
    }
  }, [userId, cache, active, revisions])
  return null
}
