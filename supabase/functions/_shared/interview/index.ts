import { count, responsePayload, usageOf } from '../moderation/provider.ts'
import { isCurrencyCode, isLanguage, isMarketCode, markets } from '../region/markets.ts'
import { AreaGap } from './coverage.ts'
import { validFocus } from './focus.ts'
import { indexCatalog } from './catalog.ts'
import { mentionsPhrase, pendingStreet } from './map-request.ts'
import { markLookup, unsafeReply, resolveMap, type SearchMap } from './map-search.ts'
import { mapQuestionRequest, modelRequest } from './gemini.ts'
import { decodeTurn, IncompleteDraft } from './response.ts'
import { InvalidModelResponse, fields, requireValue as check, storedService } from './services.ts'
import { clean, isPlain } from './text.ts'
import type { Correction, GeminiTransport, InterviewInput, InterviewResult, Usage } from './types.ts'

export type * from './types.ts'
export { serviceMatches, InterviewCatalog } from './catalog.ts'
export { validFocus } from './focus.ts'

export function metering(raw: unknown): Usage {
  const usage = usageOf(raw)
  if (!usage || !isPlain(raw) || !isPlain(raw.usageMetadata)) throw Error('MISSING_USAGE')
  const cached = raw.usageMetadata.cachedContentTokenCount
  if (cached === undefined) return usage
  if (!count(cached) || cached > usage.promptTokenCount) throw Error('INVALID_USAGE')
  return {...usage,cachedContentTokenCount:cached}
}

// A truncated provider response cannot be JSON-decoded. Measure the shape
// only. Even on a synthetic account, never log text, keys, or thought parts.
export function truncationStats(raw:unknown) {
  if (!isPlain(raw) || !Array.isArray(raw.candidates) || raw.candidates.length!==1) return
  const candidate=raw.candidates[0]
  if (!isPlain(candidate) || candidate.finishReason!=='MAX_TOKENS') return
  const parts=isPlain(candidate.content) && Array.isArray(candidate.content.parts) ? candidate.content.parts : []
  const text=parts.flatMap(p=>isPlain(p) && !p.thought && typeof p.text==='string' ? [p.text] : []).join('')
  let longest=0,reply=0,field='other'
  // Match each quoted value at most once, including a final unfinished one.
  // Count encoded units. Never salvage a fragment as a proposal.
  for (const m of text.matchAll(/(?:"(reply|title|description|text|ref|label|phrase|city|from|until|question)"\s*:\s*)?"(?:[^"\\]|\\[\s\S])*"?/g)) {
    if (m[1]==='reply') reply=m[0].length
    if (m[0].length>longest) {longest=m[0].length;field=m[1]??'other'}
  }
  return {units:text.length,whitespace:text.length-text.replace(/\s/g,'').length,longest,reply,field}
}

const outcomes=['ifOnMap','ifMissing','ifSeveral','ifUnavailable']

// Profile and task deltas have disjoint allowlists. In particular a
// nested change can never override the reply, status or map authorization.
function unpackChanges(input:InterviewInput, decision:Record<string,unknown>) {
  const need=input.role==='NEED'
  const key=need?'task':'profile'
  if (!(key in decision)) return decision
  const {[key]:delta,...envelope}=decision
  const keys=need?['services','people','duration','time','payment','title','description']
    :['services','places','clear','bio','excludedRefs','radiusKm','removeIndices']
  check(!keys.some(k=>k in envelope),'shape')
  if (delta===null) return envelope
  fields(delta,keys)
  if (!need) check(Array.isArray(delta.services),'shape')
  return {...envelope,...delta}
}

// A map and the next conversational step are one decision from Gemini.
// Unpack it here so the draft and the client keep the same wire format.
function unpackMap(input:InterviewInput, payload:Record<string,unknown>) {
  if (input.role!=='NEED') return payload
  // An empty extension is internal to RESUME. Never accept it directly
  // from the model in place of an explicit, authorized continuation.
  if (input.facts?.pendingStreet && Array.isArray(payload.lookup))
    check(!payload.lookup.some(h=>isPlain(h) && h.extend===true && h.phrase===''),'resumeLookup')
  if (!('map' in payload)) return payload
  const {map,...turn}=payload
  if (map===null) return turn
  check(isPlain(map),'mapAction')
  // The explicit map action supplies the location step even when no other
  // topics are open. Keep prior clients' missing/pin protocol unchanged.
  if (turn.missing===undefined) turn.missing=[]
  const action=map.action
  if (action==='RESUME') {
    // The model sees only the pending stop number. It neither repeats the
    // private span nor gets to choose a different stop, phrase or lookup.
    check(pendingStreet(input)?.stop===1 && turn.intent==='REQUEST' &&
      (turn.changedStops===undefined || (Array.isArray(turn.changedStops) && turn.changedStops.every(n=>n===1))) &&
      !(Array.isArray(turn.clear) && turn.clear.includes('places')),'resumeContext')
    check(Object.keys(map).every(k=>['action','city','afterMap',...outcomes].includes(k)) &&
      !('places' in turn || 'lookup' in turn || 'afterMap' in turn),'resumeLookup')
    check(clean(map.city,120),'resumeCity')
    check(outcomes.every(k=>clean(map[k],600)) && isPlain(map.afterMap) &&
      (map.afterMap.step==='READY' || (map.afterMap.step==='ASK' && clean(map.afterMap.question,600))),'resumeLookup')
    const {city,afterMap,ifOnMap,ifSeveral,ifMissing,ifUnavailable}=map
    return {...turn,places:[{city}],afterMap,lookup:[
      {stop:1,phrase:'',extend:true,ifOnMap,ifSeveral,ifMissing,ifUnavailable},
    ]}
  }
  fields(map,['action','stops','afterMap'])
  check(action===undefined || action==='DETAIL' || action==='SEARCH' || action==='PICK','mapAction')
  check(Array.isArray(map.stops) && map.stops.length<=12,'mapStops')
  const lookup:Record<string,unknown>[]=[]
  const places:({city:string;area?:unknown}|null)[]=[]
  for (const [index,stop] of map.stops.entries()) {
    fields(stop,input.locationAllowed?['city','neighborhood','lookup']:['city','neighborhood'])
    // A geocoded address already has a town. A tentative district should
    // never change that address or be appended to its search twice.
    const search=action==null || action==='SEARCH'
    if (search && stop.lookup!=null) {
      const hint=stop.lookup
      fields(hint,['phrase','extend',...outcomes])
      if (hint.phrase!=='' || hint.extend!==true) lookup.push({...hint,stop:index+1})
    }
    if (stop.city==null || (typeof stop.city==='string' && !stop.city.trim())) {
      places.push(null)
      continue
    }
    check(typeof stop.city==='string','mapStops')
    places.push({city:stop.city,area:!search || stop.lookup==null ? stop.neighborhood : undefined})
  }
  // Do not shift numbered stops when one town on a route is still unknown.
  const complete=!places.includes(null)
  const previous=input.facts?.locations
  const waitingForTown=map.stops.length===1 && !previous?.length
  // A repeated, unchanged PICK alongside the model's completed draft
  // must not turn an existing confirmation into a new pin request.
  if (action==='PICK' && !input.facts?.partialRoute && complete && previous?.length && input.confirmedPlaces===previous.length &&
      turn.status==='READY' && Array.isArray(turn.missing) && !turn.missing.length &&
      (turn.changedStops===undefined || (Array.isArray(turn.changedStops) && !turn.changedStops.length)) &&
      !(Array.isArray(turn.clear) && turn.clear.includes('places')) &&
      (!places.length || (places.length===previous.length &&
        places.every((p,i)=>!!p && !p.area && p.city===previous[i])))) return turn
  // Gemini, not a street detector, chooses whether to ask or show the map.
  // Keep the wire flags understood by existing phones. A location selected
  // manually has exactly the same proof requirement as a search result.
  if ((action==='PICK'||action==='DETAIL') && complete && (places.length || input.facts?.locations?.length) &&
      (turn.status==='ASK' || turn.status==='READY') && Array.isArray(turn.missing)) {
    const missing=turn.missing.filter(k=>k!=='address' && k!=='pin' && k!=='places')
    turn.missing=[...missing,action==='PICK'?'pin':'address']
    turn.status='ASK'
  }
  return {...turn,places:complete||places.length>1?places:[],lookup:complete||waitingForTown||places.length>1?lookup:[],afterMap:map.afterMap}
}

// Only a completed, metered model decision can be corrected. A network
// failure, refusal, safety stop or unknown error must never issue a retry.
function correctionFor(error:unknown):Correction|undefined {
  if (error instanceof AreaGap) return {issue:'INVALID_COVERAGE',areaChoices:error.choices,areaOptions:error.resolved}
  if (error instanceof InvalidModelResponse)
    return {issue:'INVALID_MODEL_RESPONSE',section:error.section,reason:error.reason}
  if (error instanceof IncompleteDraft) return {issue:'INCOMPLETE_FIELDS',section:error.section,
    ...(error.absent && {absent:error.absent})}
  if (!(error instanceof Error)) return
  switch(error.message) {
    case 'INCOMPLETE_FIELDS':
    case 'CONFLICTING_STATUS':
    case 'INVALID_COVERAGE':
    case 'INVALID_REPLY':
    case 'PRIVATE_REPLY':
      return {issue:error.message}
  }
}

export async function runInterview(input: InterviewInput, transport?: GeminiTransport,
  account?: (usage: Usage)=>void, search?: SearchMap,
  correct?: (feedback: Correction, usage: Usage) => GeminiTransport|undefined,
  delivered?: () => string,
): Promise<InterviewResult> {
  if (!transport) throw Error('MODEL_UNAVAILABLE')
  const count = input.chatImageCount ?? 0
  if (!Number.isSafeInteger(count) || count < 0 || count > 6 || (count && input.role !== 'NEED')
    || !['NEED','WORKER'].includes(input.role) || !isLanguage(input.language)
    || !isMarketCode(input.market) || !isCurrencyCode(input.currency)
    || markets[input.market].currency !== input.currency || typeof input.text !== 'string'
    || (!input.text.trim() && !count) || input.text.length > 8192) throw Error('INVALID_INTERVIEW_CONTEXT')
  if (!input.catalog) throw Error('CATALOG_UNAVAILABLE')
  const index = indexCatalog(input.catalog)
  const facts = structuredClone(input.facts ?? {services:[]})
  if (!Array.isArray(facts.services)) throw Error('INVALID_INTERVIEW_FACTS')
  facts.services = facts.services.map(service=>storedService(index,service))
  if (facts.excludedServiceIds?.some(id=>index.byId.get(id)?.kind !== 'SERVICE')) throw Error('STALE_SERVICE')
  if (input.focus != null && !validFocus(input.focus,input.role,facts)) throw Error('INVALID_FOCUS')

  const context={...input,facts}
  const protectedStops=new Set<string>()
  let searched=false
  const lookup=search && ((query:string)=>{searched=true;return search(query)})
  const decide = async (send:GeminiTransport,feedback?:Correction,deliveredQuestion?:string) => {
    const {request}=modelRequest(context,feedback,deliveredQuestion)
    const raw=await send(request)
    const usage=metering(raw)
    account?.(usage)
    try {
      return {decision:responsePayload(raw),usage}
    } catch (error) {
      const truncated=truncationStats(raw)
      if (truncated) console.info(JSON.stringify({event:'interview_truncated',retry:!!feedback,...truncated}))
      // A provider-confirmed output limit is a metered, unusable generation.
      // Discard it completely. Missing responses and safety stops never retry.
      if (!feedback && correct && error instanceof Error && error.message==='INCOMPLETE_RESPONSE'
          && isPlain(raw) && Array.isArray(raw.candidates) && raw.candidates.length===1
          && isPlain(raw.candidates[0]) && raw.candidates[0].finishReason==='MAX_TOKENS'
          && usage.candidatesTokenCount+usage.thoughtsTokenCount>=request.generationConfig.maxOutputTokens*.95)
        return {decision:undefined,usage}
      throw error
    }
  }
  const accept = async ({decision,usage}:Awaited<ReturnType<typeof decide>>,firstPass=false) => {
    if (!decision) throw Error('INCOMPLETE_RESPONSE')
    const payload = unpackMap(input,unpackChanges(input,decision))
    // A provider safety stop is an interface state, never a replacement assistant message.
    if (payload.decision==='REVIEW' && !('reply' in payload)) throw Error('CONTENT_REVIEW')
    // A named correction to a confirmed route must be resolvable before
    // replacing its point. This only checks Gemini's explicit SEARCH action.
    const changeSearch=input.role==='NEED' && input.locationAllowed && input.requestId &&
      (input.confirmedPlaces??0)>0 && isPlain(decision.map) && decision.map.action==='SEARCH' &&
      payload.intent==='REQUEST' && (payload.status==='ASK' || payload.status==='READY') &&
      Array.isArray(payload.changedStops) && payload.changedStops.length>0
    const result = decodeTurn(index,input,facts,payload,usage,decision.map)
    // A later edit to price, timing, location or modes must never certify
    // an old proposal against a catalogue it was not selected from.
    for (const row of result.facts.services) {
      if (row.id || !row.path) continue
      const prior=facts.services.find(s=>!s.id && s.parentId===row.parentId &&
        JSON.stringify(s.path)===JSON.stringify(row.path))
      row.proposedAt=prior ? prior.proposedAt ?? 0 : index.version
    }
    if (changeSearch && !result.facts.partialRoute && result.facts.mapRequest?.turnId!==input.requestId) throw new InvalidModelResponse('mapStops')
    const authorizedStops=new Set<string>()
    await resolveMap(input,result,payload.lookup,lookup,decision.map,protectedStops,authorizedStops)
    // Compare only with the selected sentence. A lookup can replace the
    // default reply, so checking against it earlier loses a real question.
    const next=result.facts.afterMap
    if (next && !next.answered && next.turnId===input.requestId && next.reply===result.reply.trim())
      delete result.facts.afterMap
    // The owner may see their own just-approved address. Only the selected
    // question is saved. This exception never applies to public fields.
    const privateReply=(text:string)=>unsafeReply(text,protectedStops,authorizedStops)
    if (privateReply(result.reply)) {
      // The result, search grant and route are already complete. Never replay
      // them because the wording of a map question disclosed a private name.
      const request=result.facts.mapRequest
      const steps=request?.suggestions
      if (!firstPass || !correct || !searched || !steps?.length || request?.turnId!==input.requestId)
        throw Error('PRIVATE_REPLY')
      const next=correct({issue:'PRIVATE_REPLY',section:'mapQuestion'},usage)
      if (!next) throw Error('PRIVATE_REPLY')
      const raw=await next(mapQuestionRequest(input.language,steps))
      const charge=metering(raw)
      account?.(charge)
      const revised=responsePayload(raw)
      const question=revised.reply
      if (Object.keys(revised).length!==1 || !clean(question,240) || privateReply(question) ||
          /\p{N}/u.test(question) || [...protectedStops].some(name=>mentionsPhrase(question,name,true)))
        throw Error('PRIVATE_REPLY')
      result.reply=question
      result.usage=charge
    }
    markLookup(input,result,payload.lookup)
    return result
  }

  const first=await decide(transport)
  try { return await accept(first,true) }
  catch (error) {
    if (searched || !correct || (first.decision && first.decision.status!=='ASK' && first.decision.status!=='READY')) throw error
    const feedback:Correction|undefined = first.decision ? correctionFor(error)
      : {issue:'INVALID_MODEL_RESPONSE',section:'outputLimit'}
    if (!feedback) throw error
    const retry=correct(feedback,first.usage)
    if (!retry) throw error
    // Reuse only an entire, already visible question from this very response.
    // No untrusted proposal, partial text or client-supplied reply is replayed.
    const sent=delivered?.()
    const previous=first.decision
    const asked=input.previewQuestion && sent && feedback.issue!=='PRIVATE_REPLY' && feedback.issue!=='INVALID_REPLY' &&
      previous?.status==='ASK' && previous.reply===sent &&
      previous.map==null && !previous.lookup && !unsafeReply(sent,protectedStops,new Set()) ? sent : undefined
    const repaired=await decide(retry,feedback,asked)
    const next=repaired.decision
    if (asked && next?.status==='ASK' && next.intent===previous?.intent && next.map==null && !next.lookup) {
      // Both paragraphs, if present, are verbatim model output. The ordinary
      // decoder still checks the entire text and the full proposed change.
      if (next.reply===undefined) next.reply=asked
      else if (typeof next.reply==='string' && next.reply.trim() && !next.reply.startsWith(asked))
        next.reply=asked+'\n\n'+next.reply
    }
    return accept(repaired)
  }
}
