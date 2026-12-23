import { mapReplyReason } from '../moderation/privacy.ts'
import { conflictingCities } from '../places/geo.ts'
import { copiesLookupName, lookupSpans, mentionsPhrase, previousLookupNames, protectRouteHints, withoutStops } from './map-request.ts'
import { InvalidModelResponse } from './services.ts'
import { clean, isPlain } from './text.ts'
import type { InterviewFacts, InterviewInput, InterviewResult, MapSuggestion } from './types.ts'

export type SearchMap = (query: string) => Promise<MapSuggestion>

function checkPublicCopy(input:InterviewInput, facts:InterviewFacts, phrase:string) {
  const locations=facts.partialRoute?.filter((s):s is string=>s!==null) ?? facts.locations ?? []
  for (const field of ['title','description'] as const) {
    const value=facts[field]
    if (value && value!==input.facts?.[field] && copiesLookupName(value,phrase,locations))
      throw new InvalidModelResponse(field==='title'?'privateTitle':'privateDescription','PRIVATE_ADDRESS')
  }
}

/** The temporary set only checks output. It cannot authorize a lookup. */
export function rememberQueries(facts:InterviewFacts | undefined, names:Set<string>, previous=false) {
  if (!facts?.mapRequest) return
  for (const [index,query] of facts.mapRequest.queries.entries()) {
    const city=facts.locations?.[index]
    if (!city || !query?.endsWith(', '+city)) continue
    const phrase=query.slice(0,-city.length-2)
    // A missing single-word fragment may be a generic job noun or just
    // the start of a longer name supplied in this turn.
    if (previous && !phrase.includes(' ') && typeof facts.mapRequest.suggestions?.[index]==='string') continue
    names.add(phrase)
  }
}

export function markLookup(input:InterviewInput, result:InterviewResult, hints:unknown) {
  if (input.role!=='NEED' || !input.locationAllowed || !input.requestId ||
      (result.status!=='ASK' && result.status!=='READY')) return
  const names=new Set<string>()
  const facts=result.facts
  if (facts.mapRequest?.turnId===input.requestId) rememberQueries(facts,names,true)
  if (facts.partialRoute) protectRouteHints(input,hints,facts.partialRoute.length,names)
  const spans=lookupSpans(input,names)
  if (spans.length) result.mapSpans=spans
}

export function repeatsStop(sentence:string, names:ReadonlySet<string>) {
  // Compare whole, inflected names. A single word left after stripping
  // a number can be an ordinary adjective in the next question.
  for (const name of names) {
    if (name.includes(' ') && mentionsPhrase(sentence,name,name.split(' ').length>2)) return true
  }
  return false
}

export function unsafeReply(sentence:string, protectedStops:ReadonlySet<string>, accepted:ReadonlySet<string>) {
  const rest=withoutStops(sentence,accepted)
  return mapReplyReason(sentence,rest) || repeatsStop(rest,protectedStops)
}

// DETAIL asks for a finer location. A rejected new SEARCH likewise cannot
// be answered with an earlier proof. Only the sole, unconfirmed stop is
// unambiguous without changedStops. Never interpret the user's wording here.
function clarifySingleStop(input:InterviewInput,result:InterviewResult,map:unknown) {
  const {facts}=result
  if (!input.requestId || !isPlain(map) || facts.intent!=='REQUEST' || (input.confirmedPlaces??0)>0 ||
      facts.locations?.length!==1 || facts.partialRoute || facts.mapRequest?.turnId===input.requestId) return
  const rejected=map.action==='SEARCH' && Array.isArray(map.stops) && map.stops.length===1 &&
    isPlain(map.stops[0]) && isPlain(map.stops[0].lookup)
  if (map.action!=='DETAIL' && !rejected) return
  if (result.status==='ASK' && !result.missing.includes('address'))
    result.missing=[...result.missing.filter(k=>k!=='pin'),'address']
  if (!isPlain(facts.mapRequest?.suggestions?.[0])) return
  delete facts.mapRequest
  facts.locationChange={turnId:input.requestId,stops:[1]}
  if (facts.afterMap?.turnId!==input.requestId) delete facts.afterMap
}

/** The model supplies its own sentences for the actual outcomes of a lookup.
 * Never invent text on the server or pass provider labels back to the model.
 * Only this turn's validated private phrases can cause a search. */
export async function resolveMap(input: InterviewInput, result: InterviewResult, raw: unknown,
  search:SearchMap|undefined, map:unknown, protectedStops:Set<string>, accepted:Set<string>) {
  if (input.role!=='NEED') return
  // Keep an already-approved private label out of later text, including
  // a turn where search was disabled or the draft switched to remote.
  rememberQueries(input.facts,protectedStops,true)
  if (result.status!=='ASK' && result.status!=='READY') return
  // Only newMapRequest can issue a pending marker or a query for this
  // turn. Inspect every authorized stop before sending even the first one.
  const {facts}=result
  clarifySingleStop(input,result,map)
  const request=facts.mapRequest
  // Private fragments already authorized against the user's own text
  // remain private even if Gemini omits or changes the lookup on correction.
  // The set exists only for this one turn. Never use it to perform a search.
  if (Array.isArray(raw) && facts.pendingStreet && raw.length===1 && isPlain(raw[0]) && typeof raw[0].phrase==='string') {
    protectedStops.add(raw[0].phrase)
    accepted.add(raw[0].phrase)
  }
  // Only a new, authorized phrase can appear in this owner's private reply.
  // No permission is inherited from a rejected attempt, a previous stop,
  // the provider's address label or another draft.
  if (input.locationAllowed && input.requestId && request?.turnId===input.requestId) {
    rememberQueries(facts,accepted)
    for (const name of accepted) protectedStops.add(name)
  }
  if (facts.partialRoute) protectRouteHints(input,raw,facts.partialRoute.length,protectedStops)
  for (const name of protectedStops) checkPublicCopy(input,facts,name)
  if (facts.title!==input.facts?.title || facts.description!==input.facts?.description) {
    for (const name of previousLookupNames(input)) checkPublicCopy(input,facts,name)
  }
  // As with other private follow-ups, omit only the unsafe optional question.
  // Do not lose a valid map or request a second search for the same point.
  if (facts.afterMap && !facts.afterMap.answered && repeatsStop(facts.afterMap.reply,protectedStops))
    delete facts.afterMap
  if (!input.locationAllowed || !input.requestId || !Array.isArray(raw)) return
  const safe=(sentence:unknown):sentence is string=>clean(sentence,600) && !unsafeReply(sentence,protectedStops,accepted)
  // For this exact no-town branch the schema gives ifMissing a distinct
  // meaning. A provider's missing result or an incomplete route cannot use it.
  if (result.facts.pendingStreet && !result.facts.locations?.length && result.status==='ASK') {
    const hint=raw.find(h=>isPlain(h) && h.stop===result.facts.pendingStreet?.stop)
    const noTown=isPlain(map) && map.action==='SEARCH' && Array.isArray(map.stops) && map.stops.length===1 &&
      isPlain(map.stops[0]) && map.stops[0].city===null
    // Only the original flat decision format used ifSeveral to ask for
    // a city. A new stop with city=null has a dedicated Gemini alternative.
    if (noTown && isPlain(hint) && safe(hint.ifMissing)) result.reply=hint.ifMissing
    else if (!safe(result.reply)) {
      if (!isPlain(hint) || noTown || !safe(hint.ifSeveral)) throw Error('PRIVATE_REPLY')
      result.reply=hint.ifSeveral
    }
    return
  }
  if (!search || !request || request.turnId!==input.requestId || request.suggestions) return
  const suggestions: (MapSuggestion | null)[] = request.queries.map(()=>null)
  // A round trip can visit the exact same address twice. Only reuse a
  // result from this turn for the identical authorized query including
  // the town. Each position still needs its own confirmation.
  const resolved=new Map<string,MapSuggestion>()
  let unresolved = false
  let onMap: string | undefined
  let offline = false
  for (const [index,query] of request.queries.entries()) {
    if (!query) {
      // Keep unresolved or verified stops of the same route without sending
      // their earlier private addresses again. A changed stop starts fresh.
      if ((input.confirmedPlaces??0)>0 || result.facts.locationChange?.stops.includes(index+1)) continue
      const previous = input.facts?.mapRequest
      const kept = previous?.suggestions?.[index]
      if (kept && previous?.queries[index] && input.facts?.locations?.[index] === result.facts.locations?.[index]) {
        request.queries[index] = previous.queries[index]!
        suggestions[index] = kept
      }
      continue
    }
    const same=resolved.get(query)
    if (offline && !same) {
      suggestions[index]='unavailable'
      continue
    }
    const hint = raw.find(row=>isPlain(row) && row.stop===index+1)
    if (!isPlain(hint)) continue
    let found: MapSuggestion
    if (same) found=typeof same==='string' ? same : {...same}
    else {
      try { found = await search(query) }
      catch { found = 'unavailable' }
      if (typeof found==='object' && input.market==='RS' && conflictingCities(facts.locations?.[index],found)) found='missing'
      resolved.set(query,found)
    }
    suggestions[index] = found
    if (found === 'unavailable') {
      offline = true
    }
    if (unresolved) continue
    // The default reply asks for clarification. A confirmation may only be
    // shown after every lookup returned a point, including retained stops.
    if (typeof found === 'string') {
      unresolved = true
    }
    const question = found === 'unavailable' ? hint.ifUnavailable :
      found === 'missing' ? hint.ifMissing : found === 'several' ? hint.ifSeveral : hint.ifOnMap
    if (!safe(question)) continue
    if (unresolved) result.reply = question
    else onMap ??= question
  }
  // A retained ambiguous stop is still a missing address, even when
  // the newly edited stop has been resolved in this turn.
  if (result.status==='ASK' && !result.missing.includes('address') &&
      suggestions.some(item=>item==='several' || item==='missing')) result.missing=[...result.missing,'address']
  // Do not ask the next question early if the model supplied a separate safe map prompt.
  if (onMap && !suggestions.some(s=>typeof s==='string') &&
      (onMap.trim()!==facts.afterMap?.reply || !safe(result.reply))) result.reply = onMap
  request.suggestions = suggestions
}
