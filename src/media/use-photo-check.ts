import { useLayoutEffect, useMemo, useRef, useState } from 'react'
import { randomUUID } from 'expo-crypto'
import { AppState } from 'react-native'
import { useIsFocused } from 'expo-router'
import { invoke } from '@/data/edge'
import { mayCheck, photoState, reviewSelection, type Check, type Checks, type DraftPhoto, type PhotoResult } from './photo-decisions'

const empty: DraftPhoto[] = []
export function usePhotoCheck(ids: string[], existing: DraftPhoto[] = empty, describe = false, visible = true, scope?:object) {
  const allowedIds = useRef(ids)
  const focused = useIsFocused() && visible
  const [foreground,setForeground] = useState<object | undefined>(()=>AppState.currentState==='active'?{}:undefined)
  const activation = focused ? foreground : undefined
  const visit = useMemo(()=>({}),[activation,scope])
  const activeVisit = useRef<object | undefined>(undefined)
  const [checking, working] = useState<string[]>([])
  const [failure, failed] = useState(false)
  const [local, remember] = useState<{scope?:object;rows:Checks}>({rows:{}})
  const running = useRef<symbol | undefined>(undefined)
  const recorded = useMemo(() => Object.fromEntries(
    existing.map(row => [row.mediaId,photoState(row,Date.now())]),
  ),[existing])
  const known: Checks = {}
  for (const id of ids) {
    const saved = recorded[id]
    const recent = local.scope===scope ? local.rows[id] : undefined
    if (saved && ['ALLOW','BLOCK','REVIEW'].includes(saved.result.state)) known[id] = saved
    else if (recent || saved) known[id] = recent ?? saved
  }
  useLayoutEffect(() => {
    allowedIds.current = ids
  },[ids])
  useLayoutEffect(() => {
    activeVisit.current = activation ? visit : undefined
    working(previous=>previous.length ? [] : previous)
    failed(false)
    const stop = () => { activeVisit.current = undefined; running.current = undefined }
    const observer = AppState.addEventListener('change',s => {
      if (s !== 'active') stop()
      // A fast background/foreground pair can be batched into one render.
      setForeground(prior=>s==='active' ? prior ?? {} : undefined)
    })
    return () => { observer.remove();stop() }
  },[visit,activation])
  async function check(chosen: string[], consent: boolean, mayReview?:()=>boolean) {
    if (running.current || activeVisit.current!==visit || chosen.some(id=>!ids.includes(id)) || !mayCheck(chosen,known,consent)) return
    const token = Symbol()
    const active = () => running.current===token && activeVisit.current===visit &&
      chosen.every(id => allowedIds.current.includes(id))
    running.current = token
    working(chosen)
    failed(false)
    try {
      const result = await reviewSelection(chosen,known,{
        active,mayReview,
        check: id => invoke<PhotoResult>('photo-review',{
          op:'review',mediaId:id,requestId:randomUUID(),confirm:consent,describe,
        }),
        status: async targets => (await invoke<{items:PhotoResult[]}>('photo-review',{
          op:'statuses',mediaIds:targets,
        })).items,
      },(row: Check) => remember(prior => ({
        scope,rows:{...(prior.scope===scope ? prior.rows : {}),[row.result.mediaId]:row},
      })),()=>{ if (active()) failed(true) })
      if (active()) return result
    } catch { if (active()) failed(true) }
    finally {
      if (running.current===token) {
        running.current = undefined
        working([])
      }
    }
  }
  return { known,busy:!!checking.length,checking,activation,failure,check,reset:()=>failed(false) }
}

export type PhotoCheck = ReturnType<typeof usePhotoCheck>
