import type { GeminiTransport } from '../_shared/interview/types.ts'
import { checkPublicText, moderatePublic, type PublicInput } from '../_shared/moderation/index.ts'
import { isPlain } from '../_shared/moderation/normalize.ts'

export interface QuestionRequest {
  requestId: string
  taskId: string
  version: number
  questionId?: string
  text: string
}

type QuestionReceipt = { id: string } | { error: string }
type Step = (phase: 'begin' | 'reserve' | 'finish' | 'fail', extra?: Record<string,unknown>) => Promise<unknown>
type Transport = (reserve: (model: string, tokens: number) => Promise<boolean>) => GeminiTransport | undefined

/** The caller may submit the text, never the author, public terms or verdict. */
export function parseQuestion(body: Record<string, unknown>, uuid: RegExp): QuestionRequest | undefined {
  const { requestId, taskId, version, questionId, text } = body
  if (Object.keys(body).some(k => !['requestId','taskId','version','questionId','text'].includes(k))
    || typeof requestId !== 'string' || !uuid.test(requestId)
    || typeof taskId !== 'string' || !uuid.test(taskId)
    || typeof version !== 'number' || !Number.isSafeInteger(version) || version < 1 || version > 2_147_483_647
    || (questionId !== undefined && (typeof questionId !== 'string' || !uuid.test(questionId)))
    || typeof text !== 'string' || /[\p{Cs}\p{Cc}]/u.test(text.replace(/[\n\r\t]/g, ''))) return
  const value = text.normalize('NFC').trim().replace(/\s+/gu, ' ')
  if (!value || Array.from(value).length > (questionId ? 1000 : 500)) return
  return { requestId, taskId, version, ...(questionId ? { questionId } : {}), text: value }
}

// A production flag alone cannot opt a local development stack into paid calls.
export function questionAIEnabled(flag: string | undefined, origin: string | undefined): boolean {
  if (flag !== 'enabled' || !origin) return false
  try {
    const url = new URL(origin)
    return url.protocol === 'https:' && /^[a-z0-9-]+\.supabase\.co$/.test(url.hostname)
  } catch { return false }
}

function receipt(value: unknown): QuestionReceipt {
  if (isPlain(value)) {
    if (typeof value.error === 'string' && /^[A-Z_]{2,48}$/.test(value.error)) return { error: value.error }
    if (typeof value.id === 'string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(value.id)) return { id: value.id }
  }
  throw new Error('INVALID_QUESTION_RECEIPT')
}

export async function processQuestion(
  request: QuestionRequest, step: Step, provider?: Transport,
): Promise<QuestionReceipt> {
  const early = checkPublicText(request.text)
  if (early.decision !== 'ALLOW') return { error: 'PUBLIC_' + early.reason }
  const start = await step('begin')
  if (!isPlain(start) || start.state !== 'ACQUIRED') return receipt(start)
  let outcome
  try {
    const kind = request.questionId ? 'ANSWER' : 'QUESTION'
    if (start.kind !== kind || start.text !== request.text
      || (kind === 'ANSWER' && (!isPlain(start.terms) || typeof start.question !== 'string' || !start.question))) {
      throw new Error('MISSING_QUESTION_CONTEXT')
    }
    const context = start as unknown as PublicInput
    const transport = provider?.(async (model, reserve) => {
      const answer = await step('reserve', { model, reserve })
      return isPlain(answer) && answer.allowed === true
    })
    outcome = await moderatePublic(context, transport)
  } catch {
    await step('fail').catch(() => {})
    return { error: 'PUBLIC_UNCONFIRMED' }
  }
  const { decision, reason, source, usage } = outcome
  // Do not send presentation strings, safe excerpts or the full model reply
  // back to Postgres. An indeterminate write is retried by receipt, not by AI.
  const saved = await step('finish', { result: { decision, reason, source, ...(usage ? { usage } : {}) } })
  if (decision !== 'ALLOW') return { error: 'PUBLIC_' + reason }
  return receipt(saved)
}
