import { bounded } from '../_shared/deadline.ts'

// Server-side only. The timer owns authentication and the opening SQL tick.
// Nothing in an incoming request can choose a bucket, path, user or endpoint.
export type CleanupConfig = {
  enabled: boolean
  base: string
  service: string
  network: typeof fetch
  signal?: AbortSignal
  budgetMs?: number
}
type Attachment = { path: string; token: string }
type Candidate = { userId: string; requestId: string }
type Endpoint = 'uskoci_media_service' | 'uskoci_maintenance'
type Params = Record<string, unknown>
const host = /^(?:https:\/\/[a-z0-9-]+\.supabase\.co|http:\/\/(?:127\.0\.0\.1:57521|(?:kong|supabase_kong_uskociproizvod):8000))$/
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/
const objectKey = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(?:jpg|m4a)$/
const failure = () => new Error('CLEANUP_INCOMPLETE')

function record(value: unknown): value is Params {
  return !!value && typeof value === 'object' && !Array.isArray(value)
}
function validId(value: unknown): value is string {
  return typeof value === 'string' && uuid.test(value)
}
function count(value: unknown, limit: number): number {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 0 || value > limit) throw failure()
  return value
}
function mediaBatch(value: unknown): Attachment[] {
  if (!Array.isArray(value) || value.length > 20) throw failure()
  const paths = new Set<string>()
  const leases = new Set<string>()
  return value.map(item => {
    if (!record(item) || typeof item.path !== 'string' || !objectKey.test(item.path) ||
      !validId(item.token) || paths.has(item.path) || leases.has(item.token)) throw failure()
    paths.add(item.path)
    leases.add(item.token)
    return { path: item.path, token: item.token }
  })
}
function authBatch(value: unknown): Candidate[] {
  if (!Array.isArray(value) || value.length > 10) throw failure()
  const users = new Set<string>()
  const requests = new Set<string>()
  return value.map(item => {
    if (!record(item) || !validId(item.userId) || !validId(item.requestId) ||
      users.has(item.userId) || requests.has(item.requestId)) throw failure()
    users.add(item.userId)
    requests.add(item.requestId)
    return { userId: item.userId, requestId: item.requestId }
  })
}

// Only small RPC replies are consumed. Discard every Admin/Storage body,
// including errors, so logs and counters can never contain deleted content.
async function readReply(response: Response, signal: AbortSignal): Promise<unknown> {
  const input = response.body?.getReader()
  if (!input) throw failure()
  const decoder = new TextDecoder('utf-8', { fatal: true })
  let bytes = 0
  let text = ''
  try {
    while (!signal.aborted) {
      const { value, done } = await input.read()
      if (done) return JSON.parse(text + decoder.decode())
      bytes += value.byteLength
      if (bytes > 8192) throw failure()
      text += decoder.decode(value, { stream: true })
    }
    throw failure()
  } finally {
    void input.cancel().catch(() => {})
  }
}

function channel(config: CleanupConfig) {
  const send = async (path: string, method: 'POST' | 'DELETE', data: Params, end: number): Promise<unknown> => {
    const remaining = Math.floor(end - performance.now())
    return bounded(config.signal, Math.min(remaining, path === '/rest/v1/rpc/uskoci_maintenance' && data.action === 'tick' ? 9000 : 3000), async signal => {
      const response = await config.network(config.base + path, {
        method, redirect: 'error', signal, body: JSON.stringify(data),
        headers: {
          apikey: config.service, Authorization: 'Bearer ' + config.service,
          'Content-Type': 'application/json', Accept: 'application/json',
        },
      })
      const ok = response.ok && !response.redirected && !signal.aborted
      if (!ok || method === 'DELETE') {
        if (response.body) void response.body.cancel().catch(() => {})
        if (!ok) throw failure()
        return null
      }
      return readReply(response, signal)
    })
  }
  return {
    rpc: (name: Endpoint, action: string, end: number, body: Params = {}) =>
      send('/rest/v1/rpc/' + name, 'POST', { action, body }, end),
    removeFiles: (batch: Attachment[], end: number) =>
      send('/storage/v1/object/uskoci-media', 'DELETE', { prefixes: batch.map(item => item.path) }, end),
    removeIdentity: (item: Candidate, end: number) =>
      send('/auth/v1/admin/users/' + item.userId, 'DELETE', { should_soft_delete: false }, end),
  }
}

// The worker returns only bounded numeric counters. Never echo an RPC
// response, provider error, object key or account identifier to the caller.
export async function tick(config: CleanupConfig) {
  if (!config.enabled || !host.test(config.base) || !config.service || /\s/.test(config.service)
    || config.signal?.aborted) throw failure()
  const result = await channel(config).rpc('uskoci_maintenance', 'tick', performance.now() + 9000)
  if (!record(result)) throw failure()
  if (result.busy === true) return { busy: true } as const
  if (result.busy !== false || !record(result.accounts)) throw failure()
  return {
    busy: false, expired: count(result.expired, 100), transitions: count(result.transitions, 100),
    matches: count(result.matches, 100), reminders: count(result.reminders, 100), reviews: count(result.reviews, 100),
    accounts: {
      exportsRemoved: count(result.accounts.exportsRemoved, 50),
      checked: count(result.accounts.checked, 50), completed: count(result.accounts.completed, 50),
    },
  } as const
}

export async function cleanup(config: CleanupConfig) {
  const report = {
    mediaClaimed: 0, mediaPurged: 0, authCandidates: 0, authDeleted: 0, authSkipped: 0, completed: 0, errors: 0,
  }
  if (config.enabled !== true) return report
  const budget = Math.min(config.budgetMs ?? 15_000, 15_000)
  const start = performance.now()
  if (!host.test(config.base) || !config.service || /\s/.test(config.service) ||
      !Number.isFinite(budget) || budget < 1 || config.signal?.aborted) {
    report.errors++
    return report
  }
  const { rpc, removeFiles, removeIdentity } = channel(config)
  const mediaEnd = start + budget * 0.4
  const authEnd = start + budget * 0.85
  try {
    const batch = mediaBatch(await rpc('uskoci_media_service', 'claim', mediaEnd))
    report.mediaClaimed = batch.length
    if (batch.length) {
      await removeFiles(batch, mediaEnd)
      const ack = await rpc('uskoci_media_service', 'purged', mediaEnd, { batch })
      if (!record(ack)) throw failure()
      // Only SQL knows whether each lease is current and its object is gone.
      report.mediaPurged = count(ack.purged, batch.length)
      if (report.mediaPurged !== batch.length) report.errors++
    }
  } catch { report.errors++ }

  try {
    const candidates = authBatch(await rpc('uskoci_maintenance', 'auth_work', authEnd))
    report.authCandidates = candidates.length
    let next = 0
    async function consume() {
      while (next < candidates.length) {
        const left = candidates.length - next
        const item = candidates[next++]
        const now = performance.now()
        if (config.signal?.aborted || authEnd <= now) {
          report.authSkipped++
          report.errors++
          continue
        }
        // Reserve capacity for subsequent pairs, even on a hanging request.
        const end = now + (authEnd - now) / Math.ceil(left / 2)
        try {
          const ready = await rpc('uskoci_maintenance', 'auth_ready', end, item)
          if (ready !== true) {
            report.authSkipped++
            if (ready !== false) report.errors++
            continue
          }
          // Never retry a DELETE here. On ambiguity the next SQL pass
          // distinguishes an absent account from one still being processed.
          await removeIdentity(item, end)
          report.authDeleted++
        } catch {
          report.authSkipped++
          report.errors++
        }
      }
    }
    await Promise.all([consume(), consume()])
  } catch { report.errors++ }

  try {
    const result = await rpc('uskoci_maintenance', 'housekeeping', start + budget)
    if (!record(result)) throw failure()
    report.completed = count(result.completed, 100)
  } catch { report.errors++ }
  return report
}
