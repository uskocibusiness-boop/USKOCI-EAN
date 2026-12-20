import { useEffect, useMemo, useState } from 'react'
import { useInfiniteQuery } from '@tanstack/react-query'
import { useIsFocused } from 'expo-router'
import { read, type Params } from './rpc'

export function useTerm(text: string, interval = 280) {
  const value = text.trim()
  const [settled, update] = useState(value)
  useEffect(() => {
    if (!value) { update(''); return }
    const timer = setTimeout(() => update(value),interval)
    return () => clearTimeout(timer)
  },[value,interval])
  return value ? settled : ''
}

// A cursor follows the last row, so intervening arrivals cannot shift pages.
// A foreground refetch only reuses pages belonging to this exact filter.
export function usePages<T extends {id:string}>(op: string, body: Params, cursor: (last:T) => Params,
  options: { enabled?:boolean; size?:number; staleTime?:number } = {}) {
  const visible = useIsFocused()
  const query = useInfiniteQuery({
    queryKey: [op,body,'pages'],
    initialPageParam: {} as Params,
    queryFn: ({pageParam,signal}) => read<T[]>(op,{...body,...pageParam},signal),
    enabled: visible && (options.enabled ?? true),
    getNextPageParam: (results) => results.length === (options.size ?? 25) ? cursor(results[results.length-1]) : undefined,
    staleTime: options.staleTime ?? 30_000,
  })
  const items = useMemo(() => {
    const seen = new Set<string>()
    return query.data?.pages.flatMap(page => page.filter(item => {
      if (seen.has(item.id)) return false
      seen.add(item.id)
      return true
    })) ?? []
  },[query.data])
  return { ...query, items, more: () => {
    if (visible && query.hasNextPage && !query.isFetching && !query.isError) void query.fetchNextPage()
  } }
}
