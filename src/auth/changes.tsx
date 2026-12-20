import { useEffect, useRef, useState } from 'react'
import { AppState } from 'react-native'
import { useQueryClient } from '@tanstack/react-query'
import { backend } from '@/data/client'

type Signal = { user_id: string; revision: number; topic: string; ref: string | null }

const groups: Record<string, string[]> = {
  account: ['account','tasks','work','agreements','messages','profile','schedule','applications','questions'],
  work: ['work','profile','tasks','drafts'],
  tasks: ['tasks','applications','agreements','messages','drafts','questions','schedule'],
  agreements: ['agreements','messages','applications','schedule','tasks','profile'],
  messages: ['messages'],
  schedule: ['schedule','agreements'],
  alerts: ['alerts'],
  support: ['support','tasks','applications','messages','profile','work','agreements','questions','schedule'],
}

// One authorized subscription for the foreground account. If revisions have
// been skipped, refresh the active views instead of replaying stale events.
export function Changes({ userId, initialRevision }: { userId: string; initialRevision: number }) {
  const cache = useQueryClient()
  const revision = useRef(initialRevision)
  const [active, setActive] = useState(AppState.currentState !== 'background')
  useEffect(() => {
    const watch = AppState.addEventListener('change', next => setActive(next === 'active'))
    return () => watch.remove()
  }, [])
  useEffect(() => {
    if (!active) return
    let live = true
    let timer: ReturnType<typeof setTimeout> | undefined
    const changed = new Set<string>()
    function accept(row: Signal) {
      if (!live || row.user_id !== userId || row.revision <= revision.current) return
      if (row.revision !== revision.current + 1 || !groups[row.topic]) changed.add('*')
      else for (const domain of groups[row.topic]) changed.add(domain)
      changed.add('alerts')
      if (row.topic !== 'messages' && row.topic !== 'alerts') changed.add('home')
      revision.current = row.revision
      if (timer) return
      timer = setTimeout(() => {
        timer = undefined
        if (!live) return
        const keys = new Set(changed)
        changed.clear()
        void cache.invalidateQueries({ predicate: item => keys.has('*') || keys.has(String(item.queryKey[0]).split('.')[0]) })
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
    return () => { live = false; clearTimeout(timer); void api.removeChannel(channel) }
  }, [userId, cache, active])
  return null
}
