import { bounded } from '../_shared/deadline.ts'
import { cleanPhoto, cleanVoice, photoLimit, voiceLimit, type MediaKind } from './format.ts'

export type MediaConfig = {
  base: string
  anon: string
  service: string
  fetch: typeof fetch
  budgetMs?: number
}
type Metadata = {
  id: string
  kind: MediaKind
  state: 'PENDING' | 'READY' | 'ATTACHED'
  mime: 'image/jpeg' | 'audio/mp4'
  bytes: number
  sha256?: string
}

const headers = {
  'Cache-Control': 'private, no-store, max-age=0',
  'X-Content-Type-Options': 'nosniff',
  'Vary': 'Authorization',
}
const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/
function reject(status: number): never {
  throw new Response(null, { headers, status })
}

async function exact(input: Request | Response, count: number, signal: AbortSignal) {
  if (signal.aborted) reject(503)
  const length = input.headers.get('content-length')
  if (length !== null && Number(length) !== count) reject(422)
  const reader = input.body?.getReader()
  if (!reader) reject(422)
  const stop = () => { void reader.cancel().catch(() => {}) }
  signal.addEventListener('abort', stop, { once: true })
  const bytes = new Uint8Array(count)
  let offset = 0
  try {
    while (true) {
      const part = await reader.read()
      if (signal.aborted) reject(503)
      if (part.done) break
      if (part.value.length > count - offset) reject(422)
      bytes.set(part.value,offset)
      offset += part.value.length
    }
  } finally {
    signal.removeEventListener('abort', stop)
    stop()
  }
  if (offset !== count) reject(422)
  return bytes
}

async function digest(bytes: Uint8Array<ArrayBuffer>) {
  const buffer = await crypto.subtle.digest('SHA-256',bytes)
  return Array.from(new Uint8Array(buffer), n => n.toString(16).padStart(2,'0')).join('')
}

// The caller's token goes exclusively to the normal read RPC. It checks live
// sessions, market rules and parent membership, including on the second read.
export async function serveMedia(request: Request, env: MediaConfig): Promise<Response> {
  try {
    const budget = Math.min(env.budgetMs ?? 40_000, 40_000)
    const until = performance.now() + budget
    return await bounded(request.signal, budget, signal => handle(signal, until))
  } catch (error) {
    return error instanceof Response ? error : new Response(null,{ status: 503,headers })
  }

  async function handle(signal: AbortSignal, until: number) {
    if (request.method !== 'POST') reject(405)
    const auth = request.headers.get('Authorization') ?? ''
    if (!/^Bearer [^\s]+$/i.test(auth)) reject(401)
    const mediaId = request.headers.get('x-media-id') ?? ''
    const op = request.headers.get('x-media-op')
    if (!uuid.test(mediaId) || (op !== 'upload' && op !== 'download')) reject(400)
    if (!env.anon || !env.service || !env.base) reject(503)
    const send = (path: string, method: string, admin: boolean, body?: BodyInit, extra?: Record<string,string>) => {
      if (signal.aborted || performance.now() >= until) reject(503)
      return env.fetch(env.base + path, {
        method, body, redirect: 'error', cache: 'no-store',
        headers: {
          apikey: admin ? env.service : env.anon,
          Authorization: admin ? 'Bearer ' + env.service : auth,
          ...(body ? { 'Content-Type': 'application/json' } : {}),
          ...extra,
        },
        signal,
      })
    }

    async function allowed(): Promise<Metadata> {
      const result = await send('/rest/v1/rpc/uskoci_read','POST',false,
        JSON.stringify({ op: 'media.get', body: { mediaId } }))
      if (!result.ok) {
        await result.body?.cancel()
        reject(result.status >= 500 ? 503 : result.status === 401 ? 401 : 403)
      }
      const media: Metadata = await result.json()
      const audio = media.kind === 'MESSAGE_VOICE'
      if (media.id !== mediaId || !['PENDING','READY','ATTACHED'].includes(media.state)
        || media.mime !== (audio ? 'audio/mp4' : 'image/jpeg') || !Number.isSafeInteger(media.bytes)
        || media.bytes <= 0 || media.bytes > (audio ? voiceLimit : photoLimit)) reject(403)
      return media
    }
    const media = await allowed()
    const audio = media.kind === 'MESSAGE_VOICE'
    const path = '/storage/v1/object/uskoci-media/' + mediaId + (audio ? '.m4a' : '.jpg')
    async function stored() {
      const object = await send(path,'GET',true)
      if (!object.ok) {
        await object.body?.cancel()
        reject(object.status >= 500 ? 503 : 403)
      }
      return exact(object,media.bytes,signal)
    }
    if (op === 'download') {
      if (media.state === 'PENDING') reject(403)
      const payload = await stored()
      const fresh = await allowed()
      if (fresh.state === 'PENDING' || media.kind !== fresh.kind || media.bytes !== fresh.bytes) reject(403)
      return new Response(payload,{ headers: { ...headers, 'Content-Type': media.mime } })
    }
    if (!media.sha256 || media.state === 'ATTACHED') reject(403)
    if (request.headers.get('content-type')?.split(';')[0] !== media.mime) reject(415)
    const input = await exact(request,media.bytes,signal)
    const sha256 = await digest(input)
    if (media.sha256 !== sha256) reject(422)
    let durationMs: number | null = null
    try {
      if (audio) durationMs = cleanVoice(input,true).durationMs
      else cleanPhoto(input,media.kind === 'AVATAR',true)
    } catch {
      reject(422)
    }
    if (media.state === 'PENDING') {
      const upload = await send(path,'POST',true,input,{
        'Content-Type': media.mime, 'Cache-Control': 'no-store', 'x-upsert': 'false',
      })
      await upload.body?.cancel()
      if (!upload.ok) {
        if (upload.status !== 400 && upload.status !== 409) reject(503)
        // A previous request may have stopped after inserting the object.
        // Never overwrite a pending key and never accept a different payload.
        if (await digest(await stored()) !== sha256) reject(409)
      }
    }
    const fresh = await allowed()
    if (fresh.state === 'ATTACHED' || fresh.sha256 !== sha256) reject(403)
    const finish = await send('/rest/v1/rpc/uskoci_media_service','POST',true,
      JSON.stringify({ action: 'accept', body: { mediaId, sha256, durationMs } }))
    await finish.body?.cancel()
    if (!finish.ok) reject(finish.status >= 500 ? 503 : 403)
    return Response.json({ id: mediaId },{ headers })
  }
}
