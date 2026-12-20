// A directory picker or confirmation sheet can outlive its original account.
// Pin the authenticated request to the checked session even if the SDK obtains
// another session asynchronously before dispatching fetch.
type AccountSession = { user: { id: string; email?: string }; access_token: string }
export type AccountIntent = { userId: string; email?: string; active: () => boolean }

export function matchesEmail(value: string, expected?: string) {
  const normalized = value.trim().normalize('NFC').toLowerCase()
  return !!normalized && normalized === expected?.trim().normalize('NFC').toLowerCase()
}

export function authorizeAccount<T extends { setHeader(name: string, value: string): unknown }>(
  session: AccountSession | null, intent: AccountIntent, create: () => T,
): T | undefined {
  if (!session?.access_token || session.user.id !== intent.userId ||
      (intent.email !== undefined && !matchesEmail(intent.email, session.user.email)) || !intent.active()) return
  const request = create()
  request.setHeader('Authorization', 'Bearer ' + session.access_token)
  return request
}

export function closureStatus(userId: string, account: { userId: string; ready: boolean; profile: {
  id?: string; status: string
} | null }, restricted = false) {
  if (!account || !userId || userId !== account.userId) return 'UNKNOWN'
  if (account.profile?.id !== undefined && account.profile.id !== userId) return 'UNKNOWN'
  if (account.profile?.status === 'CLOSING' && account.ready === false) return 'CLOSING'
  if (account.profile?.status === 'ACTIVE' && account.ready === true) return 'ACTIVE'
  // A restricted account can request closure before accepting a new edition.
  // A fresh, owner-matched read may unlock a new manual confirmation only.
  if (restricted && account.ready === false && account.profile?.id === userId &&
      ['ACTIVE','SUSPENDED'].includes(account.profile.status)) return 'ACTIVE'
  return 'UNKNOWN'
}
