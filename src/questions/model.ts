import type { Job } from '../jobs/models.ts'
import { checkParticipantText } from '../../supabase/functions/_shared/moderation/policy.ts'

export type Question = {
  id: string
  taskId: string
  mine: boolean
  text: string
  at: string
  answer: string | null
  answeredAt: string | null
  canAnswer: boolean
}

type Subject = Pick<Job,'id'|'version'|'mine'|'state'|'free'|'closesAt'>

export type Submission = {
  requestId: string
  taskId: string
  version: number
  text: string
  questionId?: string
}

/** Undefined comes from older task views. An empty first page is authoritative.
 * Keep the original timestamp, including any Postgres microseconds. */
export function questionCursor(first: Question[] | undefined, limit: number) {
  if (!first) return {}
  return first.length === 25 && limit > first.length ? { before:first[24]!.at } : null
}

export function questionRows(taskId:string, first:Question[] | undefined, tail:Question[]) {
  const seen = new Set<string>()
  const rows:Question[]=[]
  // Older task pages may still carry a person. Neither the list nor the
  // reply editor needs that identity. Reports refer only to the question.
  for (const row of [...first ?? [],...tail]) {
    if (row.taskId !== taskId || seen.has(row.id)) continue
    const { id,mine,text,at,answer,answeredAt,canAnswer }=row
    seen.add(id)
    rows.push({ id,taskId,mine,text,at,answer,answeredAt,canAnswer })
  }
  return rows
}

export function refreshTail(first:Question[] | undefined, questionId?:string) {
  return !first || (!!questionId && !first.some(q => q.id === questionId))
}

export function writable(job: Subject, question?: Question, now = Date.now()) {
  if (job.state !== 'OPEN' || job.free < 1 || (job.closesAt && !(Date.parse(job.closesAt) > now))) return false
  return question ? job.mine && question.taskId === job.id && !question.mine && question.canAnswer
    && question.answer === null : !job.mine
}

export const normalText = (value:string) => value.normalize('NFC').trim().replace(/\s+/gu,' ')
export const limitFor = (questionId?:string) => questionId ? 1000 : 500

/** Project a single intention. Even when a retry follows a version change,
 * the old id can only be used with its original version and content. */
export function prepare(
  job: Subject, question: Question | undefined, value: string,
  id: () => string, retry?: Submission,
): { body: Submission } | { code: string } {
  const text = normalText(value)
  if (retry) {
    if (job.id !== retry.taskId || question?.id !== retry.questionId || text !== retry.text) return { code:'REQUEST_REUSED' }
    return { body:retry }
  }
  if (!writable(job,question)) return { code:'UNAVAILABLE' }
  if (Array.from(text).length > limitFor(question?.id)) return { code:'INVALID_INPUT' }
  const check = checkParticipantText(text)
  if (check.decision !== 'ALLOW') return { code:'PUBLIC_' + check.reason }
  return { body:{ requestId:id(), taskId:job.id, version:job.version, text, ...(question ? {questionId:question.id} : {}) } }
}

export function receiptMatches(body: Submission, value: unknown) {
  return !!value && typeof value === 'object' && 'id' in value && typeof value.id === 'string'
    && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(value.id)
    && (!body.questionId || body.questionId === value.id)
}
