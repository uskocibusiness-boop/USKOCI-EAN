import { mapReplyReason } from '../moderation/privacy.ts'
import { conflictingCities } from '../places/geo.ts'
import { copiesLookupName, lookupSpans, mentionsPhrase, previousLookupNames, protectRouteHints, repeatedStop, withoutStops } from './map-request.ts'
import { InvalidModelResponse } from './services.ts'
import { isPlain } from './text.ts'
import type { MapOutcome } from './map-dialogue.ts'
import type { InterviewFacts, InterviewInput, InterviewResult, MapSuggestion } from './types.ts'

export type SearchMap = (query: string) => Promise<MapSuggestion>

function checkPublicCopy(input:InterviewInput, facts:InterviewFacts, phrase:string) {
  const locations=facts.partialRoute?.filter((s):s is string=>s!==null) ?? facts.locations ?? []
  for (const field of ['title','description','scope'] as const) {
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

// A different stop can already have cleared the complete route. Its
// unchanged neighbours keep their verified pins as ordered SQL hints.
function pinned(input:InterviewInput,i:number) {
  return !!input.confirmedLocalities?.[i] ||
    (!!input.confirmedPlaces && input.confirmedPlaces===input.facts?.locations?.length && i<input.confirmedPlaces)
}

// Compare Gemini's requested stops to this turn's authorized queries. A
// missing phrase is not permission to guess a name or pin the town centre.
// On a route, null can also mean an unchanged stop that already has a point.
export function unresolvedSearch(input:InterviewInput,facts:InterviewFacts,map:unknown):number[] {
  if (!input.requestId || !input.locationAllowed || facts.intent!=='REQUEST' || !facts.locations?.length ||
      facts.partialRoute || !isPlain(map) || (map.action!=='SEARCH' && map.action!=='RESUME')) return []
  const current=facts.mapRequest?.turnId===input.requestId ? facts.mapRequest : undefined
  const stops=Array.isArray(map.stops) ? map.stops : []
  return facts.locations.flatMap((city,i)=>{
    if (current?.queries[i]) return []
    if (isPlain(repeatedStop(input,facts,i,stops[i]?.lookup))) return []
    if (stops.length>1 && stops[i]?.lookup==null && !facts.locationChange?.stops.includes(i+1) &&
        input.facts?.locations?.[i]===city && (pinned(input,i) || isPlain(input.facts.mapRequest?.suggestions?.[i]))) return []
    return [i+1]
  })
}

// A new request cannot reuse an earlier proof for a rejected stop. The
// locationChange marker also retires only those positions in stored routes.
function clarifyStops(input:InterviewInput,result:InterviewResult,map:unknown,rejected:number[]) {
  const {facts}=result
  if (!input.requestId || !isPlain(map) || facts.intent!=='REQUEST' || facts.partialRoute) return
  const detail=map.action==='DETAIL' && !input.confirmedPlaces && facts.locations?.length===1
  if (!detail && !rejected.length) return
  if (result.status==='ASK' && !result.missing.includes('address'))
    result.missing=[...result.missing.filter(k=>k!=='pin'),'address']
  const stale=(detail?[1]:rejected).filter(n=>{
    if (!detail && Array.isArray(map.stops) && repeatedStop(input,facts,n-1,map.stops[n-1]?.lookup)) return false
    const old=input.facts?.mapRequest?.suggestions?.[n-1]
    const replacement=Array.isArray(map.stops) && map.stops[n-1]?.lookup!=null
    return input.confirmedPlaces || isPlain(old) || old==='unavailable' || (old && replacement)
  })
  if (!stale.length) return
  const stops=[...new Set([...(facts.locationChange?.stops??[]),...stale])]
  if (facts.mapRequest?.turnId!==input.requestId && facts.mapRequest?.queries.every((q,i)=>!q || stops.includes(i+1)))
    delete facts.mapRequest
  facts.locationChange={turnId:input.requestId,stops}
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
  const rejected=unresolvedSearch(input,facts,map)
  clarifyStops(input,result,map,rejected)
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
  for (const name of protectedStops) checkPublicCopy(input,facts,name)
  if (facts.title!==input.facts?.title || facts.description!==input.facts?.description || facts.scope!==input.facts?.scope) {
    for (const name of previousLookupNames(input)) checkPublicCopy(input,facts,name)
  }
  if (!input.locationAllowed || !input.requestId || !Array.isArray(raw)) return
  if (!search || !request || request.turnId!==input.requestId || request.suggestions || facts.partialRoute) return
  const suggestions: (MapSuggestion | null)[] = request.queries.map(()=>null)
  // A round trip can visit the exact same address twice. Only reuse a
  // result from this turn for the identical authorized query including
  // the town. Each position still needs its own confirmation.
  const resolved=new Map<string,MapSuggestion>()
  let offline = false
  for (const [index,query] of request.queries.entries()) {
    if (!query) {
      // Keep unresolved or verified stops of the same route without sending
      // their earlier private addresses again. A changed stop starts fresh.
      if (pinned(input,index) || result.facts.locationChange?.stops.includes(index+1)) continue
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
  }
  // A retained ambiguous stop is still a missing address, even when
  // the newly edited stop has been resolved in this turn.
  if (result.status==='ASK' && !result.missing.includes('address') &&
      suggestions.some(item=>item==='several' || item==='missing')) result.missing=[...result.missing,'address']
  request.suggestions = suggestions
}

// Report just the first unresolved stop or the actual success. Each ordinal
// is stable across route edits. A missing hint is not proof of a match.
export function mapOutcome(input:InterviewInput,facts:InterviewFacts,map:unknown):MapOutcome {
  const cities=facts.partialRoute ?? facts.locations ?? []
  const count=cities.length || 1
  const absent=cities.findIndex(city=>!city)
  if (!cities.length || absent>=0 || facts.pendingStreet)
    return {result:'town',stop:absent>=0 ? absent+1 : 1,count,townKnown:false}
  const rejected=unresolvedSearch(input,facts,map)
  const current=facts.mapRequest?.turnId===input.requestId
  const proposed=facts.mapRequest?.suggestions
  const stops=isPlain(map) && Array.isArray(map.stops)?map.stops:[]
  for (let i=0;i<count;++i) {
    const stop=i+1
    const again=repeatedStop(input,facts,i,stops[i]?.lookup)
    const point=proposed?.[i] ?? again
    // Distinguish an incomplete request from a real provider miss. Never
    // report that a search failed if the new label did not authorize one.
    if (rejected.includes(stop) && !again) return {result:'clarify',stop,count,townKnown:true}
    if (typeof point==='string') return {result:point,stop,count,townKnown:true}
    if (isPlain(point)) continue
    const kept=pinned(input,i) && input.facts?.locations?.[i]===cities[i] &&
      !facts.locationChange?.stops.includes(stop) && !facts.mapRequest?.queries[i]
    if (!kept) return {result:current?'manual':'clarify',stop,count,townKnown:true}
  }
  return {result:'found',stop:1,count,townKnown:true}
}
