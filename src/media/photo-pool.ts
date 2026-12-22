type Entry = { controller: AbortController; readers: number; file: Promise<string>; uri?: string }

/** A preview and its enlarged view can share one temporary file while both
 * are visible. A released preview never keeps an offline copy or a token. */
export function photoPool(
  load: (id: string, signal: AbortSignal) => Promise<string>,
  dispose: (uri: string) => void,
) {
  const live = new Map<string,Entry>()
  const waiting = new Set<() => void>()
  let running = 0
  async function read(id:string, signal:AbortSignal) {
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
      return await load(id,signal)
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
  const drop = (key: string, entry: Entry) => {
    if (live.get(key) !== entry) return
    live.delete(key)
    entry.controller.abort()
    void entry.file.then(dispose, () => {})
  }
  return {
    // Only a current user's own avatar may be drawn synchronously by another
    // tab. Neither the URI nor its lease survives clear() or the last reader.
    portrait(id: string, owner: string) {
      return live.get(owner+':'+id)?.uri
    },
    open(id: string, owner?: string) {
      const key = (owner ?? '')+':'+id
      let active = live.get(key)
      if (!active) {
        const controller = new AbortController()
        const file = read(id, controller.signal)
        const created:Entry = { controller, readers:0, file }
        active = created
        live.set(key, created)
        // If the transfer failed a fresh mount can try again.
        void file.then(uri => {
          if (owner && !controller.signal.aborted) created.uri = uri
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
          if (--entry.readers === 0) drop(key,entry)
        },
      }
    },
    clear() {
      for (const [id,item] of live) drop(id,item)
    },
  }
}
