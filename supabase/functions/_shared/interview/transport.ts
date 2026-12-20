import type { GeminiTransport } from './types.ts'

// Only an ambiguous turn invokes this transport. A model must be enabled on
// this host AND approved, with token limits, in this database.
export function modelTransport(
  key: string | undefined, model: string | undefined,
  reserve: (model: string, tokens: number) => Promise<boolean>,
  send: typeof fetch = fetch,
): GeminiTransport | undefined {
  if (!key || !model || !/^gemini-[a-z0-9.-]{2,55}$/.test(model)) return undefined
  let sent = false
  return async request => {
    if (sent) throw new Error('ALREADY_SENT')
    const body = JSON.stringify(request)
    const ceiling = new TextEncoder().encode(body).length + request.generationConfig.maxOutputTokens + 512
    sent = true
    if (!await reserve(model, ceiling)) throw new Error('LOCAL_ONLY')
    const response = await send('https://generativelanguage.googleapis.com/v1beta/models/' + model + ':generateContent', {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key }, body,
      redirect: 'error', signal: AbortSignal.timeout(23_000),
    })
    if (!response.ok) throw new Error('MODEL_UNAVAILABLE')
    return response.json()
  }
}
