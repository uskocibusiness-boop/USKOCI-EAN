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
