import { randomUUID } from 'expo-crypto'
import { backend } from './client'
import { authorizeAccount, type AccountIntent } from './account-action.ts'
import { sendMessageRpc, type MessageIntent } from './message-send.ts'
import type { MarketPolicy, Receipt } from './models'

export type Params = Record<string, unknown>

export class Failure extends Error {
  constructor(readonly code: string, readonly uncertain = false,
    readonly poolRetry?: { delay: number; until: number }) { super(code) }
}

export async function marketsForSignup(signal?: AbortSignal): Promise<MarketPolicy[]> {
  const request = backend().rpc('uskoci_markets')
  if (signal) request.abortSignal(signal)
  const { data, error } = await request
  if (error) throw new Failure('NETWORK')
  return data
}

function reject(error: {code: string; message: string}, status: number): never {
  // A proxy timeout or disconnect does not tell us whether SQL committed.
  // Keep the receipt key on writes and the paused editor on failed reads.
  if (!status || status === 408 || status === 499 || status >= 500) throw new Failure('NETWORK', true)
  if (status === 401 || error.code === 'PGRST301') throw new Failure('SESSION_EXPIRED')
  if (error.code === 'P0001' && /^[A-Z_]{2,48}$/.test(error.message)) throw new Failure(error.message)
  throw new Failure('UNAVAILABLE')
}

export async function read<T>(op: string, body: Params = {}, signal?: AbortSignal): Promise<T> {
  const request = backend().rpc('uskoci_read', { op, body })
  if (signal) request.abortSignal(signal)
  const { data, error, status } = await request
  if (status === 504 && error?.code === 'PGRST003') {
    // Spread the one existing Query retry around its original 1 s mean.
    // An imperative read, an Edge call and a write do not retry here.
    const delay = 250 + Math.floor(Math.random() * 1501)
    throw new Failure('NETWORK', true, { delay, until: performance.now() + delay })
  }
  if (error) reject(error, status)
  return data as T
}

// Generate a fresh identifier per intention. Retain it on an unclear outcome.
// The same receipt is safe to replay, including after a response was lost.
export async function commit<T extends Receipt = Receipt>(
  op: string, body: Params, requestId = randomUUID(), accessToken?: string,
): Promise<T> {
  const request = backend().rpc('uskoci_commit', { op, body, request_id: requestId })
  if (accessToken) request.setHeader('Authorization','Bearer '+accessToken)
  const { data, error, status } = await request
  if (error) reject(error, status)
  return data as T
}

export async function commitMessage<T extends Receipt>(body:Params, requestId:string, intent:MessageIntent): Promise<T> {
  const client = backend()
  const reply = await sendMessageRpc(body,requestId,intent,async () => {
    const {data,error} = await client.auth.getSession()
    return error ? null : data.session
  }, params => client.rpc('uskoci_commit',params))
  if (!reply) throw new Failure('ACCOUNT_CHANGED')
  if (reply.error) reject(reply.error,reply.status)
  if (typeof reply.data?.id !== 'string' || !reply.data.id.trim() ||
      !Number.isSafeInteger(reply.data.position) || reply.data.position < 1) {
    throw new Failure('NETWORK',true)
  }
  return reply.data as T
}

export async function commitForAccount(
  op: 'account.close' | 'account.export', intent: AccountIntent, requestId: string, signal?: AbortSignal,
): Promise<Receipt> {
  const client = backend()
  const { data: auth, error: problem } = await client.auth.getSession()
  if (problem || !auth.session) throw new Failure('SESSION_EXPIRED')
  const setup = op === 'account.close' ? intent.unfinished : undefined
  const body = setup ? {confirm:true, unfinished:true, market:setup.market, language:setup.language} : {confirm:true}
  const request = authorizeAccount(auth.session, intent, () =>
    client.rpc('uskoci_commit', { op, body, request_id: requestId }))
  if (!request) throw new Failure('ACCOUNT_CHANGED')
  if (op === 'account.export' && signal) request.abortSignal(signal)
  const { data, error, status } = await request
  if (error) reject(error, status)
  if (typeof data?.id !== 'string' || !data.id || (op === 'account.close' && data.status !== 'CLOSING')) {
    throw new Failure('NETWORK', true)
  }
  return { id: data.id }
}
