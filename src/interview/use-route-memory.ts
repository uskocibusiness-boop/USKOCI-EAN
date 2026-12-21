import { useEffect, useMemo, useState } from 'react'
import { useAccount } from '@/auth/account'
import { interviewJournal } from './journal'
import type { Draft } from './models'
import type { PointProgress } from './point-flow'
import { pendingRoute, restoreRoute } from './route-memory'

type Memory = {
  book:ReturnType<typeof interviewJournal>
  id:string
  version:number
  flow?:PointProgress
  error?:'read'|'write'
}

/** Opening a route never issues another draft read or a map lookup. Hydrate
 * before offering the next stop so the saved first stop is not proposed again. */
export function useRouteMemory(draft:Draft) {
  const {account:{userId}}=useAccount()
  const book=useMemo(()=>interviewJournal(userId,'NEED'),[userId])
  const {id,version}=draft
  const [memory,set]=useState<Memory>()
  const current=memory?.book===book && memory.id===id && memory.version===version ? memory : undefined
  const partial=(draft.facts.locations?.length ?? 0)>1 && !draft.points.length
  const waiting=partial && !current
  useEffect(()=>{
    if (!waiting) return
    let live=true
    const valid=()=>live && book.valid(id)
    void book.route(id).then(async route=>{
      if (!valid()) return
      const flow=restoreRoute(draft,route)
      let error:Memory['error']
      if (route && (!flow || version!==route.version)) {
        const rebased=flow && pendingRoute(draft,flow)
        if (rebased) rebased.until=Math.min(route.until,rebased.until)
        if (!await book.saveRoute(id,version,rebased).catch(()=>false) && flow) error='write'
      }
      if (valid()) set({book,id,version,flow,error})
    }).catch(()=>{ if (valid()) set({book,id,version,error:'read'}) })
    return ()=>{live=false}
  },[waiting,book,id,version,draft])

  useEffect(()=>{
    if (draft.points.length && memory?.book===book && memory.id===id && memory.version<version) {
      set(undefined)
      if ((memory.flow?.points.length ?? 0)>1) void book.saveRoute(id,version).catch(()=>{})
    }
  },[draft.points.length,book,id,version,memory])

  const edit=(flow:PointProgress,picked=false)=>{
    if (waiting || !book.valid(id)) return
    set({book,id,version,flow,error:current?.error})
    if (!picked || !partial || !flow.points.includes(null)) return
    // Queue the write at confirmation, not when the screen eventually unmounts.
    void book.saveRoute(id,version,pendingRoute(draft,flow)).catch(()=>false).then(ok=>{
      if (book.valid(id)) set(prev=>prev?.book===book && prev.id===id && prev.version===version ?
        {...prev,error:ok ? undefined : 'write'} : prev)
    })
  }
  return {editing:current?.flow,edit,waiting,error:current?.error}
}
