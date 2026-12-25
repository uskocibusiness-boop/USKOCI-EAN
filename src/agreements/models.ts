import type { Person } from '../account/models.ts'
import type { AgreementState, Capacity, ExactJobPlace, JobCardData } from '../jobs/models.ts'
import type { CurrencyCode } from '../region/index.ts'
import { instantMillis } from '../region/index.ts'
import { deadlinePassed } from '../jobs/deadline.ts'

type Cancellation = {
  at:string; reason:string|null
} & ({kind:'MUTUAL';byMe:null}|{kind:'UNILATERAL';byMe:boolean})

export type Agreement = {
  id:string; version:number; taskId:string; applicationId:string
  applicationNote?:string
  owner:boolean; person:Person|null; restricted:boolean
  state:AgreementState; updatedAt:string; agreedAt:string; submittedAt:string|null
  covers:number; capacity:Capacity; amount:number; currency:CurrencyCode; basis:'TOTAL'|'HOURLY'
  task:JobCardData; dueAt:string|null; problemAt:string|null; doneAt:string|null; autoDone:boolean
  cancelByMe:boolean|null; cancelUntil:string|null; reviewed:boolean; reviewUntil:string|null; mayReview:boolean
  cancellation?:Cancellation
}

export function cancellationInfo(item:Pick<Agreement,'state'|'restricted'|'cancellation'>) {
  const event = item.cancellation
  if (item.state!=='CANCELLED' || !event || typeof event.at!=='string') return
  if (event.kind==='MUTUAL' ? event.byMe!==null :
    event.kind!=='UNILATERAL' || typeof event.byMe!=='boolean') return
  try { instantMillis(event.at) } catch { return }
  const reason = typeof event.reason==='string' && (!item.restricted || event.byMe===true)
    ? event.reason.trim() || null : null
  return { ...event,reason }
}
export type AgreementEvent = {
  at:string; mine:boolean|null; detail:string|null
  kind:'SUBMITTED'|'AUTO_CONFIRMED'|'CONFIRMED'|'PROBLEM'|'SELECTED'|'CANCELLED'|
    'CANCEL_PROPOSED'|'CANCEL_EXPIRED'|'CANCEL_ACCEPTED'|'CANCEL_DECLINED'|'CANCEL_RETRACTED'
}
export type Review = { mine:boolean; score:number; comment:string|null; published:boolean; at:string }
export type AgreementDetail = Agreement & {
  description:string|null; mediaIds:string[]; exactPlaces:ExactJobPlace[]|null
  hasGroup:boolean; canMessage:boolean; events:AgreementEvent[]; reviews:Review[]
}
export type AgreementAction = 'submit'|'confirm'|'object'|'propose'|'accept'|'decline'|'retract'|'cancel'|'review'

export function agreementBody(g:Pick<Agreement,'id'|'version'|'restricted'>,action:AgreementAction,
  text:string,score:number,shareDetail:boolean) {
  const base={id:g.id,version:g.version,confirm:true}
  const detail=text.trim()
  if (action==='review') return {...base,score,...(detail?{detail}:{})}
  if (!detail || !['object','cancel','propose','submit'].includes(action)) return base
  return {...base,detail,shareDetail:shareDetail && !g.restricted}
}

type Decision = Pick<Agreement,'state'|'mayReview'> & Partial<Pick<Agreement,'cancelUntil'|'reviewUntil'>>

// dueAt is a maintenance target. Only the server can declare a job done.
export function decisionDeadline(g:Decision) {
  if (g.state==='CANCEL_PENDING') return g.cancelUntil
  if (g.state==='DONE' && g.mayReview) return g.reviewUntil
}

export function actions(g:Decision & Pick<Agreement,'owner'|'restricted'|'cancelByMe'>,now=Date.now()):AgreementAction[] {
  const expired=deadlinePassed(decisionDeadline(g),now)
  if (g.state==='DONE') return g.mayReview && !expired ? ['review'] : []
  if (g.state==='CANCELLED') return []
  const choices:AgreementAction[] = []
  if (g.state==='CANCEL_PENDING') {
    if (expired) return ['cancel']
    if (g.cancelByMe) choices.push('retract')
    else if (g.restricted) choices.push('decline')
    else choices.push('accept','decline')
  } else if (g.state==='AWAITING') {
    if (g.owner) return ['confirm','object']
  } else {
    if (!g.owner) choices.push('submit')
    if (g.state==='ACTIVE') choices.push('object')
    if (!g.restricted) choices.push('propose')
  }
  choices.push('cancel')
  return choices
}
