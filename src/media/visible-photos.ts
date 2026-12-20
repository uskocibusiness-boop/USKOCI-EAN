import { useSyncExternalStore } from 'react'
import { AppState } from 'react-native'
import { backend } from '@/data/client'
import { clearLocal, loadPrivateFile } from './client'
import { photoPool } from './photo-pool'

export const visiblePhotos = photoPool((id,signal) => loadPrivateFile(id,false,signal),clearLocal)

const listeners = new Set<() => void>()
let revision = 0
let state = { active: AppState.currentState === 'active', revision }
let stop: (() => void) | undefined

function change(active: boolean) {
  visiblePhotos.clear()
  state = { active, revision: ++revision }
  for (const redraw of listeners) redraw()
}

// A single session boundary for every visible avatar and thumbnail. A
// different login always starts a new generation, even for the same account.
function subscribe(redraw: () => void) {
  listeners.add(redraw)
  if (listeners.size === 1) {
    const observer = AppState.addEventListener('change', next => {
      if ((next === 'active') !== state.active) change(next === 'active')
    })
    const { data } = backend().auth.onAuthStateChange((event,session) => {
      if (event === 'SIGNED_IN' || event === 'SIGNED_OUT') {
        change(!!session && AppState.currentState === 'active')
      }
    })
    if (state.active !== (AppState.currentState === 'active')) change(AppState.currentState === 'active')
    stop = () => { observer.remove();data.subscription.unsubscribe() }
  }
  return () => {
    listeners.delete(redraw)
    if (!listeners.size) {
      stop?.()
      stop = undefined
      change(AppState.currentState === 'active')
    }
  }
}

export function usePhotoVisibility() {
  return useSyncExternalStore(subscribe, () => state)
}
