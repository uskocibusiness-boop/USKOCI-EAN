import { useEffect, useMemo, useRef, useState } from 'react'
import { useInfiniteQuery, useQuery, useQueryClient } from '@tanstack/react-query'
import type { MapBounds } from '@/map/types'
import { useRead } from '@/data/requests'
import { read } from '@/data/rpc'
import { vault } from '@/data/client'
import { nextClosing, uniqueItems } from './results.ts'
import { discoveryKey, freshness, initialSearch, type StampedPage } from './search-cache.ts'
import { enoughPins, pinRequest, sameBox } from './focus.ts'
import {
  restoreFilters, sameSaved, savedFilters, searchBody, type Filters, type Scope, type SearchBody, type SearchCursor, type SearchPage,
} from './filters.ts'

type PageKey = { asOf: string; cursor: SearchCursor }

type PinSearch = { base: SearchBody; request: NonNullable<ReturnType<typeof pinRequest>> }

/** Refinement replaces only the marker layer. It never resets the cards,
 * their cursors or counters. Keep the first grid if the detail read fails. */
export function useFocusedPins(base: SearchBody, page: SearchPage | undefined, window: MapBounds | undefined, active: boolean) {
  const wanted = useMemo(() => pinRequest(base, page, window), [base, page, window])
  const [last, setLast] = useState<PinSearch>()
  const request = last && last.request.asOf === page?.asOf && last.base === base ? last.request : undefined
  const result = useQuery({
    queryKey: ['tasks.search', 'pins', request ?? null],
    enabled: active && !!request && sameBox(request.bounds, wanted?.bounds),
    // A task invalidation must refresh the list first. Its new asOf creates
    // a new key, so fetching the old window in parallel would only waste a read.
    staleTime: 'static', gcTime: freshness, retry: false,
    queryFn: async ({ signal }) => {
      const { pins, onSite } = await read<SearchPage>('tasks.search', request!, signal)
      return { pins, onSite }
    },
  })
  const enough = enoughPins(request?.bounds, wanted?.bounds, result.data?.onSite)
  const busy = result.isFetching
  useEffect(() => {
    if (!active || !wanted || enough || busy) return
    const timer = setTimeout(() => setLast({ base, request: wanted }), 350)
    return () => clearTimeout(timer)
  }, [active, base, wanted, enough, busy])
  return enough && !result.isError && result.data?.pins ? result.data.pins : page?.pins
}

export function useResults(filters: Filters, group: Scope | undefined, enabled: boolean) {
  const body = useMemo(() => searchBody(filters, group), [filters, group])
  const cache = useQueryClient()
  const initial = useMemo(() => initialSearch(cache, body), [cache, body])
  const result = useInfiniteQuery({
    ...initial, queryKey: discoveryKey(body), enabled, staleTime: freshness,
    initialPageParam: null as PageKey | null,
    queryFn: async ({ pageParam, signal }): Promise<StampedPage> => {
      const requested = Date.now()
      const page = await read<SearchPage>('tasks.search',
        pageParam ? { ...body, ...pageParam, map: false } : body, signal)
      return { ...page, requested }
    },
    getNextPageParam: (page, pages) => {
      if (!page.next || pages.slice(0, -1).some(p => p.next?.id === page.next?.id)) return
      return { asOf: pages[0].asOf, cursor: page.next }
    },
  })
  const { data, refetch, isError } = result
  // A single timer for the first approaching deadline on loaded cards.
  // A focus/visibility change does not start a polling loop.
  useEffect(() => {
    if (!enabled || !data || isError) return
    const deadline = Math.min(...data.pages.map(page => page.requested + nextClosing([page])))
    if (!Number.isFinite(deadline)) return
    const timer = setTimeout(() => void refetch({ cancelRefetch: false }),
      Math.min(2_147_000_000, Math.max(800, deadline - Date.now() + 300)))
    return () => clearTimeout(timer)
  }, [enabled, data, refetch, isError])
  const items = useMemo(() => uniqueItems(data?.pages), [data])
  const first = data?.pages[0]
  return { result, body, first, items }
}

export function useSelected(id: string | null, base: SearchBody, enabled: boolean) {
  const body = useMemo(() => id ? { ...base, ids: [id], map: false, limit: 1 } : {}, [base, id])
  return useRead<SearchPage>('tasks.search', body, !!id && enabled, freshness)
}

export function useSavedSearches(userId: string) {
  const key = 'discovery.v1.' + userId
  const [saved, setSaved] = useState<Filters[]>()
  const [failed, setFailed] = useState(false)
  const [busy, wait] = useState(false)
  const locked = useRef(false)
  const load = async () => {
    if (locked.current) return
    locked.current = true
    wait(true)
    setFailed(false)
    try { setSaved(restoreFilters(await vault.getItem(key))) }
    catch { setFailed(true) }
    finally { wait(false); locked.current = false }
  }
  useEffect(() => { void load() }, [key])
  const change = async (draft: Filters, remove: boolean) => {
    if (!saved || locked.current) return false
    const other = saved.filter(item => !sameSaved(item, draft))
    const next = remove ? other : [savedFilters(draft), ...other]
    locked.current = true
    wait(true)
    setFailed(false)
    try {
      if (next.length) await vault.setItem(key, JSON.stringify(next))
      else await vault.removeItem(key)
      setSaved(next)
      return true
    } catch { setFailed(true); return false }
    finally { wait(false); locked.current = false }
  }
  return { saved, failed, busy, change, load }
}
