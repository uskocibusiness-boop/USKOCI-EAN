import { rawBody } from './body.ts'
import { bounded } from './deadline.ts'

// Deno runtime. Keep public errors independent of third-party responses and
// Postgres internals. The client's identity only comes from the verified JWT.
export class PublicFault extends Error {
  constructor(readonly code: string, readonly http = 400, readonly transient = false) { super(code) }
}

export const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function env(name: string) {
  const value = Deno.env.get(name)
  if (!value) throw new PublicFault('SERVICE_UNAVAILABLE', 503)
  return value
}

export function json(data: unknown, status = 200) {
  return Response.json(data, {
    status, headers: { 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff' },
  })
}

export function failure(error: unknown) {
  return error instanceof PublicFault
    ? json({ error: error.code }, error.http)
    : json({ error: 'SERVICE_UNAVAILABLE' }, 503)
}

export async function inputObject(req: Request, maxBytes = 40_960): Promise<Record<string, unknown>> {
  if (req.method !== 'POST') throw new PublicFault('METHOD', 405)
  if (req.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'application/json') {
    throw new PublicFault('INVALID_INPUT', 415)
  }
  try {
    const value = JSON.parse(await rawBody(req, maxBytes))
    if (value && typeof value === 'object' && !Array.isArray(value)) return value
  } catch (error) {
    if (error instanceof RangeError) throw new PublicFault('TOO_LARGE', 413)
  }
  throw new PublicFault('INVALID_INPUT')
}

export async function verifiedSession(req: Request) {
  const token = req.headers.get('authorization')?.match(/^Bearer ([\w-]+\.[\w-]+\.[\w-]+)$/i)?.[1]
  if (!token) throw new PublicFault('SESSION_EXPIRED', 401)
  const response = await fetch(env('SUPABASE_URL') + '/auth/v1/user', {
    headers: { apikey: env('SUPABASE_ANON_KEY'), Authorization: 'Bearer ' + token },
    signal: AbortSignal.timeout(6500), redirect: 'error',
  })
  if (response.status >= 500) throw new PublicFault('SERVICE_UNAVAILABLE', 503)
  if (!response.ok) throw new PublicFault('SESSION_EXPIRED', 401)
  const user = await response.json()
  const jwt = token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')
  const claims = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(jwt), c => c.charCodeAt(0))))
  if (!user?.id || user.id !== claims.sub || !uuidPattern.test(claims.session_id) ||
      !user.email_confirmed_at || user.is_anonymous || claims.role !== 'authenticated') {
    throw new PublicFault('SESSION_EXPIRED', 401)
  }
  return { actor: user.id as string, session_key: claims.session_id as string }
}

export async function privilegedRpc<T>(name: string, args: Record<string, unknown>, parent?: AbortSignal): Promise<T> {
  const key = env('SUPABASE_SERVICE_ROLE_KEY')
  const url = env('SUPABASE_URL') + '/rest/v1/rpc/' + name
  const body = JSON.stringify(args)
  // Includes body consumption, even when a reader fails to react to abort.
  return bounded(parent, 8500, async signal => {
    const res = await fetch(url, {
      method: 'POST', body, redirect: 'error', signal,
      headers: { apikey: key, Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' },
    })
    if (signal.aborted) {
      void res.body?.cancel().catch(() => {})
      signal.throwIfAborted()
    }
    if (!res.ok) {
      const e = await res.json().catch(() => null)
      if (e?.code === 'P0001' && /^[A-Z_]{2,48}$/.test(e.message)) {
        throw new PublicFault(e.message, e.message === 'SESSION_EXPIRED' ? 401 : e.message === 'TOO_FAST' ? 429 : 409)
      }
      throw new PublicFault('SERVICE_UNAVAILABLE', 503, [408,502,503,504].includes(res.status))
    }
    return await res.json() as T
  }).catch(error => {
    if (error instanceof PublicFault || parent?.aborted) throw error
    // Keep missing configuration, permission errors and SQL rejections distinct
    // from a transport failure. This helper never repeats an RPC itself.
    if (error instanceof TypeError || error instanceof Error &&
        (error.message === 'INTERRUPTED' || error.name === 'TimeoutError' || error.name === 'NetworkError')) {
      throw new PublicFault('SERVICE_UNAVAILABLE', 503, true)
    }
    throw error
  })
}
