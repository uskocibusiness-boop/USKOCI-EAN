import { privacyReason } from '../moderation/privacy.ts'
import { mentionsPhrase, pendingStreet } from './map-request.ts'
import { clean, isPlain } from './text.ts'
import type { InterviewInput, InterviewResult, MapSuggestion } from './types.ts'

export type SearchMap = (query: string) => Promise<MapSuggestion>

/** The model supplies its own sentences for the actual outcomes of a lookup.
 * Never invent text on the server or pass provider labels back to the model.
 * Only this turn's validated private phrases can cause a search. */
export async function resolveMap(input: InterviewInput, result: InterviewResult, raw: unknown, search: SearchMap) {
  if (!input.locationAllowed || !input.requestId || input.role !== 'NEED' || !Array.isArray(raw)
    || (result.status !== 'ASK' && result.status !== 'READY')) return
  const pending = pendingStreet(input)
  const exposesPhrase = (sentence:string) => raw.some(h => isPlain(h) && typeof h.phrase==='string' &&
    mentionsPhrase(sentence,pending && h.stop===pending.stop && h.extend===true && h.phrase==='' ? pending.phrase : h.phrase))
  // A street without a city is ambiguous even before a provider request.
  // Use only the question Gemini supplied for the missing context.
  if (result.facts.pendingStreet && !result.facts.locations?.length && result.status==='ASK') {
    const hint=raw.find(h=>isPlain(h) && h.stop===result.facts.pendingStreet?.stop)
    const clarify=isPlain(hint)?hint.ifSeveral:undefined
    if ((privacyReason(result.reply,'assistant') || exposesPhrase(result.reply)) &&
        typeof clarify==='string' && clean(clarify,600) && !privacyReason(clarify,'assistant') &&
        !exposesPhrase(clarify)) result.reply=clarify
    return
  }
  const request=result.facts.mapRequest
  if (!request || request.turnId!==input.requestId || request.suggestions) return
  const suggestions: (MapSuggestion | null)[] = request.queries.map(()=>null)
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
    if (offline) {
      suggestions[index]='unavailable'
      continue
    }
    const hint = raw.find(row=>isPlain(row) && row.stop===index+1)
    if (!isPlain(hint)) continue
    let found: MapSuggestion
    try { found = await search(query) }
    catch { found = 'unavailable' }
    suggestions[index] = found
    if (found === 'unavailable') {
      offline = true
    }
    if (unresolved) continue
    // The default reply asks for clarification. A confirmation may only be
    // shown after every lookup returned a point, including retained stops.
    if (typeof found === 'string') {
      unresolved = true
      if (found!=='unavailable' && result.status==='ASK' && !result.missing.includes('address')) result.missing = [...result.missing,'address']
    }
    const question = found === 'unavailable' ? hint.ifUnavailable :
      found === 'missing' ? hint.ifMissing : found === 'several' ? hint.ifSeveral : hint.ifOnMap
    if (typeof question !== 'string' || !clean(question,600) || privacyReason(question,'assistant') || exposesPhrase(question)) continue
    if (unresolved) result.reply = question
    else onMap ??= question
  }
  if (onMap && !suggestions.some(s=>typeof s==='string')) result.reply = onMap
  request.suggestions = suggestions
}
