/** Decode at most one original at a time. As soon as its native bitmap is
 * released, transfer the small JPEG while the next item is being prepared.
 * Waiting for both transfers before returning an error lets the caller
 * discard every successful upload, even a late one. */
export async function prepareBatch<T>(
  sources: readonly T[], remaining: number,
  prepare: (source:T,room:number) => Promise<Uint8Array<ArrayBuffer>>,
  send: (bytes:Uint8Array<ArrayBuffer>) => Promise<string>,
) {
  const ordered: string[] = []
  const pending = new Set<Promise<void>>()
  let fault: {error:unknown} | undefined
  const fail = (error:unknown) => { fault ??= {error} }
  try {
    for (const [index,source] of sources.entries()) {
      if (pending.size>=2) await Promise.race(pending)
      if (fault) break
      const data = await prepare(source,remaining)
      if (fault) break
      if (data.byteLength>remaining) throw Error('PHOTO_SIZE')
      remaining -= data.byteLength
      const transfer = send(data).then(id=>{ordered[index]=id},fail).finally(()=>pending.delete(transfer))
      pending.add(transfer)
    }
  } catch (error) {
    fail(error)
  }
  await Promise.all(pending)
  if (fault) throw fault.error
  return ordered
}
