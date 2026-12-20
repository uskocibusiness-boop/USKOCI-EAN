import { failure, inputObject, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { runInterview, validFocus, InterviewCatalog, type Usage, type InterviewInput } from '../_shared/interview/index.ts'
import { processGeo } from '../_shared/places/geo.ts'
import { GeoFault } from '../_shared/places/geo-provider.ts'
import { hostedProject, modelTransport } from '../_shared/interview/transport.ts'

const cache = new InterviewCatalog()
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
    const known = cache.latest
    const started = await step<Turn>('begin', { version, role, text: text.trim(), catalogVersion: known?.version,
      ...(focus != null ? { focus } : {}) })
    if (started.state !== 'ACQUIRED') return json(started)
    let result
    let replyUsage: Usage | undefined
    try {
      const catalog = cache.bind(known, started.catalog)
      if (focus != null && !validFocus(started.focus, started.role, started.facts)) throw new Error('FOCUS_UNAVAILABLE')
      const hosted = hostedProject(Deno.env.get('SUPABASE_URL'))
      const mapEnabled = role === 'NEED' && data.locationAllowed === true
      let searchSignal: AbortSignal | undefined
      result = await runInterview({
        requestId, locationAllowed:mapEnabled, offerAddress:role==='NEED' && data.offerAddress===true,
        role: started.role, text: started.text, market: started.market, language: started.language,
        timeZone: started.timeZone, currency: started.currency, now: started.now, facts: started.facts,
        history: started.history.flat(), catalog, focus: started.focus,
        businessEnabled: started.businessEnabled, confirmedPlaces: started.confirmedPlaces,
        photoCount: started.photoCount, selectedPhotoCount: started.selectedPhotoCount,
      }, hosted ? modelTransport(Deno.env.get('GEMINI_API_KEY'), Deno.env.get('USKOCI_INTERVIEW_MODEL'),
        async (model, reserve) => (await step<{ allowed: boolean }>('reserve', { model, reserve })).allowed) : undefined,
      usage => { replyUsage = usage }, mapEnabled && data.inlineLookup === true ? async query => {
        // One shared deadline for all stops. A map outage never loses a paid turn.
        searchSignal ??= AbortSignal.any([req.signal,AbortSignal.timeout(4_000)])
        try {
          const found = await processGeo({mode:'SEARCH',text:query,confirm:true,inline:true},
            (step,args)=>privilegedRpc('uskoci_geo_step',{...session,step,args}),{
              enabled:Deno.env.get('USKOCI_GEO'),token:Deno.env.get('LOCATIONIQ_ACCESS_TOKEN'),
              signal:searchSignal,transport:fetch,
            })
          if (!('candidates' in found)) return 'unavailable'
          if (found.candidates.length>1) return 'several'
          if (!found.verified) return 'missing'
          const {latitude,longitude,placeId,resolutionId,city,area,privateLabel} = found.verified
          return {latitude,longitude,placeId,resolutionId,city,area,privateLabel}
        } catch (error) {
          return error instanceof GeoFault && error.code==='GEO_UNRESOLVED' ? 'missing' : 'unavailable'
        }
      } : undefined)
    } catch (error) {
      // Expose only a finite diagnostic code, never provider text or stack traces.
      const code = error instanceof Error && ['INVALID_REPLY','PRIVATE_REPLY','CONFLICTING_STATUS',
        'INCOMPLETE_FIELDS','MODEL_BUDGET','MODEL_UNAVAILABLE','INVALID_COVERAGE','INVALID_MODEL_RESPONSE',
        'MISSING_USAGE','INVALID_USAGE','CATALOG_UNAVAILABLE','INCOMPLETE_RESPONSE'].includes(error.message)
        ? error.message : 'INTERRUPTED'
      // Acknowledged failure is final. The client can restore the input now.
      // Unknown network outcomes are recovered from the same request ID.
      const receipt = await step<{state:string}>('fail', replyUsage ? { usage:replyUsage } : {}).catch(() => null)
      if (receipt?.state === 'FAILED') return json({id:draftId,state:'FAILED',code})
      if (receipt?.state === 'DONE') return json(receipt)
      throw new PublicFault('INTERVIEW_INTERRUPTED', 503)
    }
    // If saving returns an indeterminate network result, never re-run the
    // provider call. The client can check this same requestId after reconnecting.
    const receipt = await step<{state:string}>('finish', { result })
    return json(receipt.state === 'FAILED' ? {id:draftId,...receipt} : receipt)
  } catch (error) { return failure(error) }
})
