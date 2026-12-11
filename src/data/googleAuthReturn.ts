/** Native OAuth uses a code bound to this attempt's in-memory PKCE verifier. */
export const GOOGLE_AUTH_REDIRECT = 'uskociapp://auth?oauth=google';

export function isGoogleAuthReturn(url: URL): boolean {
  return url.protocol === 'uskociapp:' && url.hostname === 'auth' && url.searchParams.getAll('oauth').length === 1
    && url.searchParams.get('oauth') === 'google';
}

export function googleAuthCode(raw: string): string | null {
  if (raw.length > 16_384) return null;
  try {
    const url = new URL(raw);
    if (!isGoogleAuthReturn(url) || url.username || url.password || url.port || url.pathname || url.hash) return null;
    const keys = [...url.searchParams.keys()];
    if (keys.length !== 2 || !keys.includes('code') || url.searchParams.getAll('code').length !== 1) return null;
    const code = url.searchParams.get('code');
    return code && code.length <= 4096 && !/\s/.test(code) ? code : null;
  } catch { return null; }
}
