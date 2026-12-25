import { useCallback, useRef, useState } from 'react'
import { randomUUID } from 'expo-crypto'
import { onlineManager, useQuery, useQueryClient, type QueryClient } from '@tanstack/react-query'
import { commit, commitMessage, Failure, read, type Params } from './rpc'
import type { MessageIntent } from './message-send'
import type { Receipt } from './models'

// A slow device can spend much of the first read waiting for the session.
// Give Query's one retry the rest of the usual 20 s budget, at least 5 s.
class SlowAccountRead extends Failure {
  readonly remaining:number
  constructor(elapsed:number) {
    super('NETWORK',true)
    this.remaining=Math.max(5_000,20_000-elapsed)
  }
}

async function retryAccount<T>(body:Params,parent:AbortSignal,remaining:number) {
  const request=new AbortController()
  const stop=()=>request.abort()
  parent.addEventListener('abort',stop)
  const timer=setTimeout(stop,remaining)
  try {
    const stopped=new Promise<never>((_,reject)=>{
      request.signal.addEventListener('abort',()=>reject(new Failure('NETWORK')),{once:true})
    })
    return await Promise.race([read<T>('account.self',body,request.signal),stopped])
  } finally {
    clearTimeout(timer)
    parent.removeEventListener('abort',stop)
  }
}

// A fresh public profile can arrive while the underlying task or message
// is still fresh too. Update the explicit person only. Never use initials,
// names or a missing portrait as evidence of permission to display a photo.
export function reconcilePortrait(client: QueryClient, id: string, next: string | null) {
  if (!id) return
  const retired = new Set<string>()
  function update(value: unknown, clearPreview = false): unknown {
    if (!value || typeof value !== 'object') return value
    if (Array.isArray(value)) {
      let copy: unknown[] | undefined
      for (let i = 0; i < value.length; i++) {
        const changed = update(value[i],clearPreview)
        if (changed !== value[i]) (copy ??= value.slice())[i] = changed
      }
      return copy ?? value
    }
    const row = value as Record<string,unknown>
    if (typeof row.avatarId === 'string' && row.avatarId && row.avatarId !== next) {
      // A schedule row carries the agreement ID. Compact groups omit person IDs.
      const preview = typeof row.person === 'string' || (row.id === undefined && 'initial' in row)
      if (clearPreview && preview && retired.has(row.avatarId)) return { ...row, avatarId:null }
      if (!clearPreview && !preview && row.id === id) {
        retired.add(row.avatarId)
        return { ...row, avatarId:next }
      }
    }
    let copy: Record<string,unknown> | undefined
    for (const field in row) {
      const item = row[field]
      if (!item || typeof item !== 'object') continue
      const changed = update(item,clearPreview)
      if (changed !== item) (copy ??= {...row})[field] = changed
    }
    return copy ?? value
  }
  const queries = client.getQueryCache().getAll()
  for (const query of queries) {
    if (!/^(tasks|applications|agreements|messages|home|schedule|work)\./.test(String(query.queryKey[0]))) continue
    const data = update(query.state.data)
    // Preserve invalidation, timestamp, pending refetch and errors.
    if (data !== query.state.data) query.setState({ data })
  }
  if (!retired.size) return
  // Only the server can authorize a replacement in a compact preview.
  // Retire an exact prior media ID and let inactive lists refresh on focus.
  const affected = new Set<string>()
  for (const query of queries) {
    if (!['home.feed','tasks.mine','agreements.list','schedule.list'].includes(String(query.queryKey[0]))) continue
    const data = update(query.state.data,true)
    if (data === query.state.data) continue
    query.setState({ data })
    affected.add(query.queryHash)
  }
  if (affected.size) void client.invalidateQueries({predicate:q=>affected.has(q.queryHash)})
}

// One cache per authenticated session. A refetch uses the latest confirmed
// filter values and passes its cancellation signal through to PostgREST.
export function useRead<T>(op: string, body: Params = {}, enabled = true, staleTime = 30_000) {
  return useQuery<T, Error>({
    queryKey: [op, body], queryFn: async ({ signal, client, queryKey }) => {
      const initial = op === 'account.self' && client.getQueryData(queryKey) === undefined
      const cause=initial && client.getQueryState(queryKey)?.fetchFailureReason
      if (cause instanceof SlowAccountRead) {
        if (signal.aborted || !onlineManager.isOnline()) throw cause
        return retryAccount<T>(body,signal,cause.remaining)
      }
      const start = initial ? Date.now() : 0
      try {
        const data = await read<T>(op, body, signal)
        if (!signal.aborted && (op === 'work.person' || op === 'account.self')) {
          type Snapshot = {id:string; avatarId?:string | null}
          const info = data as {userId?:string; person?:Snapshot; profile?:Snapshot} | null
          const person = op === 'work.person' ? info?.person : info?.profile
          if (person && person.id === (op === 'work.person' ? body.userId : info?.userId) &&
              (typeof person.avatarId === 'string' || person.avatarId === null))
            reconcilePortrait(client, person.id, person.avatarId)
        }
        return data
      } catch (e) {
        if (initial && e instanceof Failure && e.code === 'NETWORK' && e.uncertain && !e.poolRetry) {
          const elapsed=Date.now()-start
          if (elapsed>=8_000) throw new SlowAccountRead(elapsed)
        }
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
