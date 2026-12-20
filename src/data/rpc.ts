import { randomUUID } from 'expo-crypto'
import { backend } from './client'
import type { MarketPolicy, Receipt } from './models'

export type Params = Record<string, unknown>

export class Failure extends Error {
  constructor(readonly code: string, readonly uncertain = false) { super(code) }
}

export async function marketsForSignup(signal?: AbortSignal): Promise<MarketPolicy[]> {
  const request = backend().rpc('uskoci_markets')
  if (signal) request.abortSignal(signal)
  const { data, error } = await request
  if (error) throw new Failure('NETWORK')
  return data
}

function reject(error: {code: string; message: string}, status: number): never {
  if (!status || status >= 500) throw new Failure('NETWORK', true)
  if (status === 401 || error.code === 'PGRST301') throw new Failure('SESSION_EXPIRED')
  if (error.code === 'P0001' && /^[A-Z_]{2,48}$/.test(error.message)) throw new Failure(error.message)
  throw new Failure('UNAVAILABLE')
}

export async function read<T>(op: string, body: Params = {}, signal?: AbortSignal): Promise<T> {
  const request = backend().rpc('uskoci_read', { op, body })
  if (signal) request.abortSignal(signal)
  const { data, error, status } = await request
  if (error) reject(error, status)
  return data as T
}

// Generate a fresh identifier per intention. Retain it on an unclear outcome.
// The same receipt is safe to replay, including after a response was lost.
export async function commit<T extends Receipt = Receipt>(op: string, body: Params, requestId = randomUUID()): Promise<T> {
  const { data, error, status } = await backend().rpc('uskoci_commit', { op, body, request_id: requestId })
  if (error) reject(error, status)
  return data as T
}
