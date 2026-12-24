import { fetch } from 'expo/fetch'
import { backend, build } from './client'
import { requestInterview } from './interview-stream.ts'
import { Failure, type Params } from './rpc'

type Endpoint='interview' | 'questions' | 'geo' | 'photo-review'

async function reject(name:Endpoint,res?:Pick<Response,'status'|'json'>):Promise<never> {
  if (res?.status === 401) throw new Failure('SESSION_EXPIRED')
  if (name === 'geo' && res?.status === 503) throw new Failure('GEO_RETRY',true)
  // The interview may already be committed behind a gateway timeout or
  // client disconnect. Keep the request ID for a read-only status check.
  if (name === 'interview' && (res?.status === 408 || res?.status === 499)) throw new Failure('NETWORK',true)
  if (!res?.status || res.status >= 500) throw new Failure('NETWORK',true)
  const detail = await res.json().catch(() => null)
  if (typeof detail?.error === 'string' && /^[A-Z_]{2,48}$/.test(detail.error)) throw new Failure(detail.error)
  if (name === 'interview' && res.status === 429) throw new Failure('TOO_FAST')
  throw new Failure('UNAVAILABLE')
}

export async function interview<T>(payload:Params,token:string,preview:(text:string)=>void):Promise<T> {
  const reply=await requestInterview(fetch,build,payload,token,preview)
  if (reply.type==='error') return reject('interview',{status:reply.status,json:async()=>reply.value})
  if (reply.value==null) throw new Failure('NETWORK',true)
  return reply.value as T
}

export async function invoke<T>(name:Endpoint, payload: Params, accessToken?:string, signal?:AbortSignal) {
  const { data,error } = await backend().functions.invoke(name,{ body: payload,
    ...(signal && {signal}),
    ...(accessToken ? {headers:{Authorization:'Bearer '+accessToken}} : {}) })
  if (error) return reject(name,error.context)
  if (data == null) throw new Failure('NETWORK', true)
  return data as T
}
