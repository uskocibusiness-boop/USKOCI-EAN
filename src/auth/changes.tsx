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
    let channel: ReturnType<typeof api.channel> | undefined
    let retry: ReturnType<typeof setTimeout> | undefined
    let delay = 500
    let refresh: ReturnType<typeof setTimeout> | undefined
    let read: AbortController | undefined

    function stopRead() {
      clearTimeout(refresh)
      read?.abort()
    }

    async function snapshot(again = true) {
      stopRead()
      const controller = read = new AbortController()
      const { data, error, status } = await api.from('changes').select('user_id,revision,topic,ref')
        .eq('user_id', userId).abortSignal(controller.signal).maybeSingle()
      if (controller.signal.aborted) return
      if (data) accept(data as Signal)
      // PostgREST already retries transport failures and HTTP 503/520.
      else if (again && error && (status === 502 || status === 504)) {
        refresh = setTimeout(() => void snapshot(false), 1500)
      }
    }

    function later() {
      if (!live || retry !== undefined) return
      retry = setTimeout(connect, delay)
      delay = Math.min(delay * 2, 10_000)
    }

    function connect() {
      retry = undefined
      if (!live) return
      // Empty sockets can begin their deferred shutdown as Android wakes.
      // A join during a clean close has no automatic reconnect.
      if (api.realtime.isDisconnecting()) { later(); return }
      const next = api.channel('changes-' + userId, { config: { postgres_changes_options: { wait: true } } })
      channel = next
      next.on('postgres_changes', { event: '*', schema: 'public', table: 'changes',
        filter: 'user_id=eq.' + userId }, payload => accept(payload.new as Signal))
        .subscribe(status => {
          if (!live || channel !== next) return
          if (status === 'SUBSCRIBED') {
            delay = 500
            void snapshot()
          } else if (status === 'CLOSED') {
            stopRead()
            channel = undefined
            later()
          } else if (status === 'TIMED_OUT' && api.realtime.isConnecting()) {
            // SDK handles the rejoin. Catch up once even if the socket hasn't opened.
            void snapshot()
          }
        })
    }

    connect()
    return () => {
      live = false
      clearTimeout(retry)
      stopRead()
      close()
      if (channel) void api.removeChannel(channel)
    }
  }, [userId, cache, active, revisions])
  return null
}
