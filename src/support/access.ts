import { useEffect, useState } from 'react'
import { AppState } from 'react-native'
import { useNetInfo } from '@react-native-community/netinfo'
import { useIsFocused } from 'expo-router'
import { commit, Failure, read } from '@/data/rpc'
import type { Detail } from './model'

export function useAccessState() {
  const focused = useIsFocused()
  const { isConnected } = useNetInfo()
  const [active,setActive] = useState(AppState.currentState === 'active')
  useEffect(() => {
    const subscription = AppState.addEventListener('change', value => setActive(value === 'active'))
    return () => subscription.remove()
  },[])
  // The local test API also works on a LAN without internet connectivity.
  const offline = isConnected === false
  return { focused, offline, enabled: focused && active && !offline }
}

// The server checks grants and case versions on each operation. This timer
// only removes already-rendered staff content while waiting for a refresh.
export function useExpired(until: string | null | undefined) {
  const [tick,refresh] = useState(0)
  const limit = until ? Date.parse(until) : undefined
  useEffect(() => {
    if (limit == null || !Number.isFinite(limit) || limit <= Date.now()) return
    const alarm = setTimeout(() => refresh(value => value + 1),Math.min(2_000_000_000,limit - Date.now() + 5))
    return () => clearTimeout(alarm)
  },[limit,tick])
  return limit != null && (!Number.isFinite(limit) || limit <= Date.now())
}

// A receipt does not include a grant or a body. Staff can only read a version
// observed from this exact session. Invalidation races are retried once.
export async function casePage(caseId: string, beforeVersion: number | undefined, signal: AbortSignal) {
  for (let round = 0; ; round++) {
    if (signal.aborted) throw new Failure('UNAVAILABLE')
    const { id, version } = await commit('support.view',{ caseId })
    if (signal.aborted || id !== caseId || !version) throw new Failure('UNAVAILABLE')
    try {
      return await read<Detail>('support.get',{ caseId, version, beforeVersion },signal)
    } catch (cause) {
      if (round || !(cause instanceof Failure) || cause.code !== 'STALE') throw cause
    }
  }
}
