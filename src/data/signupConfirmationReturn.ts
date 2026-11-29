export type SignupReturnKind = 'RETURNED' | 'LINK_UNAVAILABLE' | 'INVALID_LINK';
export type SignupSessionTokens = { access_token: string; refresh_token: string };

export type SignupReturn = { kind: SignupReturnKind; tokens: SignupSessionTokens | null };

/** Parse only the exact signup callback; tokens stay in a transient in-memory handoff. */
export function parseSignupReturn(link: string, redirect: string): SignupReturn {
  const invalid = (): SignupReturn => ({ kind: 'INVALID_LINK', tokens: null });
  if (link.length > 24_576 || /%(?![\da-f]{2})/i.test(link)) return invalid();
  try {
    const url = new URL(link);
    const target = new URL(redirect);
    if (url.protocol !== target.protocol || url.host !== target.host || url.pathname !== target.pathname ||
      url.username || url.password || url.search !== target.search) return invalid();
    const params = new URLSearchParams(url.hash.slice(1));
    const seen = new Set<string>();
    for (const [name] of params) {
      if (seen.has(name)) return invalid();
      seen.add(name);
    }
    if (params.has('error') || params.has('error_code')) {
      // GoTrue uses otp_expired for expired AND already consumed confirmation links.
      return { kind: params.get('error_code') === 'otp_expired' ? 'LINK_UNAVAILABLE' : 'INVALID_LINK', tokens: null };
    }
    const access = params.get('access_token');
    const refresh = params.get('refresh_token');
    if (params.get('type') !== 'signup' || params.get('token_type') !== 'bearer' ||
      !access || !refresh || access.length > 16_384 || refresh.length > 4_096 || /\s/.test(access + refresh)) return invalid();
    // The callback is still only a claim. Auth getUser verifies it before the app persists a session.
    return { kind: 'RETURNED', tokens: { access_token: access, refresh_token: refresh } };
  } catch { return invalid(); }
}

export function signupReturnKind(link: string, redirect: string): SignupReturnKind {
  return parseSignupReturn(link, redirect).kind;
}

/** Plain login links stay ordinary navigation. Credential-bearing auth links are always scrubbed. */
export function hasSignupReturnData(url: URL): boolean {
  return !!url.hash || ['access_token', 'refresh_token', 'code', 'token_hash', 'error', 'error_code', 'type']
    .some(key => url.searchParams.has(key));
}
