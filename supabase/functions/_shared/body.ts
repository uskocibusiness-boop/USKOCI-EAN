import { bounded } from './deadline.ts'

// The signed hook must see exactly the original UTF-8 text, not a parsed and
// re-serialized object. Limit bytes even for streams without Content-Length.
export async function rawBody(request: Request, limit: number, timeoutMs = 3500): Promise<string> {
  if (Number(request.headers.get('content-length')) > limit) throw new RangeError('TOO_LARGE')
  if (!request.body) return ''
  const reader = request.body.getReader()
  try {
    return await bounded(request.signal, timeoutMs, async signal => {
      const decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true })
      let length = 0
      let content = ''
      while (!signal.aborted) {
        const { done, value } = await reader.read()
        if (done) return content + decoder.decode()
        length += value.byteLength
        if (length > limit) throw new RangeError('TOO_LARGE')
        content += decoder.decode(value, { stream: true })
      }
      throw new Error('INTERRUPTED')
    })
  } finally {
    void reader.cancel().catch(() => {})
  }
}
