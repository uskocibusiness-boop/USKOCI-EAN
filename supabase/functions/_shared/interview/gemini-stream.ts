import { isPlain } from '../moderation/normalize.ts'

const maxWire = 512 * 1024
const maxEvent = 128 * 1024
const maxText = 16_384 // Same exclusive limit as responsePayload.

function invalid(): never {
  throw new Error('INCOMPLETE_RESPONSE')
}

/** Each SSE message contains one complete provider envelope. Only the model's
 * text is incremental. Counts before the terminal event are provisional. */
export async function readGeminiStream(response: Response, signal: AbortSignal, onText: (accumulated:string)=>void) {
  const type=response.headers.get('content-type')?.split(';')[0]?.trim().toLowerCase()
  if (response.status!==200 || response.redirected || !response.body || type!=='text/event-stream') {
    void response.body?.cancel().catch(()=>{})
    throw new Error('MODEL_UNAVAILABLE')
  }

  let text='', finishReason:string|undefined, modelVersion:string|undefined
  let usageMetadata:unknown, promptFeedback:Record<string,unknown>|undefined
  let ratings:unknown[]|undefined
  let blocked=false, preview=true
  const emit=()=>{
    // A failed preview cannot cancel or repeat an already paid generation.
    if (preview) try { onText(text) } catch { preview=false }
  }
  const frame=(data:string) => {
    signal.throwIfAborted()
    const value:unknown=JSON.parse(data)
    if (!isPlain(value) || 'error' in value) invalid()
    if (value.modelVersion!==undefined) {
      if (typeof value.modelVersion!=='string' || (modelVersion && value.modelVersion!==modelVersion)) invalid()
      modelVersion=value.modelVersion
    }
    const candidates=value.candidates===undefined ? [] : value.candidates
    if (!Array.isArray(candidates) || candidates.length>1) invalid()
    if (finishReason || promptFeedback?.blockReason) {
      // A usage-only trailer may replace final counters, never append text.
      if (candidates.length || !('usageMetadata' in value) || 'promptFeedback' in value) invalid()
      usageMetadata=value.usageMetadata
      return
    }
    if (value.promptFeedback!==undefined) {
      if (!isPlain(value.promptFeedback)) invalid()
      promptFeedback=value.promptFeedback
    }
    if (promptFeedback?.blockReason) {
      usageMetadata=value.usageMetadata
      return
    }
    if (!candidates.length) {
      if (!('candidates' in value || 'usageMetadata' in value || 'promptFeedback' in value)) invalid()
      return
    }
    const candidate:unknown=candidates[0]
    if (!isPlain(candidate) || (candidate.index!==undefined && candidate.index!==0)) invalid()
    if (candidate.safetyRatings!==undefined) {
      if (!Array.isArray(candidate.safetyRatings)) invalid()
      if (!blocked) ratings=candidate.safetyRatings
      blocked ||= candidate.safetyRatings.some(r=>isPlain(r) && r.blocked===true)
    }
    if (candidate.finishReason!==undefined) {
      if (typeof candidate.finishReason!=='string' || !candidate.finishReason) invalid()
      finishReason=candidate.finishReason
      usageMetadata=value.usageMetadata
    }
    if (blocked || candidate.content===undefined) return
    if (finishReason && finishReason!=='STOP' && finishReason!=='MAX_TOKENS') return
    const content=candidate.content
    if (!isPlain(content) || (content.role!==undefined && content.role!=='model')) invalid()
    if (content.parts===undefined && finishReason) return
    if (!Array.isArray(content.parts)) invalid()
    const before=text.length
    for (const part of content.parts) {
      if (!isPlain(part)) invalid()
      if (part.thought===true) continue
      if ((part.thought!==undefined && part.thought!==false) || typeof part.text!=='string') invalid()
      if (text.length+part.text.length>=maxText) invalid()
      text+=part.text
    }
    // An escaped surrogate pair can straddle two independently parsed events.
    if (finishReason==='MAX_TOKENS' || text.length===before || /[\uD800-\uDBFF]$/.test(text)) return
    if (/[\uD800-\uDFFF]/u.test(text)) invalid()
    // Stream genuine fragments immediately. If the provider buffered the
    // entire object, don't flash it before a separate terminal safety event.
    if (!text.trimEnd().endsWith('}')) emit()
  }

  const reader=response.body.getReader()
  const cancel=()=>{void reader.cancel().catch(()=>{})}
  signal.addEventListener('abort',cancel,{once:true})
  const decoder=new TextDecoder('utf-8',{fatal:true})
  let total=0, line='', data='', cr=false
  const endLine=()=>{
    if (!line) {
      if (data) frame(data)
      data=''
    } else if (line.startsWith('data:')) {
      data+=(data?'\n':'')+line.slice(line[5]===' '?6:5)
    }
    line=''
  }
  try {
    while (true) {
      signal.throwIfAborted()
      const {done,value}=await reader.read()
      signal.throwIfAborted()
      total+=value?.byteLength ?? 0
      if (total>maxWire) invalid()
      const chunk=decoder.decode(value,{stream:!done})
      // CR, LF and CRLF are all valid, including CRLF split across reads.
      let start=0
      for (let i=0;i<chunk.length;i++) {
        const c=chunk[i]
        if (c!=='\n' && c!=='\r') continue
        line+=chunk.slice(start,i)
        if (data.length+line.length>maxEvent) invalid()
        if (!(cr && c==='\n' && !line)) endLine()
        cr=c==='\r'
        start=i+1
      }
      line+=chunk.slice(start)
      if (data.length+line.length>maxEvent) invalid()
      if (done) break
    }
    if (line) endLine()
    if (data) frame(data)
    signal.throwIfAborted()
    if (!finishReason && !promptFeedback?.blockReason) invalid()
    if (finishReason==='STOP' && /[\uD800-\uDFFF]/u.test(text)) invalid()
    const visible=!blocked && text && (finishReason==='STOP' || finishReason==='MAX_TOKENS')
    if (visible && finishReason==='STOP' && text.trimEnd().endsWith('}')) emit()
    return {
      ...(modelVersion!==undefined && {modelVersion}),
      ...(usageMetadata!==undefined && {usageMetadata}),
      ...(promptFeedback && {promptFeedback}),
      candidates:finishReason ? [{
        finishReason,...(ratings && {safetyRatings:ratings}),
        content:{role:'model',parts:visible ? [{text}] : []},
      }] : [],
    }
  } catch {
    // Neither JSON parser diagnostics nor provider error bodies may escape.
    signal.throwIfAborted()
    invalid()
  } finally {
    signal.removeEventListener('abort',cancel)
    cancel()
    reader.releaseLock()
  }
}
