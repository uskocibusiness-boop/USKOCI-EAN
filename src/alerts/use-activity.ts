import { createContext, useMemo } from 'react'
import { useRead } from '@/data/requests'
import { useWakeAt } from '@/jobs/use-deadline'
import { messageCounts, waitingForMe, type Activity } from './activity'

// One query per session, shared with the bell. Cards subscribe only to
// the map supplied by their list, not to a query or a timer of their own.
export const ThreadCounts=createContext<ReadonlyMap<string,number>>(new Map())
export function useActivity(enabled:boolean) {
  const result=useRead<Activity>('alerts.unread',{navigation:true},enabled,60_000)
  const data=result.isError ? undefined : result.data
  const counts=useMemo(()=>messageCounts(data),[data])
  const {decisions,next}=waitingForMe(data)
  useWakeAt(next,enabled)
  return {...counts,decisions}
}
