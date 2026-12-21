import { privacyReason } from '../moderation/privacy.ts'
import { count, responsePayload, usageOf } from '../moderation/provider.ts'
import { isCurrencyCode, isLanguage, isMarketCode, markets } from '../region/markets.ts'
import { validFocus } from './focus.ts'
import { indexCatalog } from './catalog.ts'
import { resolveMap, type SearchMap } from './map-search.ts'
import { modelRequest } from './gemini.ts'
import { decodeTurn } from './response.ts'
import { storedService } from './services.ts'
import { isPlain } from './text.ts'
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
  const payload = responsePayload(raw)
  // A provider safety stop is an interface state, never a replacement assistant message.
  if (payload.decision==='REVIEW' && !('reply' in payload)) throw Error('CONTENT_REVIEW')
  const result = decodeTurn(index,input,facts,payload,usage)
  if (search) await resolveMap(input,result,payload.lookup,search)
  // Only the selected Gemini sentence leaves this function. A discarded
  // alternative may contain a private address. Never return or store it.
  if (privacyReason(result.reply,'assistant')) throw Error('PRIVATE_REPLY')
  return result
}
