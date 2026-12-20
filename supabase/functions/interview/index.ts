import { failure, inputObject, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { runInterview, validFocus, type Catalog, type InterviewInput } from '../_shared/interview/index.ts'
import { hostedProject, modelTransport } from '../_shared/interview/transport.ts'

let cache: Catalog | undefined
type Turn = InterviewInput & {
  state: string
  history: NonNullable<InterviewInput['history']>
  draft?: unknown
}

Deno.serve(async req => {
  try {
    const data = await inputObject(req)
    const { requestId, draftId, role, version, text, focus } = data
    if (typeof requestId !== 'string' || !uuidPattern.test(requestId) ||
        typeof draftId !== 'string' || !uuidPattern.test(draftId) ||
        (role !== 'NEED' && role !== 'WORKER') || typeof text !== 'string' ||
        text.length > 8192 || !text.trim() || typeof version !== 'number' ||
        !Number.isSafeInteger(version) || version < 0 || version > 2_000_000 ||
        (focus != null && (version === 0 || !validFocus(focus, role)))) {
      throw new PublicFault('INVALID_INPUT')
    }
    const session = await verifiedSession(req)
    const step = <T>(phase: string, extra: Record<string, unknown> = {}) => privilegedRpc<T>(
      'uskoci_interview_step', { ...session, step: phase, args: { requestId, draftId, ...extra } },
    )
    const known = cache
    const started = await step<Turn>('begin', { version, role, text: text.trim(), catalogVersion: known?.version,
      ...(focus != null ? { focus } : {}) })
    if (started.state !== 'ACQUIRED') return json(started)
    const catalog = started.catalog ?? known
    if (catalog && (!cache || cache.version < catalog.version)) cache = catalog
    let result
    try {
      if (!catalog) throw new Error('CATALOG_UNAVAILABLE')
      if (focus != null && !validFocus(started.focus, started.role, started.facts)) throw new Error('FOCUS_UNAVAILABLE')
      const hosted = hostedProject(Deno.env.get('SUPABASE_URL'))
      result = await runInterview({
        role: started.role, text: started.text, market: started.market, language: started.language,
        timeZone: started.timeZone, currency: started.currency, now: started.now, facts: started.facts,
        history: started.history.flat(), catalog, focus: started.focus,
      }, hosted ? modelTransport(Deno.env.get('GEMINI_API_KEY'), Deno.env.get('USKOCI_INTERVIEW_MODEL'),
        async (model, reserve) => (await step<{ allowed: boolean }>('reserve', { model, reserve })).allowed) : undefined)
    } catch {
      await step('fail').catch(() => {})
      throw new PublicFault('INTERVIEW_INTERRUPTED', 503)
    }
    // If saving returns an indeterminate network result, never re-run the
    // provider call. The client can check this same requestId after reconnecting.
    return json(await step('finish', { result }))
  } catch (error) { return failure(error) }
})
