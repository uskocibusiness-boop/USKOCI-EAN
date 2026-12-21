import { useEffect, useMemo, useRef, useState } from 'react'
import { randomUUID } from 'expo-crypto'
import { AppState } from 'react-native'
import { useIsFocused } from 'expo-router'
import { invoke } from '@/data/edge'
import { mayCheck, photoState, reviewSelection, type Check, type Checks, type DraftPhoto, type PhotoResult } from './photo-decisions'

const empty: DraftPhoto[] = []
export function usePhotoCheck(ids: string[], existing: DraftPhoto[] = empty, describe = false, visible = true) {
  const allowedIds = useRef(ids)
  const focused = useIsFocused() && visible
  const enabled = useRef(false)
  const epoch = useRef(0)
  const [busy, working] = useState(false)
  const [failure, failed] = useState(false)
  const [local, remember] = useState<Checks>({})
  const running = useRef(false)
  const recorded = useMemo(() => Object.fromEntries(
    existing.map(row => [row.mediaId,photoState(row,Date.now())]),
  ),[existing])
  const known: Checks = {}
  for (const id of ids) {
    const saved = recorded[id]
    const recent = local[id]
    if (saved && ['ALLOW','BLOCK','REVIEW'].includes(saved.result.state)) known[id] = saved
    else if (recent || saved) known[id] = recent ?? saved
  }
  useEffect(() => {
    allowedIds.current = ids
  },[ids])
  useEffect(() => {
    enabled.current = focused && AppState.currentState === 'active'
    const stop = () => { enabled.current = false;epoch.current++ }
    const observer = AppState.addEventListener('change',s => {
      if (s !== 'active') stop()
      else enabled.current = focused
    })
    return () => { observer.remove();stop() }
  },[focused])
  async function check(chosen: string[], consent: boolean) {
    if (running.current || !enabled.current || chosen.some(id=>!ids.includes(id)) || !mayCheck(chosen,known,consent)) return
    const at = epoch.current
    const active = () => enabled.current && epoch.current === at &&
      chosen.every(id => allowedIds.current.includes(id))
    running.current = true
    working(true)
    failed(false)
    try {
      const result = await reviewSelection(chosen,known,{
        active,
        check: id => invoke<PhotoResult>('photo-review',{
          op:'review',mediaId:id,requestId:randomUUID(),confirm:consent,describe,
        }),
        status: async targets => (await invoke<{items:PhotoResult[]}>('photo-review',{
          op:'statuses',mediaIds:targets,
        })).items,
      },(row: Check) => remember(current => ({...current,[row.result.mediaId]:row})))
      if (active()) return result
    } catch { if (active()) failed(true) }
    finally {
      running.current = false
      working(false)
    }
  }
  return { known,busy,failure,check,reset:()=>failed(false) }
}

export type PhotoCheck = ReturnType<typeof usePhotoCheck>
