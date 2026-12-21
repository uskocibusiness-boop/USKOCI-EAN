import { inSession, type MediaSession } from './session.ts'
import type { MediaKind } from '../../supabase/functions/media/format.ts'

type Reservation = { kind: MediaKind; mime: string; bytes: number; sha256: string }
type Scope = {
  current: MediaSession
  session: () => Promise<MediaSession | null>
  signal: AbortSignal
  active: () => boolean
  transient: (error: unknown) => boolean
  pause?: (signal: AbortSignal) => Promise<void>
}

type UploadResponse = { ok: boolean; status: number; json: () => Promise<unknown> }

// Only uncertain transport failures warrant a lookup. Never replay a denied,
// malformed, throttled, conflicting, or expired reservation.
export async function uploadReceipt(id: string, send: () => Promise<UploadResponse>) {
  try {
    const response = await send()
    if (response.status === 401) return 'SESSION_EXPIRED'
    if ([408,500,502,503,504].includes(response.status)) return 'NETWORK'
    if (!response.ok) return 'UNAVAILABLE'
    const value = await response.json()
    return value && typeof value === 'object' && 'id' in value && value.id === id ? 'READY' : 'UNAVAILABLE'
  } catch { return 'NETWORK' }
}

function pause(signal: AbortSignal) {
  return new Promise<void>(resolve => {
    function done() {
      clearTimeout(timer)
      signal.removeEventListener('abort',done)
      resolve()
    }
    const timer = setTimeout(done,350 + Math.floor(Math.random() * 350))
    signal.addEventListener('abort',done,{ once:true })
  })
}

// A delayed timer after a trip to the background is not a new upload intent.
async function retry(scope: Scope, error: unknown) {
  const until = Date.now() + 5_000
  const check = () => {
    if (scope.signal.aborted || !scope.active() || Date.now() > until) throw error
  }
  if (!scope.transient(error)) throw error
  check()
  await (scope.pause ?? pause)(scope.signal)
  check()
  return check
}

export async function prepareUpload(
  scope: Scope, requestId: string, prepare: (requestId: string) => Promise<{ id: string }>,
) {
  const attempt = (check?: () => void) => inSession(scope.current,scope.session,scope.signal,() => {
    check?.()
    return prepare(requestId)
  })
  try { return await attempt() }
  catch (error) { return attempt(await retry(scope,error)) }
}

// The transfer itself fences both sides of each fetch with inSession.
// A lost acknowledgement is common on mobile. Check the owner's immutable
// metadata before replaying any bytes, including after the last attempt.
export async function uploadPrepared(
  scope: Scope, expected: Reservation & { id: string },
  transfer: () => Promise<unknown>, inspect: () => Promise<unknown>,
) {
  for (let attempt = 0; attempt < 2; attempt++) {
    try { await transfer(); return }
    catch (error) {
      const check = await retry(scope,error)
      const value = await inSession(scope.current,scope.session,scope.signal,() => {
        check()
        return inspect()
      })
      const media = value as Partial<Reservation & { id: string; state: string }> | null
      if (!media || media.id !== expected.id || media.kind !== expected.kind || media.mime !== expected.mime
        || media.bytes !== expected.bytes || media.sha256 !== expected.sha256) throw error
      if (!scope.active()) throw error
      if (media.state === 'READY') return
      if (attempt !== 0 || media.state !== 'PENDING') throw error
      check()
    }
  }
}
