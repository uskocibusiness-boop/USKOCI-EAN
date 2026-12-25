type Entry<T> = { controller: AbortController; readers: number; file: Promise<T>; ready?: T; transfer: { started: boolean } }

/** All downloads share three slots. Only a portrait requested by a specific
 * viewer can outlive its last reader, and only within the active session. */
export function photoPool<T = string>(
  load: (id: string, signal: AbortSignal, viewer?: string, own?: boolean) => Promise<T>,
  dispose: (file: T) => void,
  size: (file: T) => number = () => 0,
) {
  const live = new Map<string,Entry<T>>()
  const idle = new Map<string,Entry<T>>()
  const waiting = new Set<() => void>()
  let running = 0
  async function read(id:string, signal:AbortSignal, transfer:{started:boolean}, viewer?:string, own?:boolean) {
    if (running < 3) running++
    else await new Promise<void>((resolve,reject) => {
      const start = () => {
        signal.removeEventListener('abort',cancel)
        resolve()
      }
      const cancel = () => {
        waiting.delete(start)
        reject(Error('CANCELLED'))
      }
      waiting.add(start)
      signal.addEventListener('abort',cancel,{once:true})
    })
    try {
      // A queued reader may close between receiving a slot and resuming.
      if (signal.aborted) throw Error('CANCELLED')
      transfer.started = true
      return await load(id,signal,viewer,own)
    } finally {
      // Keep the slot occupied until the actual transfer settles, even on
      // logout. Hand it directly to the oldest remaining reader.
      const next = waiting.values().next().value
      if (next) {
        waiting.delete(next)
        next()
      } else running--
    }
  }
  const drop = (key: string, entry: Entry<T>) => {
    if (live.get(key) !== entry) return
    idle.delete(key)
    live.delete(key)
    entry.controller.abort()
    // Retire the key now, but a native view can still be painting this
    // ImageRef. Its last reader will release it after that view unmounts.
    if (entry.ready === undefined || !entry.readers) void entry.file.then(dispose, () => {})
  }
  const trim = (all = false) => {
    let bytes = 0
    for (const item of idle.values()) if (item.ready) bytes += size(item.ready)
    // Includes unfinished transfers handed off between two routes. Do not
    // keep an unbounded queue when someone scrolls through a long list.
    for (const [key, item] of idle) {
      if (!all && idle.size <= 20 && bytes <= 6 * 1024 * 1024) break
      if (item.ready) bytes -= size(item.ready)
      drop(key,item)
    }
  }
  return {
    portrait(id: string, viewer: string) {
      return live.get(viewer+':'+id)?.ready
    },
    open(id: string, viewer?: string, own?: boolean) {
      const key = (viewer ?? '')+':'+id
      idle.delete(key)
      let active = live.get(key)
      if (!active) {
        const controller = new AbortController()
        const transfer = { started:false }
        const file = read(id,controller.signal,transfer,viewer,own)
        const created: Entry<T> = { controller, readers:0, file, transfer }
        active = created
        live.set(key, created)
        void file.then(value => {
          if (viewer && !controller.signal.aborted) {
            created.ready = value
            if (!created.readers) trim()
          }
        }, () => drop(key,created))
      }
      const entry = active
      entry.readers++
      let released = false
      return {
        file: entry.file,
        valid: () => !released && !entry.controller.signal.aborted,
        close() {
          if (released) return
          released = true
          if (--entry.readers) return
          if (live.get(key) !== entry) {
            if (entry.ready !== undefined) dispose(entry.ready)
            return
          }
          if (!viewer || !entry.transfer.started) return drop(key,entry)
          idle.set(key,entry)
          trim()
        },
      }
    },
    forget(id: string, viewer: string, expected?: T) {
      const key = viewer+':'+id
      const item = live.get(key)
      if (item && (expected === undefined || item.ready === expected)) drop(key,item)
    },
    releaseIdle() { trim(true) },
    clear() {
      for (const [id,item] of live) drop(id,item)
    },
  }
}
