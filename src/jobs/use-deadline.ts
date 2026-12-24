import { useEffect, useReducer } from 'react'
import { AppState } from 'react-native'
import { deadlineMillis } from './deadline.ts'

// One wake-up for the visible detail, including its open sheet. Recheck
// after suspension or a long delay. No polling and no change to server state.
export function useDeadline(until:string|null|undefined,visible:boolean) {
  const limit=deadlineMillis(until)
  const expired=limit<=Date.now()
  useWakeAt(limit,visible && !expired)
  return expired
}

// Home has one short rail, not a watcher per card. Preserve the other
// sections: an owner's closed job can still have an active agreement.
export function useOpenSuggestions<T extends {closesAt:string|null}>(items:readonly T[]|undefined,visible:boolean) {
  const now=Date.now()
  let next=Infinity
  const visibleItems=(items??[]).filter(item=>{
    const end=deadlineMillis(item.closesAt)
    if (end<=now) return false
    next=Math.min(next,end)
    return true
  })
  useWakeAt(next,visible)
  return visibleItems
}

export function useWakeAt(limit:number,visible:boolean) {
  const [,redraw]=useReducer((n:number)=>n+1,0)
  useEffect(()=>{
    if (!visible || !Number.isFinite(limit)) return
    let timer:ReturnType<typeof setTimeout>|undefined
    const check=()=>{
      clearTimeout(timer)
      const remaining=limit-Date.now()
      if (remaining<=0) redraw()
      else timer=setTimeout(check,Math.min(remaining,2_147_000_000))
    }
    const app=AppState.addEventListener('change',state=>{
      if (state==='active') check()
      else clearTimeout(timer)
    })
    check()
    return ()=>{clearTimeout(timer);app.remove()}
  },[limit,visible])
}
