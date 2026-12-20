import { bounded } from '../_shared/deadline.ts'
import { hostedProject, validModel } from '../_shared/interview/transport.ts'
import { isPlain } from '../_shared/moderation/normalize.ts'
import {
  photoLabels, reviewPhoto, type PhotoReason, type PhotoRequest, type PhotoSubject,
} from '../_shared/moderation/photo.ts'
import { isLanguage } from '../_shared/region/markets.ts'
import { photoLimit } from '../media/format.ts'

const policy = 'photo.1'
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i
const invalid = () => new Error('INVALID_PHOTO_RESPONSE')
type Action = { op: 'status'; mediaId: string } | { op: 'statuses'; mediaIds: string[] }
  | { op: 'review'; mediaId: string; requestId: string; confirm: true; describe: boolean }
export type PhotoStatus = {
  mediaId: string
  policy: typeof policy
  state: 'UNREVIEWED' | 'PENDING' | 'ALLOW' | 'BLOCK' | 'REVIEW' | 'RETRY'
  reason: PhotoReason | null
  reply: string | null
  description: string | null
  retryAfter: number | null
}
type Step = 'status' | 'statuses' | 'begin' | 'reserve' | 'finish' | 'abort'
export type PhotoService = {
  base: string
  service?: string
  flag?: string
  model?: string
  key?: string
  send: typeof fetch
  step: (step: Step,args: Record<string,unknown>) => Promise<unknown>
}

function id(value: unknown): value is string {
  return typeof value === 'string' && uuid.test(value)
}

export function photoAction(input: unknown): Action | undefined {
  if (!isPlain(input)) return
  const { op,mediaId,mediaIds,requestId,confirm,describe } = input
  const size = Object.keys(input).length
  if (op === 'statuses' && size === 2 && Array.isArray(mediaIds) &&
    mediaIds.length > 0 && mediaIds.length <= 6 && mediaIds.every(id)) {
    const ids = mediaIds.map(value => value.toLowerCase())
    if (new Set(ids).size === ids.length) return { op,mediaIds: ids }
  }
  if (!id(mediaId)) return
  if (op === 'status' && size === 2) return { op,mediaId: mediaId.toLowerCase() }
  if (op === 'review' && size === 5 && id(requestId) && confirm === true && typeof describe === 'boolean') {
    return { op,mediaId: mediaId.toLowerCase(),requestId: requestId.toLowerCase(),confirm,describe }
  }
}

const errors: PhotoReason[] = ['CONTACT','PRIVATE_DATA','PRIVACY','MINOR','EXPLICIT','UNSAFE','INVALID_MEDIA']

function present(value: unknown, mediaId: string): PhotoStatus {
  if (!isPlain(value) || value.mediaId !== mediaId || value.policy !== policy || !isLanguage(value.language)) {
    throw invalid()
  }
  const { state,reason,subject,retryAfter,language } = value
  if (state !== 'UNREVIEWED' && state !== 'PENDING' && state !== 'ALLOW' &&
    state !== 'BLOCK' && state !== 'REVIEW' && state !== 'RETRY') throw invalid()
  if ((state === 'ALLOW' && reason !== 'OK') || (state === 'BLOCK' && !errors.includes(reason as PhotoReason))
    || ((state === 'REVIEW' || state === 'RETRY') && reason !== 'UNCONFIRMED')
    || ((state === 'PENDING' || state === 'UNREVIEWED') && reason !== null)
    || (subject !== null && (typeof subject !== 'string' || state !== 'ALLOW'))) throw invalid()
  if (state === 'PENDING' || state === 'RETRY') {
    if (typeof retryAfter !== 'number' || !Number.isSafeInteger(retryAfter) || retryAfter < 0 || retryAfter > 180) {
      throw invalid()
    }
  } else if (retryAfter !== null) throw invalid()
  const labels = reason === null ? undefined : photoLabels(language,reason as PhotoReason,
    subject === null ? undefined : subject as PhotoSubject,state === 'REVIEW')
  return {
    mediaId,policy,state,reason: reason as PhotoReason | null,
    reply: labels?.reply ?? null,description: labels?.description ?? null,retryAfter,
  }
}

// Upper bounds apply even to chunked responses lacking Content-Length.
async function read(response: Response, limit: number, signal: AbortSignal, exact = false) {
  const header = response.headers.get('content-length')
  const reader = response.body?.getReader()
  if (!reader) throw invalid()
  const stop = () => { void reader.cancel().catch(() => {}) }
  signal.addEventListener('abort',stop,{ once: true })
  try {
    if (signal.aborted || !response.ok || response.redirected ||
      (header !== null && (!/^\d+$/.test(header) || Number(header) > limit ||
        (exact && Number(header) !== limit)))) throw invalid()
    let offset = 0
    const bytes = new Uint8Array(limit)
    while (!signal.aborted) {
      const { done,value } = await reader.read()
      if (done) break
      if (value.length > limit - offset) throw invalid()
      bytes.set(value,offset)
      offset += value.length
    }
    if (signal.aborted || (exact && offset !== limit) || !offset) throw invalid()
    return bytes.subarray(0,offset)
  } finally {
    signal.removeEventListener('abort',stop)
    stop()
  }
}

function enabled(config: PhotoService): boolean {
  return config.flag === 'enabled' && hostedProject(config.base) && new URL(config.base).origin === config.base
    && validModel(config.model) && !!config.key?.trim() && !!config.service?.trim()
}

async function imageBytes(
  config: PhotoService, mediaId: string, length: number, sha256: string, signal: AbortSignal,
) {
  const key = config.service!
  const response = await config.send(config.base + '/storage/v1/object/uskoci-media/' + mediaId + '.jpg',{
    headers: { apikey: key,Authorization: 'Bearer ' + key },
    method: 'GET',redirect: 'error',cache: 'no-store',signal,
  })
  const data = await read(response,length,signal,true)
  if (response.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'image/jpeg') throw invalid()
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256',data))
  const hex = Array.from(hash, byte => byte.toString(16).padStart(2,'0')).join('')
  if (signal.aborted || hex !== sha256) throw invalid()
  return data
}

async function generate(config: PhotoService, payload: PhotoRequest, signal: AbortSignal) {
  const body = JSON.stringify(payload)
  if (signal.aborted || body.length > 7_100_000) throw invalid()
  const url = 'https://generativelanguage.googleapis.com/v1beta/models/' + config.model + ':generateContent'
  const response = await config.send(url,{
    method: 'POST',headers: { 'Content-Type': 'application/json','x-goog-api-key': config.key! },
    body,redirect: 'error',cache: 'no-store',signal,
  })
  const bytes = await read(response,40_960,signal)
  const value: unknown = JSON.parse(new TextDecoder('utf-8',{ fatal: true }).decode(bytes))
  if (!isPlain(value) || 'error' in value) throw invalid()
  return value
}

// No caller-controlled URLs, credentials, owner, prompt, JPEG, digest, model
// or decision. SQL binds the authenticated session again on every transition.
export async function runPhotoReview(
  data: Action, config: PhotoService, signal: AbortSignal,
): Promise<PhotoStatus | { items: PhotoStatus[] }> {
  const step = (phase: Step,args: Record<string,unknown>) => {
    if (signal.aborted) throw invalid()
    return config.step(phase,args)
  }
  if (data.op === 'statuses') {
    const result = await step('statuses',{ mediaIds: data.mediaIds })
    if (!isPlain(result) || !Array.isArray(result.items) || result.items.length > data.mediaIds.length) throw invalid()
    let last = -1
    const items: PhotoStatus[] = []
    for (const row of result.items as unknown[]) {
      if (!isPlain(row) || !id(row.mediaId)) throw invalid()
      const position = data.mediaIds.indexOf(row.mediaId)
      if (position <= last) throw invalid()
      last = position
      items.push(present(row,row.mediaId))
    }
    return { items }
  }
  const { mediaId } = data
  const status = async () => present(await step('status',{ mediaId }),mediaId)
  if (data.op === 'status') return status()
  const active = enabled(config)
  const base = { mediaId,policy,requestId: data.requestId }
  const acquired = await step('begin',{
    ...base,confirm: data.confirm,describe: data.describe,model: active ? config.model : '',
  })
  if (!isPlain(acquired) || acquired.state !== 'ACQUIRED') return present(acquired,mediaId)
  const { kind,language,bytes,sha256,lease } = acquired
  if (!active || acquired.policy !== policy || acquired.mediaId !== mediaId ||
    (kind !== 'AVATAR' && kind !== 'TASK_PHOTO') || (kind === 'AVATAR' && data.describe) ||
    !isLanguage(language) || !id(lease) || typeof sha256 !== 'string' || !/^[a-f0-9]{64}$/.test(sha256)
    || typeof bytes !== 'number' || !Number.isSafeInteger(bytes) || bytes < 16 || bytes > photoLimit) throw invalid()

  const claim = { ...base,lease,sha256 }
  const abort = async (reason?: 'INVALID_MEDIA') =>
    present(await step('abort',{ ...claim,...(reason && { reason }) }),mediaId)
  let jpeg: Uint8Array
  try {
    jpeg = await bounded(signal,6500,s => imageBytes(config,mediaId,bytes,sha256,s))
  } catch {
    return abort()
  }

  // reviewPhoto handles malformed replies and provider errors. Keep an
  // independent record of whether a call was reserved and received. Unknown
  // outcomes must never make another paid call during this invocation.
  let reserved = false
  let denied = false
  let received = false
  let rpcError: unknown
  const result = await reviewPhoto({ kind,language,jpeg,describe: data.describe },async payload => {
    if (reserved || denied) throw invalid()
    try {
      const answer = await step('reserve',{ ...claim,model: config.model })
      if (!isPlain(answer) || typeof answer.allowed !== 'boolean') throw invalid()
      reserved = answer.allowed
      denied = !reserved
    } catch (error) {
      rpcError = error
      throw invalid()
    }
    if (!reserved) throw invalid()
    const output = await bounded(signal,20_000,s => generate(config,payload,s))
    received = true
    return output
  })
  if (rpcError) throw rpcError
  if (denied) return status()
  if (!reserved || !received) return abort(!reserved && result.reason === 'INVALID_MEDIA' ? 'INVALID_MEDIA' : undefined)
  return present(await step('finish',{
    ...claim,decision: result.decision,reason: result.reason,
    ...(result.subject && { subject: result.subject }),...(result.usage && { usage: result.usage }),
  }),mediaId)
}
