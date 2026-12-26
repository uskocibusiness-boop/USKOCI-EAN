import { useEffect } from 'react'
import { AppState, Platform } from 'react-native'
import { useIsFocused, useLocalSearchParams, usePathname } from 'expo-router'
import { randomUUID } from 'expo-crypto'
import { useQueryClient, type QueryClient } from '@tanstack/react-query'

// One navigation per account cache, with no event ID or callback in the URL.
// Issuing a push is not a receipt. Only the destination's ready content can confirm it.
type Handoff = { wake?:()=>void; key:string; path:string; params:string[]; confirm:(claim:()=>boolean)=>Promise<void> }
type WindowState = { covered:boolean; item?:Handoff }
const windows = new WeakMap<QueryClient,WindowState>()

// Android can lose window focus while the destination is still loading.
// Follow the signed-in navigator, including gaps between ready screens.
export function watchArrivalWindow(cache:QueryClient) {
  const state:WindowState={covered:false}
  windows.set(cache,state)
  const cover=(covered:boolean)=>{
    state.covered=covered
    state.item?.wake?.()
  }
  const blur=Platform.OS==='android' ? AppState.addEventListener('blur',()=>cover(true)) : null
  const focus=Platform.OS==='android' ? AppState.addEventListener('focus',()=>cover(false)) : null
  return ()=>{
    blur?.remove()
    focus?.remove()
    if (windows.get(cache)===state) windows.delete(cache)
  }
}

export function onArrival(cache:QueryClient,route:string,confirm:Handoff['confirm']) {
  const state=windows.get(cache)
  if (!state) return route
  const [path,query] = route.split('?')
  const key = randomUUID()
  state.item={key,path,params:query?.split('&')??[],confirm}
  return route + (query ? '&' : '?') + 'arrival=' + key
}

export function Arrival() {
  const cache = useQueryClient()
  const focused = useIsFocused()
  const path = usePathname()
  const params = useLocalSearchParams()
  const window=windows.get(cache)
  const item=window?.item
  const matches = item && item.key===params.arrival && path===item.path && item.params.every(pair=>{
    const [name,value]=pair.split('=')
    return params[name]===value
  })
  useEffect(()=>{
    if (!focused || !matches || !window || !item) return
    // The route can remain focused while the app goes into the background.
    // Recheck on the next visible frame and retire any earlier session check.
    let generation=0
    let frame:number|undefined
    const schedule=()=>{
      const pass=++generation
      if (frame!==undefined) cancelAnimationFrame(frame)
      frame=undefined
      const current=()=>!window.covered && pass===generation && windows.get(cache)===window &&
        window.item===item && AppState.currentState==='active'
      if (!current()) return
      frame=requestAnimationFrame(()=>{
        frame=undefined
        if (current()) void item.confirm(()=>{
          if (!current()) return false
          delete window.item
          return true
        }).catch(()=>{})
      })
    }
    const state=AppState.addEventListener('change',schedule)
    item.wake=schedule
    schedule()
    return ()=>{
      ++generation
      state.remove()
      if (item.wake===schedule) delete item.wake
      if (frame!==undefined) cancelAnimationFrame(frame)
    }
  },[cache,focused,matches,item,window])
  return null
}
