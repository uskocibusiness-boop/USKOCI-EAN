import { isUuid } from '../alerts/routes.ts'

export type Topic = 'TECHNICAL' | 'SERVICE' | 'REPORT' | 'SAFETY' | 'PRIVACY'
export type TargetKind = 'TASK' | 'PERSON' | 'AGREEMENT' | 'MESSAGE' | 'QUESTION' | 'ANSWER' | 'REVIEW' | 'ASSISTANT'
export type Status = 'RECEIVED' | 'IN_REVIEW' | 'WAITING' | 'DECIDED' | 'APPEAL' | 'CLOSED'
export type Reason = 'RESOLVED' | 'RULE_BREACH' | 'PRIVACY' | 'NO_BREACH' | 'INSUFFICIENT'
export const publicReasons = ['ABUSE','PERSONAL_DATA','SPAM','DANGER','DECEPTION'] as const
export type PublicReason = typeof publicReasons[number]
export type Action = 'reply' | 'request' | 'decide' | 'appeal' | 'close'
export type Report = { kind: TargetKind | null; fields: Record<string,string>; topic?: Topic }
export type Summary = {
  id: string; number: string; topic: Topic; targetKind: TargetKind | null; status: Status
  version: number; updatedAt: string; canClaim: boolean; unread: boolean
  initialNotice?: { kind: 'WARN' | 'SUSPEND' | 'MESSAGE'; version: 1 }
}
export type Inbox = { items: Summary[]; hasMore: boolean; staff: boolean; staffUntil: string | null }
export type Entry = {
  id: string; version: number; role: 'OWNER' | 'AGENT'
  kind: 'OPEN' | 'COMMENT' | 'CLAIM' | 'REQUEST' | 'DECIDE' | 'APPEAL' | 'CLOSE'
  text: string | null; mediaId: string | null; createdAt: string
  outcome: 'ACCEPTED' | 'REJECTED' | null; reason: Reason | null
}
export type Detail = Summary & {
  mine: boolean; events: Entry[]; hasEarlier: boolean; appealed: boolean
  canAppeal: boolean; canReply: boolean; canDecide: boolean; canClose: boolean
  staffUntil: string | null; excerpt: string | null
  notice?: { basis: PublicReason; active: boolean; excerpt: string | null }
  canRestrict?: boolean; ownPrivacy?: boolean; targetChanged?: boolean
  evidence?: { id: string; kind: string; durationMs: number | null }[]
}
export type ActiveDraft = {
  action: Action
  item: Pick<Detail,'id'|'version'|'mine'|'topic'|'targetKind'|'canRestrict'|'ownPrivacy'|'targetChanged'>
    & { isNotice: boolean }
}

const targets = {
  taskId: 'TASK', personId: 'PERSON', agreementId: 'AGREEMENT', messageId: 'MESSAGE',
  questionId: 'QUESTION', answerId: 'ANSWER', reviewId: 'REVIEW',
} as const

// Never spread route parameters into a write. Only one real, typed reference
// can be submitted. A review is identified by the agreement and its author.
export function reportTarget(params: Record<string,unknown>): Report | null {
  if (Object.hasOwn(params,'draftId') || Object.hasOwn(params,'turnId') || Object.hasOwn(params,'segment')) {
    const { draftId, turnId, segment } = params
    if (!isUuid(draftId) || !isUuid(turnId) ||
      (Object.hasOwn(params,'segment') && segment!=='afterMap') ||
      Object.keys(params).some(key => key !== 'draftId' && key !== 'turnId' && key !== 'segment')) return null
    const fields:Record<string,string>={draftId,turnId}
    if (segment==='afterMap') fields.segment=segment
    return { kind: 'ASSISTANT', fields, topic: 'SAFETY' }
  }
  const ids = Object.keys(params).filter(name => name.endsWith('Id') && name !== 'authorId')
  if (ids.length > 1 || ids.some(id => !Object.hasOwn(targets,id))) return null
  const key = ids[0] as keyof typeof targets | undefined
  const fields: Record<string,string> = {}
  if (key) {
    const id = params[key]
    if (!isUuid(id)) return null
    fields[key] = id
  }
  if (key === 'reviewId') {
    if (!isUuid(params.authorId)) return null
    fields.authorId = params.authorId
  } else if (Object.hasOwn(params,'authorId')) return null
  const topic = params.topic
  if (topic !== undefined && topic !== 'TECHNICAL' && topic !== 'PRIVACY' && topic !== 'SERVICE' &&
    topic !== 'SAFETY' && (topic !== 'REPORT' || !key)) return null
  return { kind: key ? targets[key] : null, fields, topic: topic ?? (key ? 'REPORT' : undefined) }
}

export function topics(target: TargetKind | null): Topic[] {
  if (target === 'ASSISTANT') return ['SAFETY']
  return target ? ['REPORT','SAFETY','PRIVACY','SERVICE','TECHNICAL'] : ['SERVICE','TECHNICAL','SAFETY','PRIVACY']
}

export function reasons(topic: Topic, target: TargetKind | null, flags: {
  isNotice?: boolean; canRestrict?: boolean; ownPrivacy?: boolean; targetChanged?: boolean
} = {}): Reason[] {
  if (target === 'ASSISTANT') return ['RESOLVED','NO_BREACH','INSUFFICIENT']
  if (flags.isNotice) return ['RESOLVED','INSUFFICIENT']
  const result: Reason[] = []
  if (target && (topic === 'REPORT' || topic === 'SAFETY') && flags.canRestrict !== false &&
    !flags.targetChanged) result.push('RULE_BREACH')
  if (topic === 'PRIVACY') {
    if (!flags.ownPrivacy || !flags.targetChanged) result.push('PRIVACY')
  }
  else if (topic !== 'REPORT') result.push('RESOLVED')
  if (target && (topic === 'REPORT' || topic === 'SAFETY')) result.push('NO_BREACH')
  result.push('INSUFFICIENT')
  return result
}

export function outcome(reason: Reason) {
  return reason === 'NO_BREACH' || reason === 'INSUFFICIENT' ? 'REJECTED' : 'ACCEPTED'
}

export function actions(item: Pick<Detail,'mine'|'canAppeal'|'canReply'|'canDecide'|'canClose'>): Action[] {
  const result: Action[] = []
  if (item.canReply) result.push('reply')
  if (!item.mine && item.canReply && item.canDecide) result.push('request')
  if (!item.mine && item.canDecide) result.push('decide')
  if (item.mine && item.canAppeal) result.push('appeal')
  if (item.canClose) result.push('close')
  return result
}

export function validText(op: Action | 'create', text: string, photo?: string) {
  const value = text.normalize('NFC').trim()
  if (op === 'close') return !value && !photo
  if (photo && (!isUuid(photo) || (op !== 'create' && op !== 'reply' && op !== 'appeal'))) return false
  const min = op === 'decide' ? 12 : op === 'appeal' || op === 'create' ? 5 : op === 'reply' && photo ? 0 : 1
  const length = Array.from(value).length
  return length >= min && length <= 3000 && !/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/.test(value)
}
