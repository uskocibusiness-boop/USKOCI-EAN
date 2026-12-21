import type { GeminiTransport } from './types.ts'

export function hostedModelEnabled(flag: string | undefined, origin: string | undefined): boolean {
  return flag === 'enabled' && hostedProject(origin)
}

export function hostedProject(origin: string | undefined): boolean {
  if (!origin) return false
  try {
    const url = new URL(origin)
    return url.protocol === 'https:' && /^[a-z0-9-]+\.supabase\.co$/.test(url.hostname)
  } catch { return false }
}

export function validModel(model?: string): model is string {
  return !!model && /^gemini-[a-z0-9.-]{2,55}$/.test(model)
}

export class ModelTimeout extends Error {
  readonly section: 'headers' | 'body'
  constructor(section: 'headers' | 'body') {
    super('MODEL_TIMEOUT')
    this.section = section
  }
}

export async function sendToModel(
  key: string, model: string, body: string, send: typeof fetch = fetch, signal?: AbortSignal,
): Promise<unknown> {
  if (!key || !validModel(model)) throw new Error('MODEL_UNAVAILABLE')
  const timeout = AbortSignal.timeout(23_000)
  const until = signal ? AbortSignal.any([signal, timeout]) : timeout
  until.throwIfAborted()
  let section: 'headers' | 'body' = 'headers'
  // A single deadline spans both phases, even if the body reader does not
  // immediately reject on abort. Only our own deadline means MODEL_TIMEOUT.
  let stop!: () => void
  const stopped = new Promise<never>((_,reject) => {
    stop = () => reject(until.reason)
    until.addEventListener('abort',stop,{once:true})
  })
  async function request() {
    const response = await send('https://generativelanguage.googleapis.com/v1beta/models/' + model + ':generateContent', {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key }, body,
      redirect: 'error', signal: until,
    })
    if (until.aborted || !response.ok) {
      void response.body?.cancel().catch(()=>{})
      until.throwIfAborted()
      // Never log provider bodies, user text or authenticated URLs.
      console.warn(JSON.stringify({ event:'model_http', status:response.status }))
      throw new Error('MODEL_UNAVAILABLE')
    }
    section = 'body'
    return response.json()
  }
  try {
    return await Promise.race([request(),stopped])
  } catch (error) {
    if (timeout.aborted && until.reason === timeout.reason) throw new ModelTimeout(section)
    throw error
  } finally {
    until.removeEventListener('abort',stop)
  }
}

// Every new user turn requires one approved provider request. Recovery
// looks up the same receipt and cannot resubmit this transport.
/** Same conservative byte ceiling used for the Lab reservation. The database
 * remains authoritative for actual per-turn and daily allowances. */
export const turnCeiling = 42_000
const bytes = new TextEncoder()
export function reservationSize(body:string, maxOutput:number, imageCount = 0) {
  // Base64 is a transport encoding. Reserve image tokens separately.
  return bytes.encode(body).length + maxOutput + 512 + imageCount * 1200
}

// The JSON wire format counts every UTF-8 byte as a token. When it alone
// would refuse a legitimate long turn, count just the fixed public prefix.
// No user text, addresses, history, images or keys are ever kept in this map.
const prefixCounts=new Map<string,Promise<number>>()
function countPrefix(key:string,model:string,prefix:string,send:typeof fetch) {
  const id=model+'\n'+prefix
  const known=prefixCounts.get(id)
  if (known) return known
  const result=(async()=>{
    const response=await send('https://generativelanguage.googleapis.com/v1beta/models/'+model+':countTokens',{
      method:'POST',headers:{'Content-Type':'application/json','x-goog-api-key':key},
      body:JSON.stringify({contents:[{role:'user',parts:[{text:prefix}]}]}),
      redirect:'error',signal:AbortSignal.timeout(4000),
    })
    if (!response.ok) throw Error('MODEL_UNAVAILABLE')
    const n=(await response.json())?.totalTokens
    if (!Number.isSafeInteger(n) || n<1) throw Error('MODEL_UNAVAILABLE')
    return n as number
  })()
  if (prefixCounts.size>=2) prefixCounts.delete(prefixCounts.keys().next().value as string)
  prefixCounts.set(id,result)
  void result.catch(()=>{if(prefixCounts.get(id)===result) prefixCounts.delete(id)})
  return result
}

export function modelTransport(
  key: string | undefined, model: string | undefined,
  reserve: (model: string, tokens: number) => Promise<boolean>,
  send: typeof fetch = fetch,
  images: readonly {mimeType:'image/jpeg'; data:string}[] = [],
): GeminiTransport | undefined {
  if (!key || !validModel(model)) return undefined
  let sent = false
  return async request => {
    if (sent) throw new Error('ALREADY_SENT')
    sent = true
    const textOnly = JSON.stringify(request)
    let ceiling = reservationSize(textOnly,request.generationConfig.maxOutputTokens,images.length)
    if (images.length > 6) throw new Error('MESSAGE_SIZE')
    if (ceiling>turnCeiling) {
      const prefix=request.systemInstruction.parts[0]?.text ?? ''
      const remaining=ceiling-bytes.encode(prefix).length
      if (!prefix || remaining>=turnCeiling) throw Error('MESSAGE_SIZE')
      // All variable input remains conservatively charged by bytes, with
      // the same image budget, output allowance and wire overhead.
      ceiling=remaining+await countPrefix(key,model,prefix,send)
      if (ceiling>turnCeiling) throw Error('MESSAGE_SIZE')
    }
    const body = !images.length ? textOnly : JSON.stringify({
      ...request, contents:[{role:'user',parts:[
        ...images.map(({mimeType,data}) => ({inlineData:{mimeType,data}})),
        ...request.contents[0]!.parts,
      ]}],
    })
    if (body.length > 19_500_000) throw new Error('MEDIA_SIZE')
    if (!await reserve(model, ceiling)) throw new Error('MODEL_BUDGET')
    return sendToModel(key, model, body, send)
  }
}
