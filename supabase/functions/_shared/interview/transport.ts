import type { GeminiTransport } from './types.ts'

export function hostedModelEnabled(flag: string | undefined, origin: string | undefined): boolean {
  return flag === 'enabled' && hostedProject(origin)
}

export function hostedProject(origin: string | undefined): boolean {
  if (!origin) return false
  try {
    const url = new URL(origin)
    return url.protocol === 'https:' && /^[a-z0-9-]+\.supabase\.co$/.test(url.hostname)
  } catch { return false }
}

export function validModel(model?: string): model is string {
  return !!model && /^gemini-[a-z0-9.-]{2,55}$/.test(model)
}

export async function sendToModel(
  key: string, model: string, body: string, send: typeof fetch = fetch, signal?: AbortSignal,
): Promise<unknown> {
  if (!key || !validModel(model)) throw new Error('MODEL_UNAVAILABLE')
  const timeout = AbortSignal.timeout(23_000)
  const response = await send('https://generativelanguage.googleapis.com/v1beta/models/' + model + ':generateContent', {
    method: 'POST', headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key }, body,
    redirect: 'error', signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
  })
  if (!response.ok) throw new Error('MODEL_UNAVAILABLE')
  return response.json()
}

// Every new user turn requires one approved provider request. Recovery
// looks up the same receipt and cannot resubmit this transport.
/** Same conservative byte ceiling used for the Lab reservation. The database
 * remains authoritative for actual per-turn and daily allowances. */
export const turnCeiling = 42_000
const bytes = new TextEncoder()
export function reservationSize(body:string, maxOutput:number) {
  return bytes.encode(body).length + maxOutput + 512
}

export function modelTransport(
  key: string | undefined, model: string | undefined,
  reserve: (model: string, tokens: number) => Promise<boolean>,
  send: typeof fetch = fetch,
): GeminiTransport | undefined {
  if (!key || !validModel(model)) return undefined
  let sent = false
  return async request => {
    if (sent) throw new Error('ALREADY_SENT')
    const body = JSON.stringify(request)
    const ceiling = reservationSize(body,request.generationConfig.maxOutputTokens)
    sent = true
    if (!await reserve(model, ceiling)) throw new Error('MODEL_BUDGET')
    return sendToModel(key, model, body, send)
  }
}
