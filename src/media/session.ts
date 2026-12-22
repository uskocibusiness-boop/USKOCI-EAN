import { sessionIdentity } from '../data/session-identity.ts'

// Credentials are used only while a single transfer is in progress.
// Rechecking after each asynchronous step fences account changes and logout.
export type MediaSession = { user: { id: string }; access_token: string }

// Rotation while the picker is open is allowed only on the same sign-in.
// From reservation to receipt the existing exact-token fence still applies.
export function samePhotoSession(initial: MediaSession, latest: MediaSession) {
  if (initial.user.id !== latest.user.id) return false
  if (initial.access_token === latest.access_token) return true
  const original = sessionIdentity(initial,0)
  return !!original && original.sessionId === sessionIdentity(latest)?.sessionId
}

export async function inSession<T>(
  initial: MediaSession,
  current: () => Promise<MediaSession | null>,
  signal: AbortSignal,
  work: () => Promise<T>,
): Promise<T> {
  async function check() {
    if (signal.aborted) throw new Error('INTERRUPTED')
    const fresh = await current()
    if (signal.aborted || fresh?.user.id !== initial.user.id || fresh.access_token !== initial.access_token) {
      throw new Error('SESSION_EXPIRED')
    }
  }
  await check()
  const result = await work()
  await check()
  return result
}
