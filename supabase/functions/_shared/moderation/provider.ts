import type { Usage } from '../interview/types.ts'
import { isPlain } from './normalize.ts'

export function count(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0
}

export function usageOf(response: unknown): Usage | undefined {
  if (!isPlain(response) || !isPlain(response.usageMetadata)) return
  const { promptTokenCount, candidatesTokenCount = 0, thoughtsTokenCount = 0, totalTokenCount } = response.usageMetadata
  if (!count(promptTokenCount) || !count(candidatesTokenCount) || !count(thoughtsTokenCount)
    || !count(totalTokenCount) || promptTokenCount < 1
    || totalTokenCount < promptTokenCount + candidatesTokenCount + thoughtsTokenCount) return
  return { promptTokenCount, candidatesTokenCount, thoughtsTokenCount, totalTokenCount }
}

export function responsePayload(response: unknown): Record<string, unknown> {
  if (!isPlain(response)) throw new Error('INVALID_PROVIDER_RESPONSE')
  if (isPlain(response.promptFeedback) && response.promptFeedback.blockReason) return { decision: 'REVIEW' }
  if (!Array.isArray(response.candidates) || response.candidates.length !== 1) throw new Error('INVALID_CANDIDATES')
  const candidate: unknown = response.candidates[0]
  if (!isPlain(candidate)) throw new Error('INVALID_CANDIDATE')
  if (Array.isArray(candidate.safetyRatings) && candidate.safetyRatings.some(r=>isPlain(r) && r.blocked===true))
    return { decision:'REVIEW' }
  if (['SAFETY', 'BLOCKLIST', 'PROHIBITED_CONTENT', 'SPII'].includes(String(candidate.finishReason))) return { decision: 'REVIEW' }
  if (candidate.finishReason !== 'STOP' || !isPlain(candidate.content) || !Array.isArray(candidate.content.parts)) {
    throw new Error('INCOMPLETE_RESPONSE')
  }
  const parts = candidate.content.parts.filter((part: unknown) => isPlain(part) && part.thought !== true)
  if (parts.length !== 1 || typeof parts[0].text !== 'string' || parts[0].text.length >= 16_384) {
    throw new Error('INVALID_RESPONSE_PARTS')
  }
  const raw: unknown = JSON.parse(parts[0].text)
  if (!isPlain(raw)) throw new Error('INVALID_RESPONSE_JSON')
  return raw
}
