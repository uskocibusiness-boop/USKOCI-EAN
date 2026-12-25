import { responsePayload } from '../moderation/provider.ts'
import { isCurrencyCode, isLanguage, isMarketCode, markets } from '../region/markets.ts'
import { qualifiedSettlement } from '../places/territories.ts'
import { neighborhoodFor } from '../places/anchor.ts'
import { AreaGap } from './coverage.ts'
import { validFocus } from './focus.ts'
import { indexCatalog, type Index } from './catalog.ts'
import { afterMapTopics, groundedStops, pendingStreet, sameLocality } from './map-request.ts'
import { mapOutcome, resolveMap, type SearchMap } from './map-search.ts'
import { modelRequest, type Recheck } from './gemini.ts'
import { noteUnapplied } from './unapplied.ts'
import { metering } from './metering.ts'
import type { MapAnswer, MapDetail, MapFollowup } from './map-dialogue.ts'
import { decodeTurn, descriptionValue, IncompleteDraft } from './response.ts'
import { InvalidModelResponse, fields, requireValue as check, serviceFromModel, serviceIdentity, storedService } from './services.ts'
import { clean, isPlain } from './text.ts'
import type { Correction, GeminiTransport, InterviewInput, InterviewResult, Usage } from './types.ts'

export type * from './types.ts'
export { serviceMatches, InterviewCatalog } from './catalog.ts'
export { validFocus } from './focus.ts'
export { lookupResult } from './map-search.ts'
export { interviewFetch } from './provider-retry.ts'

export { metering }
export { afterSearch, confirmedMap, type MapTransport } from './map-dialogue.ts'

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
  for (const m of text.matchAll(/(?:"(reply|title|description|scope|text|ref|label|phrase|city|from|until|question)"\s*:\s*)?"(?:[^"\\]|\\[\s\S])*"?/g)) {
    if (m[1]==='reply') reply=m[0].length
    if (m[0].length>longest) {longest=m[0].length;field=m[1]??'other'}
  }
  return {units:text.length,whitespace:text.length-text.replace(/\s/g,'').length,longest,reply,field}
}

// Separate tool calls from text at the provider boundary. The server
// receives no sentences about lookup results that do not yet exist.
function unpackAction(input:InterviewInput,decision:Record<string,unknown>):Record<string,unknown> {
  const action=decision.reply
  if ('map' in decision || 'afterMap' in decision || 'lookup' in decision) throw new InvalidModelResponse('mapAction')
  if (!isPlain(action)) {
    if (input.role==='NEED' && decision.intent==='REQUEST' && decision.status==='READY' &&
        Array.isArray(decision.changedStops) && decision.changedStops.length) throw new InvalidModelResponse('mapStops','MISSING_ACTION')
    return decision
  }
  const manual=action.action==='PICK'||action.action==='DETAIL'
  const resume=action.action==='RESUME'
  check(input.role==='NEED' && decision.intent==='REQUEST' && (decision.status==='ASK'||decision.status==='READY') &&
    (manual || ((resume || action.action==='SEARCH') && input.locationAllowed && !!input.requestId)),'mapAction')
  fields(action,['action','next',...(resume?['city']:['stops','changedStops','mode']),...(manual?['question']:action.action==='SEARCH'?['askWork']:[])])
  const {next,question,askWork,changedStops,...map}=action
  if (changedStops!==undefined) {
    const stops=action.stops
    if ('changedStops' in decision || !Array.isArray(changedStops) || !Array.isArray(stops) ||
        !changedStops.every(i=>Number.isInteger(i) && i>=1 && i<=stops.length))
      throw new InvalidModelResponse('mapStops','STOP_INDEX')
    decision={...decision,changedStops}
  }
  check(next==='READY'||afterMapTopics.some(t=>t===next),'mapAction')
  if(manual) check(clean(question,600),'mapAction')
  else if(!resume) check(Array.isArray(action.stops) && action.stops.length>0,'mapStops')
  const afterMap=next==='READY'?{step:'READY'}:{step:'ASK',topic:next}
  if (Array.isArray(map.stops))
    map.stops=groundedStops(input,map.stops,Array.isArray(decision.clear) && decision.clear.includes('places'))
  return {...decision,reply:manual?question:askWork??'',map:{...map,afterMap}}
}

// Translate the model's missing names to the durable draft format exactly
// once. Existing names still resolve by ID against this turn's catalog.
function draftServices(delta:Record<string,unknown>) {
  if (!Array.isArray(delta.services)) return delta
  return {...delta,services:delta.services.map(row=>{
    if (!isPlain(row) || !('newLevels' in row)) return row
    const {newLevels,...service}=row
    check(!('path' in service) && Array.isArray(newLevels) && newLevels.length<=8,'servicePath')
    return {...service,path:newLevels.map(label=>({label}))}
  })}
}

// Edits can follow the speaker's order. The public paragraph and its
// heading may travel together. Never choose between duplicate fields.
function taskTerms(items:unknown[],limit:number) {
  check(items.length>0 && items.length<=limit,'shape')
  const entries=items.flatMap(item=>{
    check(isPlain(item),'shape')
    const fields=Object.entries(item)
    check(fields.length===1 || (fields.length===2 && Object.hasOwn(item,'description') && Object.hasOwn(item,'title')),'shape')
    return fields
  })
  const changes=Object.fromEntries(entries)
  check(Object.keys(changes).length===entries.length,'shape')
  return changes
}

// Profile and task deltas have disjoint allowlists. In particular a
// nested change can never override the reply, status or map authorization.
function unpackChanges(index:Index, input:InterviewInput, decision:Record<string,unknown>) {
  const need=input.role==='NEED'
  const key=need?'task':'profile'
  if (!(key in decision)) return draftServices(decision)
  const {[key]:raw,...envelope}=decision
  const keys=need?['services','people','duration','time','payment','scope','title','description']
    :['services','places','clear','bio','excludedRefs','radiusKm','removeIndices']
  check(!keys.some(k=>k in envelope),'shape')
  if (raw===null) return envelope
  const split=!need && input.facts?.services.some(row=>row.territoryIds)
  const change=need && Array.isArray(raw) ? taskTerms(raw,keys.length) : raw
  fields(change,split?[...keys,'replaceAllPlaces']:keys)
  let delta=change
  if (split && 'replaceAllPlaces' in change) {
    const {replaceAllPlaces,clear=[],...rest}=change
    check(!('places' in rest) && Array.isArray(clear) &&
      Array.isArray(replaceAllPlaces) && replaceAllPlaces.length>0,'places')
    delta={...rest,places:replaceAllPlaces,clear:[...new Set([...clear,'places'])]}
  }
  delta=draftServices(delta)
  if (need && Array.isArray(delta.description))
    return {...envelope,...delta,description:descriptionValue(delta.description)}
  if (!need && 'services' in delta) {
    check(Array.isArray(delta.services),'service')
    // Only a full row in an indexed profile can explicitly request an
    // addition with null. Legacy rows keep their original index contract.
    const previous=input.facts?.services
    if (previous?.length) {
      // A separate new offer must not mask an explicit correction on an existing one.
      // Never infer indices for removals, mixed indexed edits or repeated identities.
      const fullRows=envelope.intent==='OFFER' && !(Array.isArray(delta.removeIndices) && delta.removeIndices.length) &&
        delta.services.every(row=>isPlain(row) && row.replaceIndex===null &&
          'ref' in row && 'capacity' in row && Array.isArray(row.path) && Array.isArray(row.modes))
      const targets=fullRows ? delta.services.map(({ref,path,modes})=>serviceFromModel(index,input,{ref,path,modes})) : []
      const independent=new Set(targets.map(serviceIdentity)).size===targets.length
      const services=delta.services.map((row,i)=>{
        check(isPlain(row) && 'replaceIndex' in row,'offerIndex')
        if (row.replaceIndex!==null) return row
        const {replaceIndex:_replaceIndex,...addition}=row
        check('ref' in addition && 'path' in addition && 'modes' in addition && 'capacity' in addition,'offerIndex')
        // Compare with the catalog snapshot shown to the model. An identical
        // pending path may now have an ID. Never match on a leaf label alone.
        const target=independent && targets[i]
        if (target && target.modes.length && (addition.capacity==='PRIVATE' || addition.capacity==='BUSINESS')) {
          const matches=previous.filter(s=>(target.id ? s.id===target.id :
            s.parentId===target.parentId && JSON.stringify(s.path)===JSON.stringify(target.path)) &&
            s.modes.length===target.modes.length && s.modes.every(mode=>target.modes.includes(mode)))
          const prior=matches[0]
          if (matches.length===1 && prior?.capacity && prior.capacity!==addition.capacity)
            return {...addition,replaceIndex:previous.indexOf(prior)}
        }
        return addition
      })
      return {...envelope,...delta,services}
    }
  }
  return {...envelope,...delta}
}

// A map and the next conversational step are one decision from Gemini.
// Unpack it here so the draft and the client keep the same wire format.
function unpackMap(input:InterviewInput, payload:Record<string,unknown>) {
  if (input.role!=='NEED') return payload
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
    check(!('places' in turn || 'lookup' in turn || 'afterMap' in turn),'resumeLookup')
    check(clean(map.city,120),'resumeCity')
    return {...turn,places:[{city:map.city}],afterMap:map.afterMap,lookup:[{stop:1,phrase:'',extend:true}]}
  }
  fields(map,['action','stops','afterMap','mode'])
  if ('mode' in map) {
    // An explicit visit choice is the existing mode-only service delta.
    // Never overwrite a supplied change or infer a mode from the address.
    check(map.mode==='ON_SITE' && input.facts?.services.length===1 &&
      input.facts.services[0]!.modes.includes('REMOTE'),'mapAction')
    if (turn.services===undefined || (Array.isArray(turn.services) && turn.services.length===0))
      turn.services=[{path:[],modes:[map.mode]}]
  }
  check(action==='DETAIL' || action==='SEARCH' || action==='PICK','mapAction')
  check(Array.isArray(map.stops) && map.stops.length<=12,'mapStops')
  const lookup:Record<string,unknown>[]=[]
  const places:({city:string;area?:unknown}|null)[]=[]
  const changed=new Set(Array.isArray(turn.changedStops)?turn.changedStops:[])
  for (const [index,stop] of map.stops.entries()) {
    fields(stop,input.locationAllowed?['city','neighborhood','lookup']:['city','neighborhood'])
    // A geocoded address already has a town. A tentative district should
    // never change that address or be appended to its search twice.
    const search=action==='SEARCH'
    if (search && stop.lookup!=null) {
      const hint=stop.lookup
      fields(hint,['phrase','extend'])
      check(clean(hint.phrase,240) && (hint.extend===undefined || typeof hint.extend==='boolean'),'resumeLookup')
      lookup.push({...hint,stop:index+1})
    }
    if (stop.city==null || (typeof stop.city==='string' && !stop.city.trim())) {
      places.push(null)
      continue
    }
    check(typeof stop.city==='string','mapStops')
    // Gemini sees the public city of a moved pin. Echoing it while editing
    // another stop must not detach the original point or its proof.
    const saved=input.facts?.locations?.[index]
    const confirmed=input.confirmedLocalities?.[index]
    // A different city cannot inherit this pin, even if it happens to
    // equal the earlier suggestion and Gemini omitted the stop number.
    const pair=typeof stop.neighborhood==='string' && stop.neighborhood
      ? stop.neighborhood+', '+stop.city : stop.city
    const settlement=input.market==='RS' ? qualifiedSettlement(pair) : undefined
    // SQL may shorten the registered label to its public settlement. Keep
    // an unchanged neighbouring stop only for this exact registered pair.
    const echoed=settlement && confirmed && saved && stop.lookup==null &&
      qualifiedSettlement(saved)?.id===settlement.id &&
      sameLocality(confirmed,settlement.name.replace(/ \([^()]+\)$/u,''),true)
    if (confirmed && !echoed && !sameLocality(confirmed,stop.city,true)) changed.add(index+1)
    const keep=saved && confirmed && !changed.has(index+1) && (!stop.neighborhood || echoed) && stop.lookup==null &&
      !(Array.isArray(turn.clear) && turn.clear.includes('places'))
    // The provider may receive a registered settlement, never a tentative
    // district, a private approach instruction or an unrelated second lookup.
    const area=!search || stop.lookup==null || settlement ? stop.neighborhood : undefined
    places.push(keep ? {city:saved} : {city:stop.city,area})
  }
  if (changed.size) turn.changedStops=[...changed]
  // Do not shift numbered stops when one town on a route is still unknown.
  const complete=!places.includes(null)
  const previous=input.facts?.locations
  const waitingForTown=map.stops.length===1 && !previous?.length
  // A repeated, unchanged PICK alongside the model's completed draft
  // must not turn an existing confirmation into a new pin request.
  if (action==='PICK' && !input.facts?.partialRoute && complete && previous?.length && input.confirmedPlaces===previous.length &&
      turn.status==='READY' && Array.isArray(turn.missing) && !turn.missing.length &&
      !changed.size &&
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
  if (error instanceof AreaGap) return {issue:'INVALID_COVERAGE',areaChoices:error.choices,
    ...(error.offerIndex===undefined ? {areaOptions:error.resolved}
      : {offerArea:{replaceIndex:error.offerIndex,places:error.resolved,...(error.offerRef && {ref:error.offerRef})}})}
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
      return {issue:error.message}
  }
}

// A bad branch can be detected before later fields were decoded. Reuse
// only a complete group matching this turn's wire shape. Unexpected nested
// data simply omits the hint, never rejects a turn or adds a model call.
function proposalShape(value:unknown,spec:unknown):boolean {
  if (!isPlain(spec)) return false
  if (Array.isArray(spec.anyOf)) return spec.anyOf.some(option=>proposalShape(value,option))
  const kind=value===null?'null':Array.isArray(value)?'array':Number.isSafeInteger(value)?'integer':typeof value
  if (!(Array.isArray(spec.type)?spec.type:[spec.type]).includes(kind) ||
      (Array.isArray(spec.enum) && !spec.enum.includes(value))) return false
  if (Array.isArray(value)) return !(typeof spec.minItems==='number' && value.length<spec.minItems) &&
    !(typeof spec.maxItems==='number' && value.length>spec.maxItems) && value.every(v=>proposalShape(v,spec.items))
  if (typeof value==='number') return !(typeof spec.minimum==='number' && value<spec.minimum) &&
    !(typeof spec.maximum==='number' && value>spec.maximum)
  if (!isPlain(value)) return true
  const keys=spec.properties
  return isPlain(keys) && (!Array.isArray(spec.required) || spec.required.every(k=>Object.hasOwn(value,k))) &&
    Object.entries(value).every(([k,v])=>Object.hasOwn(keys,k) && proposalShape(v,keys[k]))
}

export async function runInterview(input: InterviewInput, transport?: GeminiTransport,
  account?: (usage: Usage)=>void, search?: SearchMap,
  correct?: (feedback: Correction, usage: Usage) => GeminiTransport|undefined,
  delivered?: () => string, answerMap?:MapAnswer,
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
  let searched=false
  const lookup=search && ((query:string)=>{searched=true;return search(query)})
  const decide = async (send:GeminiTransport,feedback?:Recheck,deliveredQuestion?:string) => {
    const {request,questionOnTrim}=modelRequest(context,feedback,deliveredQuestion)
    const raw=await send(request,feedback?.previousChanges ? ()=>
      modelRequest(context,{...feedback,previousChanges:undefined},deliveredQuestion).request : undefined,questionOnTrim)
    const usage=metering(raw)
    account?.(usage)
    try {
      return {decision:responsePayload(raw),usage,fields:request.generationConfig.responseJsonSchema.properties}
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
  const accept = async ({decision:proposal,usage}:Awaited<ReturnType<typeof decide>>) => {
    if (!proposal) throw Error('INCOMPLETE_RESPONSE')
    const decision=unpackAction(input,proposal)
    const payload = unpackMap(input,unpackChanges(index,context,decision))
    // A provider safety stop is an interface state, never a replacement assistant message.
    if (payload.decision==='REVIEW' && !('reply' in payload)) throw Error('CONTENT_REVIEW')
    // A named correction to a confirmed route must be resolvable before
    // replacing its point. This only checks Gemini's explicit SEARCH action.
    const changeSearch=input.role==='NEED' && input.locationAllowed && input.requestId &&
      (input.confirmedPlaces??0)>0 && isPlain(decision.map) && decision.map.action==='SEARCH' &&
      payload.intent==='REQUEST' && (payload.status==='ASK' || payload.status==='READY') &&
      Array.isArray(payload.changedStops) && payload.changedStops.length>0
    const result = decodeTurn(index,input,facts,payload,usage,decision.map)
    if (isPlain(decision.map) && result.facts.services.some(s=>s.modes.includes('REMOTE')))
      throw new InvalidModelResponse('remoteMap')
    // A later edit to price, timing, location or modes must never certify
    // an old proposal against a catalogue it was not selected from.
    for (const row of result.facts.services) {
      if (row.id || !row.path) continue
      const prior=facts.services.find(s=>!s.id && s.parentId===row.parentId &&
        JSON.stringify(s.path)===JSON.stringify(row.path))
      row.proposedAt=prior ? prior.proposedAt ?? 0 : index.version
    }
    if (changeSearch && !result.facts.partialRoute && result.facts.mapRequest?.turnId!==input.requestId)
      throw new InvalidModelResponse('mapStops',Array.isArray(payload.lookup) && payload.lookup.length ? 'UNBOUND_LOOKUP' : 'MISSING_LOOKUP')
    await resolveMap(input,result,payload.lookup,lookup,decision.map)
    if (isPlain(decision.map) && (decision.map.action==='SEARCH' || decision.map.action==='RESUME')) {
      // Even a missing town or unavailable service is a real outcome.
      // Once the tool step began, never regenerate the whole proposal.
      searched=true
      const outcome=mapOutcome(input,result.facts,decision.map)
      // An approved location search is a tool action. Only a capable
      // client may render a complete set of new, proven proposals directly.
      const {mapRequest:proposals,services,locations}=result.facts
      const onSite=services.length===1 && services[0]?.modes.length===1 && services[0].modes[0]==='ON_SITE'
      const count=locations?.length ?? 0
      if (input.mapAck && input.locationAllowed && input.market==='RS' && outcome.result==='found' &&
          count>0 && count<=12 && !result.missing.includes('locations') && !result.facts.awaitingAddress &&
          !result.facts.partialRoute && !result.facts.pendingStreet && !result.facts.afterMap &&
          onSite &&
          proposals && proposals.turnId===input.requestId && proposals.queries.length===count &&
          proposals.queries.every(q=>q?.trim()) && proposals.suggestions?.length===count &&
          proposals.suggestions.every(hit=>isPlain(hit) && !!hit.resolutionId)) {
        // askWork belongs only to an unknown job. Here the on-site job
        // is known and the verified card is the entire acknowledgement.
        result.reply=''
        result.mapAck=true
      } else if (onSite || !result.reply) {
        // With no clear job, keep the main model's question about the
        // work. The search is private until an on-site service is known.
        if (!answerMap) throw Error('MODEL_UNAVAILABLE')
        // Search permission can precede a clear job. The phone cannot
        // show or confirm the stored proposal until it has an on-site row.
        let detail:MapDetail|undefined, followup:MapFollowup|undefined
        if (!onSite && outcome.townKnown) outcome.waitingFor=services.length?'modes':'service'
        else if (onSite && outcome.townKnown && outcome.result!=='found') {
          const i=outcome.stop-1, prior=input.facts
          const city=locations?.[i], before=prior?.locations?.[i]
          const old=prior?.mapRequest?.suggestions?.[i]
          const previews=proposals?.turnId===input.requestId && proposals?.previews?.[i]
          if (previews && previews.length>1 && outcome.result==='several') detail='choices'
          else if (previews && previews.length===1 && outcome.result==='missing') detail='district'
          else if (city && input.market==='RS' && neighborhoodFor(city,'RS')) detail='district'
          if (city && before && sameLocality(city,before,input.market==='RS') &&
            (prior?.awaitingAddress || typeof old==='string')) {
            const last=prior?.mapRequest
            // Only signal a second inconclusive search for the same stop.
            const retried=(old==='missing' || old==='several') &&
              (outcome.result==='missing' || outcome.result==='several') &&
              last?.queries.length===count && last.queries[i] &&
              (last.expiresAt===undefined || last.expiresAt>Date.parse(input.now)) &&
              proposals?.turnId===input.requestId && proposals?.queries[i] &&
              last.turnId!==proposals.turnId && !input.confirmedPlaces &&
              !(Array.isArray(payload.clear) && payload.clear.includes('places'))
            detail??=retried?'retried':'refined'
            // Use the same two-turn consent rule as the main conversation.
            // No older user message, other stop, pin, tool output or draft fields.
            const user=input.history?.at(-2),reply=input.history?.at(-1)
            if (input.locationAllowed && count===1 && prior.locations?.length===1 && !prior.partialRoute &&
                (retried || prior.awaitingAddress) && proposals?.turnId===input.requestId && proposals?.queries[i] &&
                (outcome.result==='missing' || outcome.result==='several') && input.text.trim() &&
                user?.role==='user' && user.sharedLocation && !user.privateMap &&
                reply?.role==='assistant' && !reply.privateMap && reply.text.trim())
              followup={previousReply:reply.text,clarification:input.text}
          }
        }
        result.reply=await answerMap(outcome,detail,followup)
      }
    }
    if (!result.mapAck && !clean(result.reply.replace(/\r?\n/g,' '),4000)) throw Error('INVALID_REPLY')
    // A side question is read-only. A concurrently accepted service path
    // can now resolve to an ID for the model, but rewriting its stored form
    // here would make SQL treat TALK as an edit and hide the READY card.
    if (input.facts && result.facts.intent==='TALK' && result.status==='ASK')
      result.facts.services=structuredClone(input.facts.services)
    return result
  }

  const first=await decide(transport)
  try { return await accept(first) }
  catch (error) {
    const canClarify=!searched && noteUnapplied(input,first.decision,error)
    if (searched || !correct || (first.decision && first.decision.status!=='ASK' && first.decision.status!=='READY')) throw error
    const feedback:Correction|undefined = first.decision ? correctionFor(error)
      : {issue:'INVALID_MODEL_RESPONSE',section:'outputLimit'}
    if (!feedback) throw error
    const retry=correct(feedback,first.usage)
    if (!retry) throw error
    // Only the model can decide if its already visible question still fits.
    // Never replay partial text or a client-supplied reply.
    const sent=delivered?.()
    const previous=first.decision
    const asked=input.previewQuestion && sent && feedback.issue!=='INVALID_REPLY' &&
      previous?.status==='ASK' && previous.reply===sent &&
      previous.map==null && !previous.lookup ? sent : undefined
    // A structurally valid draft can still lack required fields. Let Gemini
    // reconsider just its proposed changes, without committing them, echoing
    // a premature reply, resending tool calls or putting values in telemetry.
    const group=input.role==='NEED'?'task':'profile'
    const changes=previous?.[group]
    const incomplete=error instanceof IncompleteDraft && previous?.status==='READY' && !isPlain(previous.reply)
    const branch=error instanceof InvalidModelResponse &&
      ['serviceRef','serviceKind','servicePath','serviceLabel','serviceMode'].includes(error.section)
    // A conflict between two scope representations can be corrected
    // from the provider's own proposal. Never echo unknown area strings
    // from an AreaGap, or any browser- or client-supplied decision.
    const coverage=input.role==='WORKER' && error instanceof InvalidModelResponse &&
      (error.reason==='AREA_CONFLICT' || error.reason==='AREA_SCOPE')
    // A stop or its mode can conflict with a map action. Keep the task
    // available for reconsideration, never the rejected action or pin.
    const stop=input.role==='NEED' && input.locationAllowed && isPlain(previous?.reply) &&
      error instanceof InvalidModelResponse && (error.section==='mapStops' || error.section==='remoteMap')
    const reuse=(incomplete || branch || coverage || stop) && previous?.intent===(input.role==='NEED'?'REQUEST':'OFFER') &&
      (isPlain(changes) || (group==='task' && Array.isArray(changes))) && isPlain(first.fields) && proposalShape(changes,first.fields[group])
    // All service edits share one items schema. Restrict an ambiguous
    // name only if no other offer in this turn needs its own new names.
    const oneArea=feedback.offerArea && feedback.areaChoices?.length && isPlain(changes) &&
      Array.isArray(changes.services) && changes.services.filter(row=>
        isPlain(row) && Array.isArray(row.places) && row.places.length).length===1
    // A service or readiness error follows taskTerms. Show its changes
    // in the same named slots the correction will use, separate from known.
    const previousChanges=!reuse ? undefined : (branch || feedback.absent?.length) && Array.isArray(changes)
      ? taskTerms(changes,changes.length) : changes
    const repairContext={...feedback,previousChanges,
      ...(oneArea && {oneArea:true})}
    const repaired=await decide(retry,repairContext,asked)
    try { return await accept(repaired) }
    catch (error) {
      if (canClarify && !searched) noteUnapplied(input,repaired.decision,error)
      throw error
    }
  }
}
