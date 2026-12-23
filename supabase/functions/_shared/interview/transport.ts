import { bounded } from '../deadline.ts'
import { isPlain } from '../moderation/normalize.ts'
import { count, usageOf } from '../moderation/provider.ts'
import { readGeminiStream } from './gemini-stream.ts'
import type { GeminiRequest, GeminiTransport } from './types.ts'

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
  key: string, model: string, body: string, send: typeof fetch = fetch, signal?: AbortSignal, timeoutMs = 23_000,
  onText?: (accumulated:string) => void,
): Promise<unknown> {
  if (!key || !validModel(model)) throw new Error('MODEL_UNAVAILABLE')
  const timeout = AbortSignal.timeout(timeoutMs)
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
    const operation=onText ? ':streamGenerateContent?alt=sse' : ':generateContent'
    const response = await send('https://generativelanguage.googleapis.com/v1beta/models/' + model + operation, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key,
        ...(onText && { Accept:'text/event-stream' }) }, body,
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
    return onText ? readGeminiStream(response,until,onText) : response.json()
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

// A slow generation can use spare time within the phone's 50 s request.
// Keep 2 s for transit, 8.5 s for the final database call and, if enabled,
// the shared 4 s map lookup. Other features keep their existing deadline.
export function generationWindow(elapsedMs:number, inlineMap:boolean) {
  return Math.max(0,Math.min(34_000,Math.floor(48_000-elapsedMs-8_500-(inlineMap?4_000:0))))
}

/** Same conservative byte ceiling used for the Lab reservation. The database
 * remains authoritative for actual per-turn and daily allowances. */
export const turnCeiling = 42_000
const bytes = new TextEncoder()
export function reservationSize(body:string, maxOutput:number, imageCount = 0) {
  // Base64 is a transport encoding. Reserve image tokens separately.
  return bytes.encode(body).length + maxOutput + 512 + imageCount * 1200
}

/** Keep the most recent complete exchanges. Never rewrite the current input,
 * confirmed facts or schema. A counted prefix replaces only its raw UTF-8
 * bytes; JSON escaping and all variable data still have their full allowance. */
export function fitHistory(request: GeminiRequest, imageCount = 0, prefixCredit = 0) {
  const pack = (candidate: GeminiRequest) => {
    const text = JSON.stringify(candidate)
    const ceiling = reservationSize(text, candidate.generationConfig.maxOutputTokens, imageCount) - prefixCredit
    return {request:candidate,text,ceiling}
  }
  const fitted = pack(request)
  // Never put earlier images on a new message. Trim whole exchanges,
  // retaining the current input even if the prefix still needs counting.
  let start=0
  const turns=request.contents
  // Each removed item also removes exactly one JSON comma. Avoid
  // serializing the entire catalogue again for every old exchange.
  let ceiling=fitted.ceiling
  while (ceiling>turnCeiling && start<turns.length-1) {
    do {
      ceiling-=bytes.encode(JSON.stringify(turns[start])).length+1
      start++
    } while (start<turns.length-1 && turns[start]?.role==='model')
  }
  return start ? pack({...request,contents:turns.slice(start)}) : fitted
}

// Both measurements share the same two public slots. Do not cache a response,
// a request, credentials, the variable context or private image data.
type PrefixCost = { exact?:number; upper?:number; pending?:Promise<number> }
const prefixCounts=new Map<string,PrefixCost>()
function entryFor(id:string) {
  const known=prefixCounts.get(id)
  if (known) return known
  if (prefixCounts.size>=2) prefixCounts.delete(prefixCounts.keys().next().value as string)
  const entry:PrefixCost={}
  prefixCounts.set(id,entry)
  return entry
}

// promptTokenCount already includes cached tokens. The whole previous prompt
// bounds its static instruction alone. Round up and charge all current variable
// bytes, images and output again. Never infer a model version from an alias.
function observePrompt(model:string,id:string,prefixBytes:number,reserved:number,raw:unknown) {
  if (model!=='gemini-3.6-flash' || !isPlain(raw) || raw.modelVersion!==model ||
      !isPlain(raw.usageMetadata) || prefixCounts.get(id)?.exact!==undefined) return
  const usage=usageOf(raw)
  if (!usage || usage.totalTokenCount>reserved) return
  const cached=raw.usageMetadata.cachedContentTokenCount
  if (cached!==undefined && (!count(cached) || cached>usage.promptTokenCount)) return
  const upper=Math.ceil(usage.promptTokenCount/1024)*1024
  if (upper>=prefixBytes) return
  const entry=entryFor(id)
  entry.upper=Math.min(entry.upper ?? upper,upper)
}

// Only request a count if even the shortest history cannot fit. Concurrent
// callers can await that one bounded operation. A failed count is not cached.
function countPrefix(key:string,model:string,prefix:string,send:typeof fetch) {
  const id=model+'\n'+prefix
  const entry=entryFor(id)
  if (entry.exact!==undefined) return Promise.resolve(entry.exact)
  if (entry.pending) return entry.pending
  const result=bounded(undefined,4000,async signal=>{
    const response=await send('https://generativelanguage.googleapis.com/v1beta/models/'+model+':countTokens',{
      method:'POST',headers:{'Content-Type':'application/json','x-goog-api-key':key},
      body:JSON.stringify({contents:[{role:'user',parts:[{text:prefix}]}]}),
      redirect:'error',signal,
    })
    if (signal.aborted || !response.ok) {
      void response.body?.cancel().catch(()=>{})
      if (!signal.aborted) console.warn(JSON.stringify({event:'model_http',phase:'countTokens',status:response.status}))
      throw Error('MODEL_UNAVAILABLE')
    }
    const n=(await response.json())?.totalTokens
    if (!Number.isSafeInteger(n) || n<1) throw Error('MODEL_UNAVAILABLE')
    return n as number
  }).then(n=>{
    entry.exact=n
    delete entry.upper
    return n
  },()=>{
    if (entry.upper===undefined && prefixCounts.get(id)===entry) prefixCounts.delete(id)
    throw Error('MODEL_UNAVAILABLE')
  }).finally(()=>{delete entry.pending})
  entry.pending=result
  return result
}

// A truncated provider response cannot be JSON-decoded. Measure the shape
// only. Even on a synthetic account, never log text, keys, or thought parts.
export function truncationStats(raw:unknown) {
  if (!isPlain(raw) || !Array.isArray(raw.candidates) || raw.candidates.length!==1) return
  const candidate=raw.candidates[0]
  if (!isPlain(candidate) || candidate.finishReason!=='MAX_TOKENS') return
  const parts=isPlain(candidate.content) && Array.isArray(candidate.content.parts) ? candidate.content.parts : []
  const text=parts.flatMap(p=>isPlain(p) && !p.thought && typeof p.text==='string' ? [p.text] : []).join('')
  let longest=0,reply=0
  // Match each quoted value at most once, including a final unfinished one.
  // Count encoded units. Never salvage a fragment as a proposal.
  for (const m of text.matchAll(/(?:"reply"\s*:\s*)?"(?:[^"\\]|\\[\s\S])*"?/g)) {
    if (m[0].startsWith('"reply"') && m[0].length>7) reply=m[0].length
    longest=Math.max(longest,m[0].length)
  }
  return {units:text.length,whitespace:text.length-text.replace(/\s/g,'').length,longest,reply}
}

export function modelTransport(
  key: string | undefined, model: string | undefined,
  reserve: (model: string, tokens: number) => Promise<boolean>,
  send: typeof fetch = fetch,
  images: readonly {mimeType:'image/jpeg'; data:string}[] = [],
  remainingMs?: () => number,
  onText?: (accumulated:string) => void,
): GeminiTransport | undefined {
  if (!key || !validModel(model)) return undefined
  let sent = false
  return async request => {
    if (sent) throw new Error('ALREADY_SENT')
    sent = true
    if (images.length > 6) throw new Error('MESSAGE_SIZE')
    const prefix=request.systemInstruction.parts[0]?.text ?? ''
    const id=model+'\n'+prefix
    const prefixBytes=bytes.encode(prefix).length
    const known=prefixCounts.get(id)
    const estimate=known?.exact ?? known?.upper ?? prefixBytes
    let fitted=fitHistory(request,images.length,prefixBytes-estimate)
    if (fitted.ceiling>turnCeiling) {
      const minimum=fitted.ceiling-estimate
      if (!prefix || minimum>=turnCeiling || known?.exact!==undefined) throw Error('MESSAGE_SIZE')
      const counted=await countPrefix(key,model,prefix,send)
      if (counted>turnCeiling-minimum) throw Error('MESSAGE_SIZE')
      fitted=fitHistory(request,images.length,prefixBytes-counted)
      if (fitted.ceiling>turnCeiling) throw Error('MESSAGE_SIZE')
    }
    const body = !images.length ? fitted.text : JSON.stringify({
      ...fitted.request, contents:[...fitted.request.contents.slice(0,-1),{role:'user',parts:[
        ...images.map(({mimeType,data}) => ({inlineData:{mimeType,data}})),
        ...fitted.request.contents.at(-1)!.parts,
      ]}],
    })
    if (body.length > 19_500_000) throw new Error('MEDIA_SIZE')
    if (!await reserve(model, fitted.ceiling)) throw new Error('MODEL_BUDGET')
    const response=await sendToModel(key, model, body, send,undefined,remainingMs?.(),onText)
    const truncated=truncationStats(response)
    if (truncated) console.info(JSON.stringify({event:'interview_truncated',...truncated}))
    observePrompt(model,id,prefixBytes,fitted.ceiling,response)
    return response
  }
}
