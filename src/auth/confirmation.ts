export type Channel = 'play' | 'appstore' | 'staging' | 'local'

export function confirmationTarget(target: Channel) {
  return ({ play: 'uskociapp', appstore: 'uskociapp', staging: 'uskoci-staging', local: 'uskoci-integral' })[target] + '://auth'
}

export function isAuthIntent(raw: string) {
  return /^(?:uskociapp|uskoci-staging|uskoci-integral):\/\/auth(?:$|[/?#])/i.test(raw)
}

// The only value the mobile client exchanges is the short-lived PKCE code.
// No host/path substitution, token fragments or duplicate payloads.
export function confirmationCode(raw: string, target: Channel): string | undefined {
  const prefix = confirmationTarget(target)
  if (!raw.startsWith(prefix) || raw.length > 250) return
  const result = /^\/?\?code=([a-zA-Z0-9_-]{24,160})#?$/.exec(raw.slice(prefix.length))
  return result && result[0].length === raw.length - prefix.length ? result[1] : undefined
}

// Only a rejection from the callback of this build can close a pending
// browser attempt. Never display the provider's error text or exchange it.
export function providerRejected(raw:string, target:Channel) {
  const prefix=confirmationTarget(target)
  return raw.length<=2048 && raw.startsWith(prefix) &&
    /^\/?[?#]error=[a-zA-Z0-9_.-]+(?:&error_(?:code|description|uri)=[^&#\s]*)*#?$/.test(raw.slice(prefix.length))
}

type SessionResult = { data: { session: object | null }; error: unknown }

// A callback can arrive after another login. Exchange only after a successful
// read of an empty session. The SDK keeps the verifier on this device.
export async function exchangeConfirmation(auth: {
  getSession(): Promise<SessionResult>
  exchangeCodeForSession(code: string): Promise<SessionResult>
}, code: string) {
  try {
    const current = await auth.getSession()
    if (current.error || current.data.session === undefined) return 'FAILED'
    if (current.data.session !== null) return 'ACTIVE'
    const result = await auth.exchangeCodeForSession(code)
    return result.error || !result.data.session ? 'FAILED' : 'SIGNED_IN'
  } catch {
    return 'FAILED'
  }
}
