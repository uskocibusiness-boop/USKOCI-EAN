// Edge operations have a finite wall clock budget, including response bodies.
// A caller cancellation is forwarded even when a transport stalls before its
// first byte. Abort reasons and server diagnostics are never logged here.
export async function bounded<T>(
  parent: AbortSignal | undefined, ms: number, work: (signal: AbortSignal) => Promise<T>,
): Promise<T> {
  if (parent?.aborted || !Number.isFinite(ms) || ms < 1) throw new Error('INTERRUPTED')
  const controller = new AbortController()
  let stop: () => void = () => {}
  const timeout = new Promise<never>((_, reject) => {
    stop = () => {
      controller.abort()
      reject(new Error('INTERRUPTED'))
    }
  })
  const timer = setTimeout(stop, Math.floor(ms))
  parent?.addEventListener('abort', stop, { once: true })
  try {
    return await Promise.race([work(controller.signal), timeout])
  } finally {
    clearTimeout(timer)
    parent?.removeEventListener('abort', stop)
  }
}
