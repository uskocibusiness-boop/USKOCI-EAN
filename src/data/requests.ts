import { useCallback, useRef, useState } from 'react'
import { randomUUID } from 'expo-crypto'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { commit, commitMessage, Failure, read, type Params } from './rpc'
import type { MessageIntent } from './message-send'
import type { Receipt } from './models'

// One cache per authenticated session. A refetch uses the latest confirmed
// filter values and passes its cancellation signal through to PostgREST.
export function useRead<T>(op: string, body: Params = {}, enabled = true, staleTime = 30_000) {
  return useQuery<T, Error>({
    queryKey: [op, body], queryFn: async ({ signal, client, queryKey }) => {
      const initial = op === 'account.self' && client.getQueryData(queryKey) === undefined
      const start = initial ? Date.now() : 0
      try { return await read<T>(op, body, signal) }
      catch (e) {
        // Do not make the user wait for a second full transport timeout on
        // cold start. Retain reconnection, explicit retry and pool backoff.
        if (initial && Date.now() - start >= 8_000 && e instanceof Failure &&
            e.code === 'NETWORK' && e.uncertain && !e.poolRetry) throw new Failure(e.code)
        throw e
      }
    },
    staleTime, enabled,
  })
}

export function useCommand() {
  const cache = useQueryClient()
  const active = useRef(false)
  const retry = useRef<{ fingerprint: string; id: string } | undefined>(undefined)
  const [pending, setPending] = useState(false)
  const [error, setError] = useState<unknown>()
  const clear = useCallback(() => setError(undefined), [])
  const run = useCallback(async <T extends Receipt = Receipt>(
    op: string, body: Params, refresh: readonly string[] = [], message?: MessageIntent,
  ): Promise<T | undefined> => {
    if (active.current) return
    active.current = true
    setPending(true)
    setError(undefined)
    let unresolvedMessage = false
    try {
      const fingerprint = JSON.stringify([op, body, message?.userId])
      const previous = retry.current?.fingerprint === fingerprint ? retry.current : undefined
      unresolvedMessage = op === 'messages.send' && !!message && !!previous
      const id = previous?.id ?? randomUUID()
      retry.current = { fingerprint, id }
      const result = op === 'messages.send' && message
        ? await commitMessage<T>(body,id,message) : await commit<T>(op,body,id)
      retry.current = undefined
      if (refresh.length) void cache.invalidateQueries({
        predicate: q => refresh.includes(String(q.queryKey[0])),
      })
      return result
    } catch (cause) {
      // A later rejection (even before dispatch, on blur or a session
      // change) cannot disprove the original message's missing receipt.
      if (cause instanceof Failure && !cause.uncertain && !unresolvedMessage) retry.current = undefined
      setError(cause)
    } finally {
      active.current = false
      setPending(false)
    }
  }, [cache])
  return { run, pending, error, clear }
}
