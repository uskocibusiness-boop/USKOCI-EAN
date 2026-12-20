import type { Phase } from './session.ts'

type StateSource = {
  currentState?: string | null
  addEventListener(event: 'change', callback: (state: string) => void): { remove(): void }
}

// iOS briefly becomes inactive while showing its permission dialogs.
// Leaving the app is a cancellation even when a prompt is still pending.
export function shouldCancel(state: string, phase: Phase | undefined, ios: boolean) {
  if (state === 'active') return false
  if (phase === 'permission' || phase === 'speechPermission') return ios && state !== 'inactive'
  return true
}

// A permission callback can arrive just before didBecomeActive. Never start
// the next prompt or capture until the app is actually active again.
export function waitForForeground(source: StateSource, signal: AbortSignal, ios: boolean) {
  if (signal.aborted) return Promise.resolve(false)
  if (!ios || source.currentState !== 'inactive') return Promise.resolve(source.currentState === 'active')
  return new Promise<boolean>(resolve => {
    const cancel = () => finish(false)
    const timer = setTimeout(cancel,2000)
    const subscription = source.addEventListener('change',state => {
      if (state !== 'inactive') finish(state === 'active')
    })
    signal.addEventListener('abort',cancel,{ once: true })
    function finish(active: boolean) {
      clearTimeout(timer)
      signal.removeEventListener('abort',cancel)
      subscription.remove()
      resolve(active)
    }
  })
}
