type Store = {
  getItem(key: string): Promise<string | null>
  setItem(key: string, value: string): Promise<void>
  removeItem(key: string): Promise<void>
  withDraftHeaders?<T>(work: () => Promise<T>): Promise<T>
}

type Header = { slot: 0 | 1; count: number }

// Keep each native value comfortably below 2 KiB, even for multi-byte names.
// Commit the pointer after all parts, so an interrupted refresh retains the old session.
export function chunkedStorage(store: Store, replaceSinglePart?: (key: string) => boolean): Store {
  const head = async (key: string): Promise<Header | null> => {
    const raw = await store.getItem(key)
    if (!raw) return null
    const [slot, count] = raw.split('.').map(Number)
    if ((slot !== 0 && slot !== 1) || !Number.isInteger(count) || count < 1 || count > 256) {
      throw new Error('STORAGE_UNREADABLE')
    }
    return { slot, count }
  }
  const part = (key: string, slot: number, n: number) => `${key}.${slot}.${n}`
  // The journal serializes a read/compare/write. Within that operation only,
  // reuse a draft's slot and part count for the next write. Never cache values.
  let headers: Map<string, Header | null> | undefined
  const previous = async (key: string) => {
    const h = headers?.get(key)
    headers?.delete(key)
    return h === undefined ? head(key) : h
  }
  const clear = (key: string, h: Header) => Promise.all(Array.from({ length: h.count },
    (_, i) => store.removeItem(part(key, h.slot, i))))
  let tail = Promise.resolve()
  let reading: {
    key: string; result: Promise<string | null>
    scope?: Map<string, Header | null>; start?: Promise<void>
  } | undefined
  function serialize<T>(work: () => Promise<T>) {
    reading = undefined
    const result = tail.then(work)
    tail = result.then(() => undefined, () => undefined)
    return result
  }
  return {
    async withDraftHeaders(work) {
      const current = new Map<string, Header | null>()
      headers = current
      try { return await work() }
      finally { if (headers === current) headers = undefined }
    },
    getItem(key) {
      const current = headers && replaceSinglePart?.(key) ? headers : undefined
      if (reading?.key === key && reading.scope === current) return reading.result
      // Only two independent draft reads (index and last) in the same
      // journal operation can overlap. Writes still wait for both to settle.
      const pair = current && reading?.scope === current ? reading.start : undefined
      const result = (pair ?? tail).then(async () => {
        current?.delete(key)
        const h = await head(key)
        if (!h) { current?.set(key, null); return null }
        const values = await Promise.all(Array.from({ length: h.count }, (_, i) =>
          store.getItem(part(key, h.slot, i))))
        if (values.some(value => value === null)) throw new Error('STORAGE_UNREADABLE')
        current?.set(key, h)
        return values.join('')
      })
      // Only join the same outstanding read. A mutation starts a new
      // revision, and a completed or failed read never becomes a cache.
      reading = { key, result, scope: current, start: current && !pair ? tail : undefined }
      const release = () => { if (reading?.result === result) reading = undefined }
      const done = result.then(release, release)
      tail = pair ? Promise.all([tail, done]).then(() => undefined) : done
      return result
    },
    setItem: (key, value) => serialize(async () => {
      if (value.length > 256 * 512) throw new Error('STORAGE_LIMIT')
      const prev = await previous(key)
      // A one-part draft can be replaced by a single native key update.
      // The existing pointer stays valid for both old and new app versions.
      // Never clear the live part if that update fails.
      if (prev?.count === 1 && value.length <= 512 && replaceSinglePart?.(key)) {
        await store.setItem(part(key, prev.slot, 0), value)
        return
      }
      const slot = prev?.slot === 0 ? 1 : 0
      const chunks: string[] = []
      let cursor = 0
      do {
        let end = Math.min(cursor + 512, value.length)
        if (end < value.length && /[\ud800-\udbff]/.test(value[end - 1])) end--
        chunks.push(value.slice(cursor, end))
        cursor = end
      } while (cursor < value.length)
      if (chunks.length > 256) throw new Error('STORAGE_LIMIT')
      try {
        for (const [n, chunk] of chunks.entries()) await store.setItem(part(key, slot, n), chunk)
        await store.setItem(key, `${slot}.${chunks.length}`)
      } catch (error) {
        await clear(key, { slot, count: chunks.length }).catch(() => {})
        throw error
      }
      if (prev) await clear(key, prev).catch(() => {})
    }),
    removeItem: key => serialize(async () => {
      const prev = await previous(key).catch(() => null)
      await store.removeItem(key)
      if (prev) await clear(key, prev)
    }),
  }
}
