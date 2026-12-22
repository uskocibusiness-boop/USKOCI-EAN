import { useEffect, useMemo, useRef, useState } from 'react'
import { focusManager, onlineManager, useInfiniteQuery, useQueryClient, type InfiniteData } from '@tanstack/react-query'
import { useRead } from '@/data/requests'
import { read } from '@/data/rpc'
import { vault } from '@/data/client'
import { discoveryKey, freshness, initialSearch, openFrame, panPreview, reconcileFrames, type StampedPage } from './search-cache.ts'
import {
  restoreFilters, sameSaved, savedFilters, searchBody, type Filters, type Scope, type SearchBody, type SearchCursor, type SearchPage,
} from './filters.ts'

type PageKey = { asOf: string; cursor: SearchCursor }

// Never poll an idle map. Wake only for a known deadline or app resume.
// The projection stops showing expired cards even when the refresh fails.
function useOpenFrame(pages: StampedPage[] | undefined, enabled: boolean, refetch?: (options:{cancelRefetch:boolean})=>unknown) {
  const [revision, renew] = useState(0)
  const frame = useMemo(() => openFrame(pages), [enabled, pages, revision])
  const checked = useRef<{pages:StampedPage[]; next:number} | null>(null)
  useEffect(() => {
    if (!enabled || !pages) return
    let timer: ReturnType<typeof setTimeout>
    const check = () => {
      clearTimeout(timer)
      if (!focusManager.isFocused()) return
      const delay = frame.next - Date.now()
      if (delay <= 0) { renew(n => n + 1); return }
      if (frame.expired && refetch && onlineManager.isOnline() &&
        (checked.current?.pages !== pages || checked.current.next !== frame.next)) {
        checked.current = {pages,next:frame.next}
        void refetch({cancelRefetch:false})
      }
      if (Number.isFinite(delay)) timer = setTimeout(check, Math.min(2_147_000_000,delay + 50))
    }
    const stop = focusManager.subscribe(check)
    const reconnect = onlineManager.subscribe(online => {
      if (!online) checked.current = null
      else check()
    })
    check()
    return () => { clearTimeout(timer); stop(); reconnect() }
  }, [enabled, pages, frame, refetch])
  return frame
}

export function useResults(filters: Filters, group: Scope | undefined, enabled: boolean) {
  const body = useMemo(() => searchBody(filters, group), [filters, group])
  const cache = useQueryClient()
  const visible = useRef<InfiniteData<StampedPage> | undefined>(undefined)
  const initial = useMemo(() => initialSearch(cache, body), [cache, body])
  const result = useInfiniteQuery({
    ...initial, queryKey: discoveryKey(body), enabled, staleTime: freshness,
    // A map session may traverse dozens of distinct grids. Keep inactive
    // frames only while their first page is still useful for a quick return.
    ...(body.bounds ? { gcTime: freshness } : {}),
    placeholderData: enabled && !group && body.bounds
      ? (previous, query) => onlineManager.isOnline() && focusManager.isFocused() && query?.state.status === 'success'
        ? panPreview(body, query.queryKey, previous, query.state.isInvalidated, Date.now(), visible.current)
        : undefined
      : undefined,
    initialPageParam: null as PageKey | null,
    queryFn: async ({ pageParam, signal }): Promise<StampedPage> => {
      const requested = Date.now()
      const page = await read<SearchPage>('tasks.search',
        pageParam ? { ...body, ...pageParam, map: false } : body, signal)
      const stamped = { ...page, requested }
      if (!pageParam && !signal.aborted) reconcileFrames(cache, body, stamped)
      return stamped
    },
    getNextPageParam: (page, pages) => {
      if (!page.next || pages.slice(0, -1).some(p => p.next?.id === page.next?.id)) return
      return { asOf: pages[0].asOf, cursor: page.next }
    },
  })
  const { data, isPlaceholderData, refetch } = result
  useEffect(() => {
    if (!enabled || !data || result.isError) visible.current = undefined
    else if (!isPlaceholderData) visible.current = data
    return focusManager.subscribe(focused => { if (!focused) visible.current = undefined })
  }, [enabled, data, isPlaceholderData, result.isError])
  const frame = useOpenFrame(data?.pages, enabled, isPlaceholderData ? undefined : refetch)
  const pending = result.isPending || isPlaceholderData
  const first = isPlaceholderData ? undefined : frame.first
  const items = isPlaceholderData ? [] : frame.items
  const pins = frame.first?.pins
  return { result, body, first, items, pins, pending }
}

export function useSelected(id: string | null, base: SearchBody, enabled: boolean) {
  const body = useMemo(() => id ? { ...base, ids: [id], map: false, limit: 1 } : {}, [base, id])
  const result = useRead<SearchPage>('tasks.search', body, !!id && enabled, freshness)
  const pages = useMemo(() => result.data ? [{...result.data,requested:result.dataUpdatedAt}] : undefined,
    [result.data, result.dataUpdatedAt])
  const frame = useOpenFrame(pages, !!id && enabled, result.refetch)
  return { job:frame.items[0], isError:result.isError, isFetching:result.isFetching, refetch:result.refetch }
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
