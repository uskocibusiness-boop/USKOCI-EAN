// Local verification of a Supabase access token against the project's public signing keys (JWKS),
// the same check supabase-js `auth.getClaims()` performs. It replaces a network round trip to
// /auth/v1/user on every AI message. Keys are cached per isolate and re-read on an unknown key id.
// Returns the account id (sub) or null; null means "not proven here" and the caller falls back to Auth.

type Jwk = JsonWebKey & { kid?: string; alg?: string };
let cachedKeys: { at: number; keys: Map<string, CryptoKey> } | null = null;
const KEYS_TTL_MS = 10 * 60 * 1000;

const b64url = (value: string) => Uint8Array.from(atob(value.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - value.length % 4) % 4)), c => c.charCodeAt(0));

async function readKeys(supabaseUrl: string, signal?: AbortSignal): Promise<Map<string, CryptoKey>> {
  const response = await fetch(supabaseUrl + '/auth/v1/.well-known/jwks.json', { signal });
  if (!response.ok) throw new Error('JWKS_UNAVAILABLE');
  const body = await response.json() as { keys?: Jwk[] };
  const keys = new Map<string, CryptoKey>();
  for (const jwk of body.keys ?? []) {
    if (jwk.kty !== 'EC' || jwk.crv !== 'P-256' || typeof jwk.kid !== 'string') continue;
    keys.set(jwk.kid, await crypto.subtle.importKey('jwk', { kty: 'EC', crv: 'P-256', x: jwk.x, y: jwk.y },
      { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']));
  }
  cachedKeys = { at: Date.now(), keys };
  return keys;
}

export async function verifyAccessToken(supabaseUrl: string, authorization: string, signal?: AbortSignal): Promise<string | null> {
  try {
    const token = authorization.replace(/^Bearer /, '');
    const [head, payload, signature] = token.split('.');
    if (!head || !payload || !signature) return null;
    const header = JSON.parse(new TextDecoder().decode(b64url(head)));
    if (header?.alg !== 'ES256' || typeof header.kid !== 'string') return null;
    let keys = cachedKeys && Date.now() - cachedKeys.at < KEYS_TTL_MS ? cachedKeys.keys : await readKeys(supabaseUrl, signal);
    if (!keys.has(header.kid)) keys = await readKeys(supabaseUrl, signal);
    const key = keys.get(header.kid);
    if (!key) return null;
    const valid = await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, key, b64url(signature),
      new TextEncoder().encode(head + '.' + payload));
    if (!valid) return null;
    const claims = JSON.parse(new TextDecoder().decode(b64url(payload)));
    const now = Math.floor(Date.now() / 1000);
    if (typeof claims?.exp !== 'number' || claims.exp <= now) return null;
    if (claims.iss !== supabaseUrl + '/auth/v1' || claims.role !== 'authenticated' || claims.aud !== 'authenticated') return null;
    return typeof claims.sub === 'string' && /^[0-9a-f-]{36}$/i.test(claims.sub) ? claims.sub.toLowerCase() : null;
  } catch {
    return null;
  }
}
