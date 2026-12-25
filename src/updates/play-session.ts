type Phase = 'unavailable' | 'available' | 'downloading' | 'downloaded' | 'cancelled' | 'failed'
export type PlayStatus = { state: Phase; versionCode: number; homeOnly?:boolean }
export type PlayUpdates = {
  check(): Promise<PlayStatus>
  start(): Promise<PlayStatus>
  startHome?(): Promise<PlayStatus>
  leaveHome?(): void
  leaveScreen?(): void
  complete(): Promise<PlayStatus>
  addListener(event: 'onState', callback: (result: PlayStatus) => void): {remove():void}
}

type Snapshot = PlayStatus & { busy: boolean; later: boolean }
const initial: Snapshot = {state:'unavailable',versionCode:0,busy:false,later:false}

// One device-wide subscription. Switching tabs or accounts must not reopen
// the Play dialog. Only a tap can request a download or restart.
export function playSession(play: PlayUpdates | null, now = Date.now) {
  let value = initial
  let lastCheck = -Infinity
  let pending = false
  let choosing = false
  let checkAfterChoice = false
  let generation = 0
  let skip = 0
  const listeners = new Set<() => void>()
  let subscription: {remove():void} | undefined

  const publish = (next: Snapshot) => {
    value = next
    for (const changed of listeners) changed()
  }
  function receive(result: PlayStatus) {
    const {state,versionCode} = result
    if (state === 'unavailable' || !Number.isSafeInteger(versionCode) || versionCode <= 0) {
      publish(initial)
      return
    }
    if (state === 'cancelled') skip = versionCode
    publish({...(result.homeOnly?{homeOnly:true}:{}),state:state==='cancelled'?'available':state,versionCode,busy:false,later:skip===versionCode})
  }
  async function request(op:'check'|'start'|'complete',home=false) {
    if (!play || pending) return
    pending = true
    choosing = op==='start' && home && !!play.startHome && !!play.leaveHome
    lastCheck = now()
    const start = generation
    if (op!=='check') skip = 0
    if (value.versionCode) publish({...value,busy:true,later:op==='check' && value.later})
    try {
      const result = choosing && play.startHome ? await play.startHome() : await play[op]()
      // Play can report progress before the user backs out of its full-screen flow.
      const cancelled=choosing && result.state==='cancelled' && value.state==='downloading'
        && value.versionCode===result.versionCode
      if (generation===start || cancelled) receive(result)
    } catch {
      // A Play outage must never block the rest of the app.
      if (generation===start && value.busy)
        publish({...value,busy:false,state:op==='check'?value.state:'failed'})
    } finally {
      pending = false
      choosing = false
      const refresh = checkAfterChoice && value.state==='downloading' && value.homeOnly
      checkAfterChoice = false
      if (refresh) void request('check')
    }
  }
  return {
    current: () => value,
    subscribe(changed:()=>void) {
      if (!play) return () => {}
      listeners.add(changed)
      if (!subscription) {
        try {
          subscription = play.addListener('onState',result=>{
            generation++
            receive(result)
          })
        } catch { /* A missing Play listener still allows explicit checks. */ }
      }
      return () => {
        listeners.delete(changed)
        if (!listeners.size) {
          subscription?.remove()
          subscription = undefined
        }
      }
    },
    check(resumed=false) {
      // Returning from Play may precede the dialog result. Reconcile once,
      // only if the operation actually progressed. Declining stays deferred.
      if (resumed && choosing) { checkAfterChoice=true;return }
      if (resumed && value.state==='downloading' && value.homeOnly) return request('check')
      const elapsed = now()-lastCheck
      if (elapsed >= 0 && elapsed < (value.state==='downloading' ? 10_000 : 30*60_000)) return
      return request('check')
    },
    installing() { return choosing || (value.state==='downloading' && !!value.homeOnly) },
    activate(home=false) {
      if (value.state==='downloaded') return request('complete')
      if (value.state==='available' || value.state==='failed') return request('start',home)
    },
    defer() {
      if (value.busy || !value.versionCode) return
      skip = value.versionCode
      publish({...value,later:true})
    },
  }
}
