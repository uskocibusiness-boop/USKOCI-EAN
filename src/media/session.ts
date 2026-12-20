// Credentials are used only while a single transfer is in progress.
// Rechecking after each asynchronous step fences account changes and logout.
export type MediaSession = { user: { id: string }; access_token: string }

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
