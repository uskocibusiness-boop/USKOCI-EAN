import { authorized } from '../_shared/job.ts'
import { alertCopy, type AlertSummary, type Preview } from '../_shared/alert-copy.ts'
import { bounded } from '../_shared/deadline.ts'

// The worker receives a single authorized event lease immediately before each
// attempt. The user's language is the only profile detail needed for delivery.
export type Lease = { eventId: string; lease: string }
export type Send = Lease & {
  token: string; priority: number; ttl: number; language: string
  summary?: AlertSummary; preview?: Preview; groupId?: string | null
}
export type Receipt = Lease & { ticket: string }
type Result = 'TICKET' | 'PENDING' | 'PROVIDER_ACCEPTED' | 'RATE_LIMIT' | 'DEVICE_GONE'
  | 'CREDENTIALS' | 'PAYLOAD' | 'REJECTED' | 'UNCERTAIN'
export type Outcome = { result: Result; ticket?: string }
type ExpoResult = { status?: string; id?: unknown; details?: { error?: string } }
type Task = Send | Receipt
type ProviderStop = 'CREDENTIALS' | 'RATE_LIMIT'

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
  const { headline,detail } = alertCopy(job.summary,job.language,job.preview)
  const tag = job.summary?.cue === 'MESSAGE' && typeof job.groupId === 'string' && uuid.test(job.groupId)
    ? job.groupId : job.eventId
  return {
    to: job.token, title: detail ? 'USKOČI · ' + headline : 'USKOČI', body: detail || headline,
    data: { eventId: job.eventId },
    tag, priority: job.priority < 2 ? 'high' : 'normal',
    ttl: job.ttl, channelId: 'activity', sound: 'default',
  }
}

export async function transport(
  job: Task, access: string, network: typeof fetch, parent?: AbortSignal, timeoutMs = 10_000,
  stop?: (reason: ProviderStop) => void,
): Promise<Outcome> {
  const check = 'ticket' in job
  const unknown: Outcome = { result: check ? 'PENDING' : 'UNCERTAIN' }
  if (!uuid.test(job.eventId) || !uuid.test(job.lease) || !access) return unknown
  if (check && !ticketId.test(job.ticket)) return unknown
  if (!check && (!/^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$/.test(job.token)
    || !Number.isInteger(job.ttl) || job.ttl <= 0 || job.ttl > 21600)) return { result: 'REJECTED' }
  try {
    return await bounded(parent, Math.min(timeoutMs, 10_000), deliver)
  } catch {
    // Retrying an uncertain send would duplicate a notification.
    return unknown
  }

  async function deliver(signal: AbortSignal): Promise<Outcome> {
    const response = await network(endpoint + (check ? 'getReceipts' : 'send'), {
      method: 'POST', redirect: 'error', signal,
      headers: {
        Authorization: 'Bearer ' + access, 'Content-Type': 'application/json', Accept: 'application/json',
      },
      body: JSON.stringify(check ? { ids: [job.ticket] } : envelope(job)),
    })
    if (!response.ok) {
      // HTTP failures apply to the transport, unlike per-device errors
      // inside a successful Expo response. Leave unclaimed work in SQL.
      const reason = response.status === 429 ? 'RATE_LIMIT'
        : response.status === 401 || response.status === 403 ? 'CREDENTIALS' : undefined
      if (reason) stop?.(reason)
      await response.body?.cancel()
      if (check) return unknown
      if (reason) return { result: reason }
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
  }
}

export type WorkerConfig = {
  enabled: boolean
  base: string
  service: string
  access: string
  secret: string
  network: typeof fetch
  budgetMs?: number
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
  const budget = Math.min(config.budgetMs ?? 35_000, 35_000)
  try {
    return await bounded(request.signal, budget, signal => dispatch(config, signal, budget))
  } catch {
    return new Response(null,{ status: 503 })
  }
}

async function dispatch(config: WorkerConfig, parent: AbortSignal, budget: number) {
  const end = performance.now() + budget
  const queueMs = Math.floor(6000 * budget / 35_000)
  const deliveryMs = Math.floor(10_000 * budget / 35_000)
  // Leave room for a claim, one provider submission and up to two
  // acknowledgements. A later invocation can safely claim unstarted work.
  const reserve = 3 * queueMs + deliveryMs
  const rpc = (action: string, fields: Record<string,unknown> = {}) => bounded(parent, queueMs, async signal => {
    const response = await config.network(config.base + '/rest/v1/rpc/uskoci_push_service',{
      method: 'POST', redirect: 'error', signal,
      headers: { apikey: config.service, Authorization: 'Bearer ' + config.service, 'Content-Type': 'application/json' },
      body: JSON.stringify({ action, body: fields }),
    })
    if (!response.ok) {
      if (response.body) void response.body.cancel().catch(() => {})
      throw new Error('QUEUE_UNAVAILABLE')
    }
    const text = await response.text()
    return text ? JSON.parse(text) : null
  })

  const counters = { tickets: 0, receipts: 0, skipped: 0, deferred: 0 }
  let stopped: ProviderStop | undefined
  const stop = (reason: ProviderStop) => { stopped ??= reason }
  // One lane always checks receipts. After sending, the other three help
  // check a full wave of 12 new tickets plus up to four delayed checks.
  const receiptLimit = 16
  let receiptSlots = receiptLimit
  let receiptsDue = false
  async function lane(action: 'send' | 'receipt') {
    for (let i = 0; i < (action === 'send' ? 4 : receiptLimit); i++) {
      if (stopped || parent.aborted || end - performance.now() < reserve) return
      if (action === 'receipt') {
        if (receiptSlots === 0) return
        receiptSlots--
      }
      const job: Task | { skipped: true } | null = await rpc(action)
      if (action === 'receipt') {
        if (!job) receiptSlots = 0
        else receiptsDue = true
      }
      if (!job) return
      if ('skipped' in job) { counters.skipped++; continue }
      if (('ticket' in job) !== (action === 'receipt')) throw new Error('WRONG_OPERATION')
      const report = await transport(job,config.access,config.network,parent,deliveryMs,stop)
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
  async function sendLane() {
    await lane('send')
    if (receiptsDue) await lane('receipt')
  }
  const lanes = await Promise.allSettled([lane('receipt'),sendLane(),sendLane(),sendLane()])
  if (lanes.some(x => x.status === 'rejected')) return new Response(null,{ status: 503 })
  return Response.json(stopped ? { ...counters,stopped } : counters,{
    status: stopped ? 503 : 200, headers: { 'Cache-Control': 'no-store' },
  })
}
