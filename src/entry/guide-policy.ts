type LocalStore = {
  getItem: (key: string) => Promise<string | null>
  setItem: (key: string, value: string) => Promise<void>
}

/** Keep only a launch decision and per-device flags. A late result from the
 * initial URL probe must never undo a link that arrived during sign-in. */
export function createGuidePolicy(storage: LocalStore) {
  let launch: 'pending' | 'direct' | 'external' = 'pending'
  const offers = new Map<string,boolean>()
  const listeners = new Set<() => void>()
  const publish = () => { for (const listener of listeners) listener() }

  return {
    subscribe(listener: () => void) {
      listeners.add(listener)
      return () => { listeners.delete(listener) }
    },
    origin(direct: boolean) {
      if (launch === 'external' || (direct && launch === 'direct')) return
      launch = direct ? 'direct' : 'external'
      publish()
    },
    offered(key: string | null) {
      return launch === 'direct' && key !== null && offers.get(key) === true
    },
    async check(key: string) {
      if (launch === 'external' || offers.has(key)) return
      let first: boolean
      try { first = await storage.getItem(key) === null }
      catch { return }
      // A user may already have opened and dismissed the guide via Settings.
      if (offers.has(key)) return
      offers.set(key,first)
      publish()
    },
    async dismiss(key: string) {
      offers.set(key,false)
      publish()
      try { await storage.setItem(key,'1') }
      catch { /* Keep the invitation hidden for this run even if storage is unavailable. */ }
    },
  }
}
