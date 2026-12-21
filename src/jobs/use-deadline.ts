import { useEffect, useReducer } from 'react'
import { AppState } from 'react-native'
import { deadlineMillis } from './deadline.ts'

// One wake-up for the visible detail, including its open sheet. Recheck
// after suspension or a long delay. No polling and no change to server state.
export function useDeadline(until:string|null|undefined,visible:boolean) {
  const [,redraw]=useReducer((n:number)=>n+1,0)
  const limit=deadlineMillis(until)
  const expired=limit<=Date.now()
  useEffect(()=>{
    if (!visible || expired || !Number.isFinite(limit)) return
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
  },[limit,visible,expired])
  return expired
}
