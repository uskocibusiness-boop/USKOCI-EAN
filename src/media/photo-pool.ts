type Entry = { controller: AbortController; readers: number; file: Promise<string> }

/** A preview and its enlarged view can share one temporary file while both
 * are visible. A released preview never keeps an offline copy or a token. */
export function photoPool(
  load: (id: string, signal: AbortSignal) => Promise<string>,
  dispose: (uri: string) => void,
) {
  const live = new Map<string,Entry>()
  const drop = (id: string, entry: Entry) => {
    if (live.get(id) !== entry) return
    live.delete(id)
    entry.controller.abort()
    void entry.file.then(dispose, () => {})
  }
  return {
    open(id: string) {
      let active = live.get(id)
      if (!active) {
        const controller = new AbortController()
        const file = load(id, controller.signal)
        const created = { controller, readers:0, file }
        active = created
        live.set(id, created)
        // If the transfer failed a fresh mount can try again.
        void file.catch(() => drop(id,created))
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
          if (--entry.readers === 0) drop(id,entry)
        },
      }
    },
    clear() {
      for (const [id,item] of live) drop(id,item)
    },
  }
}
