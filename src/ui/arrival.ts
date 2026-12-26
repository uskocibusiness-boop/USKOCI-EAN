import { useEffect } from 'react'
import { AppState, Platform } from 'react-native'
import { useIsFocused, useLocalSearchParams, usePathname } from 'expo-router'
import { randomUUID } from 'expo-crypto'
import { useQueryClient, type QueryClient } from '@tanstack/react-query'

// One navigation per account cache, with no event ID or callback in the URL.
// Issuing a push is not a receipt. Only the destination's ready content can confirm it.
type Handoff = { key:string; path:string; params:string[]; confirm:(claim:()=>boolean)=>Promise<void> }
const expected = new WeakMap<QueryClient,Handoff>()

export function onArrival(cache:QueryClient,route:string,confirm:Handoff['confirm']) {
  const [path,query] = route.split('?')
  const key = randomUUID()
  expected.set(cache,{key,path,params:query?.split('&')??[],confirm})
  return route + (query ? '&' : '?') + 'arrival=' + key
}

export function Arrival() {
  const cache = useQueryClient()
  const focused = useIsFocused()
  const path = usePathname()
  const params = useLocalSearchParams()
  const item = expected.get(cache)
  const matches = item && item.key===params.arrival && path===item.path && item.params.every(pair=>{
    const [name,value]=pair.split('=')
    return params[name]===value
  })
  useEffect(()=>{
    if (!focused || !matches || !item) return
    // The route can remain focused while the app goes into the background.
    // Recheck on the next visible frame and retire any earlier session check.
    // On Android the notification shade can cover an otherwise active route.
    let uncovered=true
    let generation=0
    let frame:number|undefined
    const schedule=()=>{
      const pass=++generation
      if (frame!==undefined) cancelAnimationFrame(frame)
      frame=undefined
      const current=()=>uncovered && pass===generation && expected.get(cache)===item && AppState.currentState==='active'
      if (!current()) return
      frame=requestAnimationFrame(()=>{
        frame=undefined
        if (current()) void item.confirm(()=>{
          if (!current()) return false
          expected.delete(cache)
          return true
        }).catch(()=>{})
      })
    }
    const state=AppState.addEventListener('change',schedule)
    const blur=Platform.OS==='android' ? AppState.addEventListener('blur',()=>{uncovered=false;schedule()}) : null
    const focus=Platform.OS==='android' ? AppState.addEventListener('focus',()=>{uncovered=true;schedule()}) : null
    schedule()
    return ()=>{
      ++generation
      state.remove()
      blur?.remove()
      focus?.remove()
      if (frame!==undefined) cancelAnimationFrame(frame)
    }
  },[cache,focused,matches,item])
  return null
}
