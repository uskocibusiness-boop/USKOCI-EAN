import { failure, inputObject, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { runInterview, type Catalog, type GeminiTransport, type InterviewInput } from '../_shared/interview/index.ts'

let cache: Catalog | undefined
type Turn = InterviewInput & {
  state: string
  history: NonNullable<InterviewInput['history']>
  draft?: unknown
}

// Only an ambiguous turn invokes this transport. A model must be enabled on
// this host AND approved, with token limits, in this database.
function transport(reserve: (model: string, tokens: number) => Promise<boolean>): GeminiTransport | undefined {
  const key = Deno.env.get('GEMINI_API_KEY')
  const model = Deno.env.get('USKOCI_INTERVIEW_MODEL')
  if (!key || !model || !/^gemini-[a-z0-9.-]{2,55}$/.test(model)) return undefined
  let sent = false
  return async request => {
    if (sent) throw new Error('ALREADY_SENT')
    const body = JSON.stringify(request)
    const ceiling = new TextEncoder().encode(body).length + request.generationConfig.maxOutputTokens + 512
    if (!await reserve(model, ceiling)) throw new Error('LOCAL_ONLY')
    sent = true
    const response = await fetch('https://generativelanguage.googleapis.com/v1beta/models/' + model + ':generateContent', {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key }, body,
      redirect: 'error', signal: AbortSignal.timeout(23_000),
    })
    if (!response.ok) throw new Error('MODEL_UNAVAILABLE')
    return response.json()
  }
}

Deno.serve(async req => {
  try {
    const data = await inputObject(req)
    const { requestId, draftId, role, version, text } = data
    if (typeof requestId !== 'string' || !uuidPattern.test(requestId) ||
        typeof draftId !== 'string' || !uuidPattern.test(draftId) ||
        (role !== 'NEED' && role !== 'WORKER') || typeof text !== 'string' ||
        text.length > 8192 || !text.trim() || typeof version !== 'number' ||
        !Number.isSafeInteger(version) || version < 0 || version > 2_000_000) {
      throw new PublicFault('INVALID_INPUT')
    }
    const session = await verifiedSession(req)
    const step = <T>(phase: string, extra: Record<string, unknown> = {}) => privilegedRpc<T>(
      'uskoci_interview_step', { ...session, step: phase, args: { requestId, draftId, ...extra } },
    )
    const known = cache
    const started = await step<Turn>('begin', { version, role, text: text.trim(), catalogVersion: known?.version })
    if (started.state !== 'ACQUIRED') return json(started)
    const catalog = started.catalog ?? known
    if (catalog && (!cache || cache.version < catalog.version)) cache = catalog
    let result
    try {
      if (!catalog) throw new Error('CATALOG_UNAVAILABLE')
      result = await runInterview({
        role: started.role, text: started.text, market: started.market, language: started.language,
        timeZone: started.timeZone, currency: started.currency, now: started.now, facts: started.facts,
        history: started.history.flat(), catalog,
      }, transport(async (model, reserve) => (await step<{ allowed: boolean }>('reserve', { model, reserve })).allowed))
    } catch {
      await step('fail').catch(() => {})
      throw new PublicFault('INTERVIEW_INTERRUPTED', 503)
    }
    // If saving returns an indeterminate network result, never re-run the
    // provider call. The client can check this same requestId after reconnecting.
    return json(await step('finish', { result }))
  } catch (error) { return failure(error) }
})
