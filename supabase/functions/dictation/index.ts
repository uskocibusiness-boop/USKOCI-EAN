import { failure, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { sendToModel, hostedModelEnabled } from '../_shared/interview/transport.ts'
import { handleDictation } from './handler.ts'
import { isLanguage } from '../_shared/region/markets.ts'
import { liveBridge, captureSeconds, speechModel, type Meter } from './live.ts'
import type { Config } from './handler.ts'

function keepAlive(task: Promise<void>) {
  const edge = (globalThis as { EdgeRuntime?: { waitUntil(task: Promise<void>): void } }).EdgeRuntime
  edge?.waitUntil(task)
}

async function openSpeech(req: Request, config: Config) {
  const language = req.headers.get('x-dictation-language')
  const requestId = req.headers.get('x-dictation-request') ?? ''
  if (!isLanguage(language) || !uuidPattern.test(requestId) || req.signal.aborted ||
      new URL(req.url).search || req.headers.has('sec-websocket-protocol')) {
    throw new PublicFault('INVALID_INPUT')
  }
  if (!hostedModelEnabled(config.flag, config.origin) || !config.key) {
    throw new PublicFault('DICTATION_UNAVAILABLE',503)
  }
  const session = await verifiedSession(req)
  const call = (step: string, args: Record<string,unknown>) =>
    privilegedRpc<{allowed?:boolean;finished?:boolean}>('uskoci_dictation_step',{...session,step,args})
  const receipt = await call('reserve',{requestId,model:speechModel,seconds:captureSeconds})
  if (receipt.allowed!==true) throw new PublicFault('DICTATION_UNAVAILABLE',409)
  const finish = async (usage?: Meter) =>
    (await call('finish',{requestId,...(usage ? {usage} : {})})).finished===true
  let upstream: WebSocket | undefined
  try {
    req.signal.throwIfAborted()
    const {socket,response} = Deno.upgradeWebSocket(req,{idleTimeout:140})
    // The provider URL is server-only. Never echo/log it or forward browser headers.
    upstream = new WebSocket('wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key=' + encodeURIComponent(config.key))
    liveBridge(socket,upstream,language,finish,keepAlive)
    return response
  } catch {
    try { upstream?.close() } catch { /* never opened */ }
    keepAlive(finish().then(()=>{},()=>{}))
    throw new PublicFault('DICTATION_UNAVAILABLE',503)
  }
}

Deno.serve(async req => {
  try {
    const config = {
      origin: Deno.env.get('SUPABASE_URL'), flag: Deno.env.get('USKOCI_DICTATION_AI'),
      key: Deno.env.get('GEMINI_API_KEY'), model: Deno.env.get('USKOCI_DICTATION_MODEL'),
    }
    if (req.method==='GET' && req.headers.get('upgrade')?.toLowerCase()==='websocket') {
      return await openSpeech(req,config)
    }
    // Older installed versions still send confirmed clips via HTTPS.
    const result = await handleDictation(req, config, uuidPattern, async request => {
      const session = await verifiedSession(request)
      return (step, args) => privilegedRpc('uskoci_dictation_step', { ...session, step, args })
    }, (body, signal) => sendToModel(config.key!,config.model!,body,fetch,signal))
    if ('error' in result) throw new PublicFault(result.error, result.error === 'METHOD' ? 405 :
      result.error === 'INVALID_AUDIO' ? 400 : 409)
    return json(result)
  } catch (error) { return failure(error) }
})
