import { privacyReason } from '../moderation/privacy.ts'
import { clean, isPlain } from './text.ts'
import type { InterviewInput, InterviewResult, MapSuggestion } from './types.ts'

export type SearchMap = (query: string) => Promise<MapSuggestion>

/** The model supplies its own sentences for the actual outcomes of a lookup.
 * Never invent text on the server or pass provider labels back to the model.
 * Only this turn's validated private phrases can cause a search. */
export async function resolveMap(input: InterviewInput, result: InterviewResult, raw: unknown, search: SearchMap) {
  const request = result.facts.mapRequest
  if (!request || !input.locationAllowed || !input.requestId || request.turnId !== input.requestId
    || input.role !== 'NEED' || !Array.isArray(raw) || request.suggestions
    || (result.status !== 'ASK' && result.status !== 'READY')) return
  const suggestions: (MapSuggestion | null)[] = request.queries.map(()=>null)
  let asked = false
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
      continue
    }
    if (asked || (found !== 'several' && found !== 'missing')) continue
    // READY only unlocks the preview. A validated pin is separately required
    // for publication. Choosing it manually must not require another model call.
    if (result.status==='ASK' && !result.missing.includes('address')) result.missing = [...result.missing,'address']
    const question = found === 'several' ? hint.ifSeveral : hint.ifMissing
    if (typeof question !== 'string' || !clean(question,600) || privacyReason(question,'assistant')
      || (typeof hint.phrase === 'string' && hint.phrase.length>2
        && question.toLowerCase().includes(hint.phrase.toLowerCase()))) continue
    result.reply = question
    asked = true
  }
  request.suggestions = suggestions
}
