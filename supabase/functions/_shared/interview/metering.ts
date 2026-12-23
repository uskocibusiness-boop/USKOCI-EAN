import { count, usageOf } from '../moderation/provider.ts'
import { isPlain } from './text.ts'
import type { Usage } from './types.ts'

export function metering(raw: unknown): Usage {
  const usage = usageOf(raw)
  if (!usage || !isPlain(raw) || !isPlain(raw.usageMetadata)) throw Error('MISSING_USAGE')
  const cached = raw.usageMetadata.cachedContentTokenCount
  if (cached === undefined) return usage
  if (!count(cached) || cached > usage.promptTokenCount) throw Error('INVALID_USAGE')
  return {...usage,cachedContentTokenCount:cached}
}
