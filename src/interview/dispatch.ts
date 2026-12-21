import type { Transport } from './submit.ts'

export type MatchSignal = (taskId: string, token: string, signal: AbortSignal) => Promise<unknown>

// A publication is final before this best-effort signal. Never re-submit the
// publication, surface dispatch errors in chat, or hand the job to a new user.
export async function signalMatches(
  userId: string, taskId: string, session: Transport['session'], live: () => boolean, send: MatchSignal,
) {
  if (!live() || typeof taskId !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(taskId)) return
  const control = new AbortController()
  const timeout = setTimeout(() => control.abort(),9_000)
  try {
    const current = await session()
    if (!current?.access_token || current.user.id !== userId || !live() || control.signal.aborted) return
    await send(taskId,current.access_token,control.signal)
  } catch {
    // Unprocessed rows remain available to independent maintenance.
  } finally {
    clearTimeout(timeout)
  }
}
