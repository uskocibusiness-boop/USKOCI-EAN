/** Native OAuth uses a code bound to this attempt's in-memory PKCE verifier. */
export type SocialAuthProvider = 'google' | 'apple';
export const socialAuthRedirect = (provider: SocialAuthProvider): string => `uskociapp://auth?oauth=${provider}`;
export const GOOGLE_AUTH_REDIRECT = socialAuthRedirect('google');
export const APPLE_AUTH_REDIRECT = socialAuthRedirect('apple');

export function isSocialAuthReturn(url: URL, provider?: SocialAuthProvider): boolean {
  const selected = url.searchParams.get('oauth');
  return url.protocol === 'uskociapp:' && url.hostname === 'auth' && url.searchParams.getAll('oauth').length === 1
    && (provider ? selected === provider : selected === 'google' || selected === 'apple');
}

export function isGoogleAuthReturn(url: URL): boolean {
  return isSocialAuthReturn(url, 'google');
}

export function googleAuthCode(raw: string): string | null {
  return socialAuthCode(raw, 'google');
}

export function socialAuthCode(raw: string, provider: SocialAuthProvider): string | null {
  if (raw.length > 16_384) return null;
  try {
    const url = new URL(raw);
    if (!isSocialAuthReturn(url, provider) || url.username || url.password || url.port || url.pathname || url.hash) return null;
    const keys = [...url.searchParams.keys()];
    if (keys.length !== 2 || !keys.includes('code') || url.searchParams.getAll('code').length !== 1) return null;
    const code = url.searchParams.get('code');
    return code && code.length <= 4096 && !/\s/.test(code) ? code : null;
  } catch { return null; }
}
