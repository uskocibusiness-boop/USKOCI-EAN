import { useEffect, useSyncExternalStore } from 'react'
import { AppState } from 'react-native'
import { backend } from '@/data/client'
import { clearLocal, loadPrivateFile } from './client'
import { photoPool } from './photo-pool'
import type { ImageRef } from 'expo-image-manipulator'
import { loadPortrait, clearPortraitFiles } from './portrait'

export const visiblePhotos = photoPool<string | ImageRef>(
  (id,signal,viewer,own) => viewer ? loadPortrait(id,viewer,signal,!!own) : loadPrivateFile(id,false,signal),
  asset => {
    if (typeof asset === 'string') clearLocal(asset)
    else asset.release()
  },
  asset => typeof asset === 'string' ? 0 : asset.width * asset.height * 4,
)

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
    const pressure = AppState.addEventListener('memoryWarning', () => visiblePhotos.releaseIdle())
    const observer = AppState.addEventListener('change', next => {
      if ((next === 'active') !== state.active) change(next === 'active')
    })
    const { data } = backend().auth.onAuthStateChange((event,session) => {
      if (event === 'SIGNED_IN' || event === 'SIGNED_OUT') {
        if (event === 'SIGNED_OUT') clearPortraitFiles()
        change(!!session && AppState.currentState === 'active')
      }
    })
    if (state.active !== (AppState.currentState === 'active')) change(AppState.currentState === 'active')
    stop = () => { observer.remove();pressure.remove();data.subscription.unsubscribe() }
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

// A route without a photograph between two screens is not a logout.
// Keep the single app/auth observer alive through those gaps.
export function usePortraitSession(viewer?: string, avatar?: string | null) {
  useEffect(() => {
    if (viewer) return subscribe(() => {})
  },[viewer])
  useEffect(() => {
    if (viewer && avatar) return () => visiblePhotos.forget(avatar,viewer)
  },[viewer,avatar])
}

export function resetPrivatePhotos() {
  clearPortraitFiles()
  change(state.active)
}

export function usePhotoVisibility() {
  return useSyncExternalStore(subscribe, () => state)
}
