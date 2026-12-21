import { privacyReason } from '../moderation/privacy.ts'
import { count, responsePayload, usageOf } from '../moderation/provider.ts'
import { isCurrencyCode, isLanguage, isMarketCode, markets } from '../region/markets.ts'
import { validFocus } from './focus.ts'
import { indexCatalog } from './catalog.ts'
import { pendingStreet } from './map-request.ts'
import { resolveMap, type SearchMap } from './map-search.ts'
import { modelRequest } from './gemini.ts'
import { decodeTurn } from './response.ts'
import { fields, requireValue as check, storedService } from './services.ts'
import { clean, isPlain } from './text.ts'
import type { GeminiTransport, InterviewInput, InterviewResult, Usage } from './types.ts'

export type * from './types.ts'
export { serviceMatches, InterviewCatalog } from './catalog.ts'
export { validFocus } from './focus.ts'

function metering(raw: unknown): Usage {
  const usage = usageOf(raw)
  if (!usage || !isPlain(raw) || !isPlain(raw.usageMetadata)) throw Error('MISSING_USAGE')
  const cached = raw.usageMetadata.cachedContentTokenCount
  if (cached === undefined) return usage
  if (!count(cached) || cached > usage.promptTokenCount) throw Error('INVALID_USAGE')
  return {...usage,cachedContentTokenCount:cached}
}

const outcomes=['ifOnMap','ifMissing','ifSeveral','ifUnavailable']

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
  const places:{city:string;area?:unknown}[]=[]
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
    if (stop.city==null || (typeof stop.city==='string' && !stop.city.trim())) continue
    check(typeof stop.city==='string','mapStops')
    places.push({city:stop.city,area:!search || stop.lookup==null ? stop.neighborhood : undefined})
  }
  // Do not shift numbered stops when one town on a route is still unknown.
  const complete=places.length===map.stops.length
  const waitingForTown=map.stops.length===1 && !input.facts?.locations?.length
  // Gemini, not a street detector, chooses whether to ask or show the map.
  // Keep the wire flags understood by existing phones. A location selected
  // manually has exactly the same proof requirement as a search result.
  if ((action==='PICK'||action==='DETAIL') && complete && (places.length || input.facts?.locations?.length) &&
      (turn.status==='ASK' || turn.status==='READY') && Array.isArray(turn.missing)) {
    const missing=turn.missing.filter(k=>k!=='address' && k!=='pin' && k!=='places')
    turn.missing=[...missing,action==='PICK'?'pin':'address']
    turn.status='ASK'
  }
  return {...turn,places:complete?places:[],lookup:complete||waitingForTown?lookup:[],afterMap:map.afterMap}
}

export async function runInterview(input: InterviewInput, transport?: GeminiTransport,
  account?: (usage: Usage)=>void, search?: SearchMap): Promise<InterviewResult> {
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

  const {request} = modelRequest({...input, facts})
  const raw = await transport(request)
  const usage = metering(raw)
  // Bill the actual usage even if the provider refused to answer or the
  // structured result cannot safely be committed to this draft.
  account?.(usage)
  const decision=responsePayload(raw)
  const payload = unpackMap(input,decision)
  // A provider safety stop is an interface state, never a replacement assistant message.
  if (payload.decision==='REVIEW' && !('reply' in payload)) throw Error('CONTENT_REVIEW')
  const offerManual=input.role==='NEED' && isPlain(decision.map) && decision.map.action==='DETAIL' &&
    Array.isArray(payload.places) && payload.places.length>0
  const result = decodeTurn(index,input,facts,payload,usage,offerManual)
  if (search || result.facts.pendingStreet) await resolveMap(input,result,payload.lookup,search,decision.map)
  // Only the selected Gemini sentence leaves this function. A discarded
  // alternative may contain a private address. Never return or store it.
  if (privacyReason(result.reply,'assistant')) throw Error('PRIVATE_REPLY')
  return result
}
