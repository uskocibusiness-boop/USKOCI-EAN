import { rawBody } from '../_shared/body.ts'
import { authorized } from '../_shared/job.ts'
import { alertCopy, type AlertSummary, type Preview } from '../_shared/alert-copy.ts'
import { bounded } from '../_shared/deadline.ts'

// Each authorized event has its own lease, preview level and destination.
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
type Mode = 'send' | 'receipt'
type ProviderStop = 'CREDENTIALS' | 'RATE_LIMIT'

// Only a deliberate server setting may omit the Expo header. Never retry
// under another policy following a refusal or an uncertain response.
const standardExpo = Symbol('standardExpo')
type ExpoAccess = string | typeof standardExpo

function validCredential(value: unknown): value is string {
  return typeof value === 'string' && value.length > 0 && !/[^\x21-\x7e]/.test(value)
}

function expoAccess(config: WorkerConfig): ExpoAccess | undefined {
  if (config.expoAuth === 'standard') return config.access === '' ? standardExpo : undefined
  if (config.expoAuth !== undefined && config.expoAuth !== 'token') return undefined
  return validCredential(config.access) ? config.access : undefined
}

const batchSize = 100
const sendIntervalMs = 250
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

function leased(job: Lease) {
  return !!job && typeof job.eventId === 'string' && uuid.test(job.eventId)
    && typeof job.lease === 'string' && uuid.test(job.lease)
}

function duplicates(values: string[]) {
  const seen = new Set<string>()
  const repeated = new Set<string>()
  for (const key of values) {
    if (seen.has(key)) repeated.add(key)
    seen.add(key)
  }
  return repeated
}

type TransportOptions = {
  parent?: AbortSignal; timeoutMs?: number
  stop?: (reason: ProviderStop) => void
  sending?: () => void
}

// SQL result indices include invalid inputs. Expo's indices only include
// submitted envelopes. Never let a local rejection shift someone else's ticket.
export async function transport(
  action: Mode, jobs: readonly Task[], access: ExpoAccess, network: typeof fetch, options: TransportOptions = {},
): Promise<Outcome[]> {
  const check = action === 'receipt'
  const fallback: Outcome[] = jobs.map(() => ({ result: check ? 'PENDING' : 'UNCERTAIN' }))
  if ((access !== standardExpo && !validCredential(access)) || jobs.length > batchSize) return fallback
  const positions: number[] = []
  const messages: ReturnType<typeof envelope>[] = []
  const ids: string[] = []
  const repeated = duplicates(jobs.map(job => job?.eventId))
  for (const [index,job] of jobs.entries()) {
    if (!leased(job) || repeated.has(job.eventId)) continue
    if (check) {
      if (!('ticket' in job) || 'token' in job || typeof job.ticket !== 'string' || !ticketId.test(job.ticket)) continue
      ids.push(job.ticket)
    } else {
      if ('ticket' in job) continue
      if (typeof job.token !== 'string' || !/^Expo(nent)?PushToken\[[a-zA-Z0-9_-]{12,180}\]$/.test(job.token)
        || !Number.isInteger(job.ttl) || job.ttl <= 0 || job.ttl > 21600) {
        fallback[index] = { result: 'REJECTED' }
        continue
      }
      messages.push(envelope(job))
    }
    positions.push(index)
  }
  if (!positions.length) return fallback
  try {
    return await bounded(options.parent, Math.min(options.timeoutMs ?? 10_000,10_000), deliver)
  } catch {
    // No transport retry. A lost send response may mean Expo accepted every item.
    return fallback
  }

  async function deliver(signal: AbortSignal): Promise<Outcome[]> {
    const body = JSON.stringify(check ? { ids } : messages)
    if (!check) options.sending?.()
    const response = await network(endpoint + (check ? 'getReceipts' : 'send'), {
      method: 'POST', redirect: 'error', signal, body,
      headers: {
        ...(access === standardExpo ? {} : { Authorization: 'Bearer ' + access }),
        'Content-Type': 'application/json', Accept: 'application/json',
      },
    })
    const reports = fallback.slice()
    if (!response.ok) {
      const reason = response.status === 429 ? 'RATE_LIMIT'
        : response.status === 401 || response.status === 403 ? 'CREDENTIALS' : undefined
      if (reason) options.stop?.(reason)
      if (response.body) void response.body.cancel().catch(() => {})
      if (!check && (reason || response.status === 400)) {
        for (const index of positions) reports[index] = { result: reason ?? 'REJECTED' }
      }
      return reports
    }
    const result = await response.json()
    if (result?.errors?.length) return fallback
    const data = result?.data
    let entries: ExpoResult[]
    if (check) {
      if (!data || typeof data !== 'object' || Array.isArray(data)) return fallback
      const duplicateIds = duplicates(ids)
      entries = ids.map(id => !duplicateIds.has(id) && Object.hasOwn(data,id) ? data[id] : undefined)
    } else {
      entries = Array.isArray(data) ? data : [data]
      // One missing or extra item makes every positional association unsafe.
      if (entries.length !== positions.length) return fallback
    }
    const duplicateTickets = duplicates(entries.flatMap(item =>
      item?.status === 'ok' && typeof item.id === 'string' ? [item.id] : []))
    positions.forEach((index,i) => {
      const item = entries[i]
      if (item?.status === 'error') reports[index] = refusal(item.details?.error)
      else if (item?.status === 'ok') {
        if (check) reports[index] = { result: 'PROVIDER_ACCEPTED' }
        else if (typeof item.id === 'string' && ticketId.test(item.id) && !duplicateTickets.has(item.id)) {
          reports[index] = { result: 'TICKET', ticket: item.id }
        }
      }
    })
    return reports
  }
}

export type WorkerConfig = {
  enabled: boolean
  base: string
  service: string
  expoAuth?: string
  access: string
  secret: string
  network: typeof fetch
  budgetMs?: number
}

// This job drains shared queues. A caller asking for a particular device
// or receipt must never accidentally start a global pass.
async function emptyJob(request: Request) {
  if (new URL(request.url).search) return false
  try {
    const data = await rawBody(request, 2, 1000)
    return data === '' || data === '{}'
  } catch {
    return false
  }
}

export async function worker(request: Request, config: WorkerConfig) {
  if (request.method !== 'POST') return new Response(null,{ status: 405 })
  if (config.enabled !== true) return new Response(null,{ status: 404 })
  if (!await authorized(request.headers.get('x-uskoci-job') ?? '',config.secret)) {
    return new Response(null,{ status: 403 })
  }
  if (!await emptyJob(request)) return new Response(null,{ status: 400 })
  const access = expoAccess(config)
  if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(config.base) || !validCredential(config.service) || !access) {
    return new Response(null,{ status: 503 })
  }
  const budget = Math.min(config.budgetMs ?? 35_000, 35_000)
  try {
    return await bounded(request.signal, budget, signal => dispatch(config, signal, budget, access))
  } catch {
    return new Response(null,{ status: 503 })
  }
}

async function dispatch(config: WorkerConfig, parent: AbortSignal, budget: number, access: ExpoAccess) {
  const end = performance.now() + budget
  const scaled = (ms:number) => Math.floor(ms * budget / 35_000)
  const remaining = () => Math.floor(end - performance.now()) - scaled(250)
  const queueMs = scaled(6000)
  const deliveryMs = scaled(10_000)
  // A late batch still gets at least 4s to claim, 5s for the provider and
  // 3s per acknowledgement. Earlier calls can draw on the unused budget.
  const ack = scaled(3000)
  const afterClaim = scaled(5000) + 2 * ack
  const reserve = scaled(4000) + afterClaim
  const rpc = (action: string, fields: Record<string,unknown>, keep: number) =>
    bounded(parent,Math.min(queueMs,remaining()-keep),async signal => {
      const response = await config.network(config.base + '/rest/v1/rpc/uskoci_push_service',{
        method: 'POST', redirect: 'error', signal,
        headers: { apikey: config.service, Authorization: 'Bearer ' + config.service, 'Content-Type': 'application/json' },
        body: JSON.stringify({ action, body: fields }),
      })
      if (!response.ok) {
        if (response.body) void response.body.cancel().catch(() => {})
        throw new Error('QUEUE_UNAVAILABLE')
      }
      const rows = await response.json()
      if (!Array.isArray(rows) || rows.length > batchSize) throw new Error('INVALID_BATCH')
      return rows
    })

  const counters = { tickets: 0, receipts: 0, skipped: 0, deferred: 0 }
  let credentialErrors = 0
  let stopped: ProviderStop | undefined
  let failed = false
  const stop = (reason: ProviderStop) => { stopped ??= reason }
  async function settle(jobs: Task[], reports: Outcome[]) {
    const items = jobs.map(({ eventId,lease },index) => ({ eventId,lease,...reports[index] }))
    const finish = async (keep: number) => {
      const rows = await rpc('finish_batch',{ items },keep)
      if (rows.length !== items.length || rows.some(row => typeof row?.recorded !== 'boolean')) {
        throw new Error('INVALID_ACK')
      }
      return rows
    }
    // Repeating this same acknowledgement cannot submit to Expo. A stale
    // lease counts as deferred, even if the first response was merely lost.
    let confirmations
    try { confirmations = await finish(ack) }
    catch { confirmations = await finish(0) }
    reports.forEach(({ result },index) => {
      if (result === 'CREDENTIALS') credentialErrors++
      if (!confirmations[index].recorded) counters.deferred++
      else if (result === 'TICKET') counters.tickets++
      else if (result === 'PROVIDER_ACCEPTED') counters.receipts++
      else counters.deferred++
    })
  }

  // One paced sender per invocation. Wait before asking SQL to authorize
  // the next group, never with a group of device tokens waiting to be sent.
  async function lane(action: Mode) {
    const check = action === 'receipt'
    let nextSend = 0
    for (let batch = 0; batch < (check ? 12 : 10); batch++) {
      while (nextSend > performance.now()) {
        const delay = Math.ceil(nextSend - performance.now())
        if (stopped || failed || parent.aborted || remaining() < reserve + delay) return
        await new Promise(resolve => setTimeout(resolve,delay))
      }
      if (stopped || failed || parent.aborted || remaining() < reserve) return
      const started = performance.now()
      const rows = await rpc(action + '_batch',{ limit: batchSize },afterClaim)
      if (!rows.length || parent.aborted) return
      const jobs: Task[] = []
      for (const row of rows) {
        if (row?.skipped === true) { counters.skipped++; continue }
        if (!leased(row)) { failed = true; continue }
        if (!check && Number.isInteger(row.ttl) && row.ttl > 0 && row.ttl <= 21600) {
          // A slow SQL claim should not extend a short business deadline.
          row.ttl -= Math.floor((performance.now()-started)/1000)
        }
        jobs.push(row)
      }
      if (jobs.length) {
        const reports = await transport(action,jobs,access,config.network,{
          parent, timeoutMs: Math.min(deliveryMs,remaining()-2*ack), stop,
          sending: () => { nextSend = performance.now() + sendIntervalMs },
        })
        await settle(jobs,reports)
        // A lost response for an entire batch must not consume the remaining
        // queue on the same failing connection. Receipts remain safe to poll.
        if (!check && reports.some(x => x.result === 'UNCERTAIN') &&
            reports.every(x => x.result === 'UNCERTAIN' || x.result === 'REJECTED')) return
      }
      // A short send batch can still leave quiet events due for reconsideration.
      if (check && rows.length < batchSize) return
    }
  }
  const failure = () => { failed = true }
  await Promise.all([lane('send').catch(failure),lane('receipt').catch(failure)])
  if (failed) return new Response(null,{ status: 503 })
  // A ticket-level provider refusal may arrive inside HTTP 200 alongside
  // successes for a different platform. Surface it without dropping those sends.
  const counts = credentialErrors && !stopped ? { ...counters,credentialErrors } : counters
  return Response.json(stopped ? { ...counts,stopped } : counts,{
    status: stopped ? 503 : 200, headers: { 'Cache-Control': 'no-store' },
  })
}
