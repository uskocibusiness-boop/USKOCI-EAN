import { neighborhoodFor } from '../places/anchor.ts'
import { repeatedStop } from './map-request.ts'
import { conflictingCities, type processGeo } from '../places/geo.ts'
import { matchesMapLabel, searchKey } from '../places/names.ts'
import { isPlain } from './text.ts'
import type { MapOutcome } from './map-dialogue.ts'
import type { InterviewFacts, InterviewInput, InterviewResult, MapPreview, MapSuggestion } from './types.ts'

type SearchHit = MapSuggestion | {status:'several'|'missing';previews:MapPreview[]}
export type SearchMap = (query: string) => Promise<SearchHit>

// An address is a proposal only after the geo proof. A returned public area or
// ambiguous place may start the map, never satisfy the confirmation contract.
export function lookupResult(query:string,found:Awaited<ReturnType<typeof processGeo>>):SearchHit {
  if (!('candidates' in found)) return 'unavailable'
  const {candidates,verified}=found
  if (verified && candidates.length===1) {
    const {latitude,longitude,placeId,resolutionId,city,area,privateLabel}=verified
    return {latitude,longitude,placeId,resolutionId,city,area,privateLabel}
  }
  const status=candidates.length>1?'several':'missing'
  if (!candidates.length || candidates.length>5 || (!found.areaOnly && status==='missing')) return status
  // Numeric names need evidence of a real district, not a street fallback.
  if (status==='missing' && /\d/.test(query.split(',')[0]!)) return status
  const labels=new Set<string>(),pins=new Set<string>()
  for (const {label,latitude,longitude} of candidates) {
    if (!matchesMapLabel(query,label,status==='missing')) return status
    labels.add(searchKey(label))
    pins.add(latitude+','+longitude)
  }
  if (labels.size!==candidates.length || pins.size!==candidates.length) return status
  return {status,previews:candidates.map(({label,latitude,longitude})=>({label,latitude,longitude}))}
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
  search:SearchMap|undefined, map:unknown) {
  if (input.role!=='NEED') return
  if (result.status!=='ASK' && result.status!=='READY') return
  // Only newMapRequest can issue a pending marker or a query for this
  // turn. Inspect every authorized stop before sending even the first one.
  const {facts}=result
  const rejected=unresolvedSearch(input,facts,map)
  clarifyStops(input,result,map,rejected)
  const request=facts.mapRequest
  if (!input.locationAllowed || !input.requestId || !Array.isArray(raw)) return
  if (!search || !request || request.turnId!==input.requestId || request.suggestions || facts.partialRoute) return
  const suggestions: (MapSuggestion | null)[] = request.queries.map(()=>null)
  // A round trip can visit the exact same address twice. Only reuse a
  // result from this turn for the identical authorized query including
  // the town. Each position still needs its own confirmation.
  const resolved=new Map<string,SearchHit>()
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
    let found: SearchHit
    if (same) found=typeof same==='string' ? same : {...same}
    else {
      try { found = await search(query) }
      catch { found = 'unavailable' }
      if (typeof found==='object' && 'resolutionId' in found && input.market==='RS' && conflictingCities(facts.locations?.[index],found)) found='missing'
      resolved.set(query,found)
    }
    if (typeof found==='object' && 'previews' in found) {
      // Carry only new results on this turn. A prior private list must not
      // get a fresh expiry when a different stop is edited.
      if (input.market==='RS') {
        request.previews ??= request.queries.map(()=>null)
        request.previews[index]=found.previews
      }
      suggestions[index]=found.status
      continue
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
  // Apply manual starting views after the whole lookup loop, including the
  // remaining stops that were not sent during a provider outage.
  if (input.market==='RS' && isPlain(map) && Array.isArray(map.stops)) {
    for (const [i,hit] of suggestions.entries()) {
      const stop=map.stops[i]
      if (typeof hit!=='string' || !isPlain(stop) || typeof stop.neighborhood!=='string' ||
          !facts.locations || facts.locations[i]!==stop.city) continue
      const district=neighborhoodFor(stop.neighborhood,'RS')
      if (district) facts.locations[i]=district.label+', '+stop.city
    }
  }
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
  let firstMatch:number|undefined
  for (let i=0;i<count;++i) {
    const stop=i+1
    const again=repeatedStop(input,facts,i,stops[i]?.lookup)
    const point=proposed?.[i] ?? again
    // Distinguish an incomplete request from a real provider miss. Never
    // report that a search failed if the new label did not authorize one.
    if (rejected.includes(stop) && !again) return {result:'clarify',stop,count,townKnown:true}
    if (typeof point==='string') return {result:point,stop,count,townKnown:true}
    if (isPlain(point)) {
      // A retained origin must not turn a new destination into a pickup.
      if (stops[i]?.lookup) firstMatch??=stop
      continue
    }
    const kept=pinned(input,i) && input.facts?.locations?.[i]===cities[i] &&
      !facts.locationChange?.stops.includes(stop) && !facts.mapRequest?.queries[i]
    if (!kept) return {result:current?'manual':'clarify',stop,count,townKnown:true}
  }
  return {result:'found',stop:firstMatch??1,count,townKnown:true}
}
