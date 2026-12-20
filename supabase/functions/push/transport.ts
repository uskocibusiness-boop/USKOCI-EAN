// The worker receives a single authorized event lease immediately before each
// attempt. The user's language is the only profile detail needed for delivery.
export type Lease = { eventId: string; lease: string }
export type Send = Lease & { token: string; priority: number; ttl: number; language: string }
export type Receipt = Lease & { ticket: string }
type Result = 'TICKET' | 'PENDING' | 'PROVIDER_ACCEPTED' | 'RATE_LIMIT' | 'DEVICE_GONE'
  | 'CREDENTIALS' | 'PAYLOAD' | 'REJECTED' | 'UNCERTAIN'
export type Outcome = { result: Result; ticket?: string }
type ExpoResult = { status?: string; id?: unknown; details?: { error?: string } }
type Task = Send | Receipt

const body: Record<string,string> = {
  'sr-Latn': 'Čeka vas obaveštenje.',
  'sr-Cyrl': 'Чека вас обавештење.',
  bs: 'Čeka vas obavještenje.',
  hr: 'Čeka vas obavijest.',
  sl: 'Čaka vas obvestilo.',
  mk: 'Ве чека известување.',
  sq: 'Keni një njoftim të ri.',
  en: 'You have a new notification.',
}
const endpoint = 'https://exp.host/--/api/v2/push/'
const ticketId = /^[a-zA-Z0-9_-]{8,160}$/
const uuid = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/

function refusal(details: string | undefined): Outcome {
  switch (details) {
    case 'DeviceNotRegistered': return { result: 'DEVICE_GONE' }
    case 'MessageRateExceeded': return { result: 'RATE_LIMIT' }
    case 'MismatchSenderId':
    case 'InvalidCredentials': return { result: 'CREDENTIALS' }
    case 'MessageTooBig': return { result: 'PAYLOAD' }
    default: return { result: 'REJECTED' }
  }
}

export function envelope(job: Send) {
  return {
    to: job.token, title: 'USKOČI', body: body[job.language] ?? body.en,
    data: { eventId: job.eventId },
    tag: job.eventId, priority: job.priority < 2 ? 'high' : 'normal',
    ttl: job.ttl, channelId: 'activity', sound: 'default',
  }
}

export async function transport(job: Task, access: string, network: typeof fetch): Promise<Outcome> {
  const check = 'ticket' in job
  const unknown: Outcome = { result: check ? 'PENDING' : 'UNCERTAIN' }
  if (!uuid.test(job.eventId) || !uuid.test(job.lease) || !access) return unknown
  if (check && !ticketId.test(job.ticket)) return unknown
  if (!check && (!/^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$/.test(job.token)
    || !Number.isInteger(job.ttl) || job.ttl <= 0 || job.ttl > 21600)) return { result: 'REJECTED' }
  try {
    const response = await network(endpoint + (check ? 'getReceipts' : 'send'), {
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(10_000),
      headers: {
        Authorization: 'Bearer ' + access, 'Content-Type': 'application/json', Accept: 'application/json',
      },
      body: JSON.stringify(check ? { ids: [job.ticket] } : envelope(job)),
    })
    if (!response.ok) {
      await response.body?.cancel()
      if (check) return unknown
      if (response.status === 429) return { result: 'RATE_LIMIT' }
      if ([401,403].includes(response.status)) return { result: 'CREDENTIALS' }
      if (response.status === 400) return { result: 'REJECTED' }
      return unknown
    }
    const result = await response.json()
    const item: ExpoResult | undefined = check ? result?.data?.[job.ticket] : result?.data
    if (item?.status === 'error') return refusal(item.details?.error)
    if (item?.status !== 'ok') return unknown
    if (check) return { result: 'PROVIDER_ACCEPTED' }
    if (typeof item.id !== 'string' || !ticketId.test(item.id)) return unknown
    return { result: 'TICKET', ticket: item.id }
  } catch {
    // A lost response might follow an accepted send. Only a receipt lookup
    // may be repeated in this case. Never include a token in an exception.
    return unknown
  }
}

export type WorkerConfig = {
  enabled: boolean
  base: string
  service: string
  access: string
  secret: string
  network: typeof fetch
}

async function authorized(given: string, expected: string) {
  if (expected.length < 32 || given.length > 512 || !given) return false
  const hash = async (x: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(x)))
  const [a,b] = await Promise.all([hash(given),hash(expected)])
  let changed = 0
  for (let i = 0; i < a.length; i++) changed |= a[i] ^ b[i]
  return changed === 0
}

export async function worker(request: Request, config: WorkerConfig) {
  if (request.method !== 'POST') return new Response(null,{ status: 405 })
  if (!config.enabled) return new Response(null,{ status: 404 })
  if (!await authorized(request.headers.get('x-uskoci-job') ?? '',config.secret)) {
    return new Response(null,{ status: 403 })
  }
  if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(config.base) || !config.service || !config.access) {
    return new Response(null,{ status: 503 })
  }
  const rpc = async (action: string, fields: Record<string,unknown> = {}) => {
    const response = await config.network(config.base + '/rest/v1/rpc/uskoci_push_service',{
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(6_000),
      headers: { apikey: config.service, Authorization: 'Bearer ' + config.service, 'Content-Type': 'application/json' },
      body: JSON.stringify({ action, body: fields }),
    })
    if (!response.ok) throw new Error('QUEUE_UNAVAILABLE')
    const text = await response.text()
    return text ? JSON.parse(text) : null
  }

  const counters = { tickets: 0, receipts: 0, skipped: 0, deferred: 0 }
  // Separate capacity for receipts avoids starving them during a busy wave.
  async function lane(action: 'send' | 'receipt') {
    for (let i = 0; i < 4; i++) {
      const job: Task | { skipped: true } | null = await rpc(action)
      if (!job) return
      if ('skipped' in job) { counters.skipped++; continue }
      if (('ticket' in job) !== (action === 'receipt')) throw new Error('WRONG_OPERATION')
      const report = await transport(job,config.access,config.network)
      const fields = { eventId: job.eventId, lease: job.lease, ...report }
      // Retrying this acknowledgement cannot result in another HTTP send.
      let confirmation
      try { confirmation = await rpc('finish',fields) }
      catch { confirmation = await rpc('finish',fields) }
      if (confirmation?.recorded !== true) { counters.deferred++; continue }
      if (report.result === 'TICKET') counters.tickets++
      else if (report.result === 'PROVIDER_ACCEPTED') counters.receipts++
      else counters.deferred++
    }
  }
  const lanes = await Promise.allSettled([lane('send'),lane('send'),lane('send'),lane('receipt')])
  if (lanes.some(x => x.status === 'rejected')) return new Response(null,{ status: 503 })
  return Response.json(counters,{ headers: { 'Cache-Control': 'no-store' } })
}
