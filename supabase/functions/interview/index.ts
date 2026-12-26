import { failure, inputObject, json, privilegedRpc, PublicFault, uuidPattern, verifiedSession } from '../_shared/edge.ts'
import { runInterview, readHistory, lookupResult, interviewFetch, validFocus, confirmedMap, afterSearch as afterSearchAnswer, type MapTransport, InterviewCatalog, type Correction, type Usage, type InterviewInput } from '../_shared/interview/index.ts'
import { InvalidModelResponse } from '../_shared/interview/services.ts'
import { IncompleteDraft } from '../_shared/interview/response.ts'
import { processGeo } from '../_shared/places/geo.ts'
import { GeoFault } from '../_shared/places/geo-provider.ts'
import { generationWindow, hostedProject, ModelTimeout, modelTransport } from '../_shared/interview/transport.ts'
import { InvalidTurnPhoto, loadTurnPhotos, photoId } from '../_shared/media/private-jpeg.ts'

import { streamTurn, type QuestionPreview } from '../_shared/interview/reply-stream.ts'
import type { MapOutcome } from '../_shared/interview/map-dialogue.ts'
import { refreshServices } from '../_shared/interview/refresh-services.ts'

const cache = new InterviewCatalog()
type Turn = Omit<InterviewInput,'history'> & {
  state: string
  turnLimit?: number
  sharedTurnBudget?: boolean
  history: NonNullable<InterviewInput['history']>[]
  chatFiles?: {mediaId:string;bytes:number;sha256:string}[]
  draft?: unknown
}
type Receipt = { state: string; draft?: unknown }

Deno.serve(async req => {
  try {
    // Leave room for delivery inside the phone's 50 s network deadline.
    // This budget only controls a second attempt to persist a paid result.
    const received = performance.now()
    const retryUntil = received + 48_000
    const data = await inputObject(req)
    const { requestId, draftId, role, version, text, focus } = data
    const sendModel=interviewFetch(fetch,req.signal,()=>retryUntil-performance.now()-8_500)
    const smallRequest:MapTransport=(reserve,permitted)=>{
      const remaining=()=>Math.max(1,Math.floor(Math.min(12_000, retryUntil-performance.now()-1_500)))
      if(!hostedProject(Deno.env.get('SUPABASE_URL')) || remaining()<500) return
      return modelTransport(Deno.env.get('GEMINI_API_KEY'),Deno.env.get('USKOCI_INTERVIEW_MODEL'),reserve,sendModel,[],remaining,undefined,permitted)
    }
    if (data.operation==='refreshService' || data.operation==='confirmedMap') {
      if (Object.keys(data).some(k=>!['operation','requestId','draftId','version'].includes(k)) ||
          typeof requestId!=='string' || !uuidPattern.test(requestId) ||
          typeof draftId!=='string' || !uuidPattern.test(draftId) ||
          typeof version!=='number' || !Number.isSafeInteger(version) || version<1 || version>2_000_000)
        throw new PublicFault('INVALID_INPUT')
      const session=await verifiedSession(req)
      if (data.operation==='confirmedMap') {
        const state=await confirmedMap((phase,extra)=>privilegedRpc('uskoci_interview_step',{
          ...session,step:phase,args:{draftId,requestId,version,...extra},
        }),smallRequest,cache)
        // Older clients must still skip the follow-up read on a known failure.
        return json(state==='FAILED' ? {state:'SKIP',reason:state} : {state})
      }
      let section:string|undefined
      const refresh=await refreshServices(cache,(phase,extra)=>privilegedRpc('uskoci_interview_step',{
        ...session,step:phase,args:{draftId,requestId,version,...extra},
      },req.signal),reserve=>hostedProject(Deno.env.get('SUPABASE_URL'))
        ? modelTransport(Deno.env.get('GEMINI_API_KEY'),Deno.env.get('USKOCI_INTERVIEW_MODEL'),reserve,sendModel)
        : undefined,issue=>{section=issue})
      if (refresh==='CURRENT') return json({state:refresh})
      if (refresh==='STALE') throw new PublicFault('STALE',409)
      if (refresh==='CLARIFY') throw new PublicFault('SERVICE_CLARIFY',409)
      if (refresh==='FAILED' && section==='model') throw new PublicFault('MODEL_UNAVAILABLE',409)
      // Only a bounded stage name. Never disclose a model value or a draft.
      return json({error:'SERVICE_REFRESH',section},409)
    }
    if(data.operation!==undefined) throw new PublicFault('INVALID_INPUT')
    const chatMediaIds = data.chatMediaIds === undefined ? [] : data.chatMediaIds
    if (!Array.isArray(chatMediaIds) || chatMediaIds.length > 6 ||
        !chatMediaIds.every(photoId) || (role !== 'NEED' && data.chatMediaIds !== undefined) ||
        new Set(chatMediaIds.map(id => id.toLowerCase())).size !== chatMediaIds.length) {
      throw new PublicFault('INVALID_INPUT')
    }
    if (typeof requestId !== 'string' || !uuidPattern.test(requestId) ||
        typeof draftId !== 'string' || !uuidPattern.test(draftId) ||
        (role !== 'NEED' && role !== 'WORKER') || typeof text !== 'string' ||
        text.length > 8192 || (!text.trim() && !chatMediaIds.length) || typeof version !== 'number' ||
        !Number.isSafeInteger(version) || version < 0 || version > 2_000_000 ||
        (focus != null && (version === 0 || !validFocus(focus, role)))) {
      throw new PublicFault('INVALID_INPUT')
    }
    const authStart=performance.now()
    const session = await verifiedSession(req)
    const authenticated=performance.now()
    const step = <T>(phase: string, extra: Record<string, unknown> = {}, signal?: AbortSignal) => privilegedRpc<T>(
      'uskoci_interview_step', { ...session, step: phase, args: { requestId, draftId, ...extra } }, signal,
    )
    const known = cache.latest
    const mapEnabled = role === 'NEED' && data.locationAllowed === true
    const mapAck=mapEnabled && data.inlineLookup===true && data.mapAck===true
    const started = await step<Turn>('begin', { version, role, text: text.trim(), catalogVersion: known?.version,
      ...(mapEnabled ? { locationAllowed:true } : {}),...(mapAck && {mapAck:true}),
      ...(chatMediaIds.length ? {chatMediaIds} : {}), ...(focus != null ? { focus } : {}) })
    if (started.state !== 'ACQUIRED') return json(started)
    const acquired=performance.now()
    const process=async (preview?:QuestionPreview) => {
      let reserveStart=0, modelStart=0, modelEnd=0
      let firstSearch: number | undefined, afterSearch: number | undefined
      let searchOutcome: MapOutcome | undefined
      let firstEnd=0, correctionStart=0
      let firstWordMs:number | undefined
      const markFirstWord=()=>{
        if (firstWordMs===undefined && preview?.started()) firstWordMs=Math.round(performance.now()-received)
      }
      const notify=preview && ((raw:string)=>{ preview(raw); markFirstWord() })
      let result
      let replyUsage: Usage | undefined
      let corrected: Correction | undefined
      let ordinaryRejection: Error | undefined
      try {
        const catalog = cache.bind(known, started.catalog)
        if (focus != null && !validFocus(started.focus, started.role, started.facts)) throw new Error('FOCUS_UNAVAILABLE')
        const base = (Deno.env.get('SUPABASE_URL') ?? '').replace(/\/$/,'')
        const hosted = hostedProject(base)
        const files = started.chatFiles ?? []
        if (!Array.isArray(files) || files.length !== chatMediaIds.length ||
            files.some((file,i) => file.mediaId !== chatMediaIds[i]!.toLowerCase())) throw new Error('INTERRUPTED')
        // Only load the files attested by this receipt. A missing byte or an
        // expired authorization fails the whole turn before any model charge.
        const images = files.length ? await loadTurnPhotos(files,{
          base,service:Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',send:fetch,
        },req.signal) : []
        const inline=mapEnabled && data.inlineLookup===true
        const windowMs=()=>generationWindow(performance.now()-received,inline)
        const generate=(feedback?:Correction,initial?:Usage)=>{
          if (!hosted || (feedback && (windowMs()<10_000 || req.signal.aborted))) return
          // A correction settles the first usage. An inline map answer
          // needs a separate grant while the current reservation is live.
          const historyLimit=started.sharedTurnBudget===true && started.turnLimit
            ? started.turnLimit-(initial?.totalTokenCount??0)-(inline?4096:0) : undefined
          return modelTransport(Deno.env.get('GEMINI_API_KEY'),Deno.env.get('USKOCI_INTERVIEW_MODEL'),
            async (model,reserve)=>{
              if (!feedback) {
                reserveStart=performance.now()
                const permission=await step<{allowed:boolean}>('reserve',{model,reserve})
                modelStart=performance.now()
                return permission.allowed===true
              }
              if (!initial || windowMs()<8_000 || req.signal.aborted) return false
              // A lost acknowledgement may mean that the first usage was
              // already settled. Never bill it against the second grant.
              replyUsage=undefined
              const permission=await step<{allowed:boolean}>('correct',{
                model,reserve,usage:initial,issue:feedback.issue,
              })
              if (permission.allowed===false) replyUsage=initial
              if (permission.allowed!==true) return false
              firstEnd=modelEnd
              correctionStart=performance.now()
              corrected=feedback
              return true
            },sendModel,images,
            ()=>Math.max(feedback?1:23_000,windowMs()),feedback?undefined:notify,started.turnLimit,historyLimit)
        }
        let searchSignal: AbortSignal | undefined
        result = await runInterview({
          requestId, locationAllowed:mapEnabled, mapAck, offerAddress:role==='NEED' && data.offerAddress===true,
          role: started.role, text: started.text, market: started.market, language: started.language,
          timeZone: started.timeZone, currency: started.currency, now: started.now, facts: started.facts,
          ...readHistory(started), catalog, focus: started.focus,
          unappliedText:started.unappliedText,unappliedAt:started.unappliedAt,
          onUnapplied:error=>{ordinaryRejection=error},
          businessEnabled: started.businessEnabled, confirmedPlaces: started.confirmedPlaces,
          confirmedLocalities:started.confirmedLocalities,
          chatImageCount:images.length, previewQuestion:!!preview,
        },generate(),usage => { modelEnd=performance.now(); replyUsage=usage }, inline ? async query => {
          // One shared deadline for all stops. A map outage never loses a paid turn.
          firstSearch ??= performance.now()
          searchSignal ??= AbortSignal.any([req.signal,AbortSignal.timeout(4_000)])
          try {
            const found = await processGeo({mode:'SEARCH',text:query,confirm:true,inline:true},
              (step,args)=>privilegedRpc('uskoci_geo_step',{...session,step,args},searchSignal),{
                enabled:Deno.env.get('USKOCI_GEO'),token:Deno.env.get('LOCATIONIQ_ACCESS_TOKEN'),
                signal:searchSignal,transport:fetch,
              })
            return lookupResult(query,found)
          } catch (error) {
            // A hit can still fail territorial verification in the RESOLVE RPC.
            return (error instanceof GeoFault || error instanceof PublicFault) && error.code==='GEO_UNRESOLVED'
              ? 'missing' : 'unavailable'
          }
        } : undefined,generate,preview?.delivered,async (outcome,detail,followup,language)=>{
          afterSearch=performance.now()
          searchOutcome=outcome
          return await afterSearchAnswer(started.language,outcome,(phase,extra)=>privilegedRpc('uskoci_map_answer',{
            ...session,step:phase,args:{requestId,draftId,...extra},
          }),smallRequest,detail,followup,language)
        })
      } catch (error) {
        // Expose only a finite diagnostic code, never provider text or stack traces.
        const code = error instanceof ModelTimeout ? 'MODEL_TIMEOUT' :
          chatMediaIds.length && error instanceof InvalidTurnPhoto ? 'INVALID_MEDIA' :
          error instanceof Error && ['INVALID_REPLY','CONFLICTING_STATUS','CONTENT_REVIEW',
          'INCOMPLETE_FIELDS','MESSAGE_SIZE','MODEL_BUDGET','MODEL_UNAVAILABLE','INVALID_COVERAGE','INVALID_MODEL_RESPONSE',
          'MISSING_USAGE','INVALID_USAGE','CATALOG_UNAVAILABLE','INCOMPLETE_RESPONSE'].includes(error.message)
          ? error.message : 'INTERRUPTED'
        // Only categorical outcomes. Never include account IDs, request data,
        // model text, addresses, storage paths, or exception strings.
        const section = error instanceof IncompleteDraft || error instanceof InvalidModelResponse || error instanceof ModelTimeout
          ? error.section : undefined
        const reason = error instanceof InvalidModelResponse ? error.reason : undefined
        console.warn(JSON.stringify({event:'interview_failed',code,section,reason,...(error instanceof IncompleteDraft && {absent:error.absent}),metered:!!replyUsage,...(corrected && {
          corrected:true,firstIssue:corrected.issue,firstSection:corrected.section,
          firstAbsent:corrected.absent,firstReason:corrected.reason,
        }),
          ...(firstSearch!==undefined && {searched:true})}))
        // Acknowledged failure is final. The client can restore the input now.
        // Unknown network outcomes are recovered from the same request ID.
        const mayClarify=!!replyUsage && !!ordinaryRejection && ordinaryRejection===error &&
          !req.signal.aborted && firstSearch===undefined && afterSearch===undefined
        const receipt = await step<Receipt>('fail', {includeDraft:true,...(replyUsage && {usage:replyUsage}),
          ...(mayClarify && {mayClarify:true})}).catch(() => null)
        if (receipt?.state === 'FAILED') return json({id:draftId,state:'FAILED',code,section,draft:receipt.draft})
        if (receipt?.state === 'DONE') return json(receipt)
        throw new PublicFault('INTERVIEW_INTERRUPTED', 503)
      }
      if (searchOutcome) preview?.validatedMap(result,searchOutcome,requestId)
      else preview?.validatedOffer(result)
      markFirstWord()
      // Only persistence may be replayed. The same session, turn and result
      // return the existing receipt when the first commit lost its response.
      const commit=performance.now()
      const finish = (signal?: AbortSignal) => step<Receipt>('finish', {result,includeDraft:true}, signal)
      const receipt = await finish().catch(error => {
        const remaining = Math.floor(retryUntil - performance.now())
        if (!(error instanceof PublicFault && error.transient) || remaining < 500) throw error
        // No fail after an uncertain commit. Even a rejected second attempt
        // cannot prove the first did not commit. Let the client read its receipt.
        return finish(AbortSignal.timeout(Math.min(2500, remaining))).catch(() => {
          throw new PublicFault('INTERVIEW_INTERRUPTED', 503)
        })
      })
      // Slow successful requests only. Keep durations, never requests,
      // identifiers, model output, search phrases, or per-user traces.
      const done=performance.now()
      if (corrected && receipt.state==='DONE')
        console.info(JSON.stringify({event:'interview_corrected',issue:corrected.issue,section:corrected.section,reason:corrected.reason,
          absent:corrected.absent,initialMs:Math.round(firstEnd-modelStart),prepareMs:Math.round(correctionStart-firstEnd),
          correctionMs:Math.round(modelEnd-correctionStart)}))
      if (done-received>=5000 && receipt.state==='DONE') {
        const mapEnd=afterSearch??commit
        const mapMs=mapEnd-(firstSearch??mapEnd)
        const generateMs=modelEnd-modelStart+(afterSearch===undefined ? 0 : commit-afterSearch)
        const decodeMs=commit-modelStart-generateMs-mapMs
        // Round cumulative milestones so the parts add up exactly. Preparation
        // includes the catalog, any chat files and optional prefix token count.
        const [input,identity,claim,prepared,setupMs]=[authStart,authenticated,acquired,reserveStart,modelStart]
          .map(time=>Math.round(time-received))
        const setupPartsMs={input,auth:identity-input,begin:claim-identity,
          prepare:prepared-claim,reserve:setupMs-prepared}
        console.info(JSON.stringify({event:'interview_slow',firstWordMs,setupPartsMs,
          setupMs,generateMs:Math.round(generateMs),
          decodeMs:Math.round(decodeMs),mapMs:Math.round(mapMs),
          writeMs:Math.round(done-commit)}))
      }
      return json(receipt.state === 'FAILED' ? {id:draftId,...receipt} : receipt)
    }
    if (data.streamReply===true) return streamTurn(started,process,failure)
    return await process()
  } catch (error) { return failure(error) }
})
