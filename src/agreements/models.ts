import type { Person } from '../account/models.ts'
import type { AgreementState, Capacity, JobCardData, JobPlace } from '../jobs/models.ts'
import type { CurrencyCode } from '../region/index.ts'

export type Agreement = {
  id:string; version:number; taskId:string; applicationId:string
  owner:boolean; person:Person|null; restricted:boolean
  state:AgreementState; updatedAt:string; agreedAt:string; submittedAt:string|null
  covers:number; capacity:Capacity; amount:number; currency:CurrencyCode; basis:'TOTAL'|'HOURLY'
  task:JobCardData; dueAt:string|null; problemAt:string|null; doneAt:string|null; autoDone:boolean
  cancelByMe:boolean|null; cancelUntil:string|null; reviewed:boolean; reviewUntil:string|null; mayReview:boolean
}
export type AgreementEvent = {
  at:string; mine:boolean|null; detail:string|null
  kind:'SUBMITTED'|'AUTO_CONFIRMED'|'CONFIRMED'|'PROBLEM'|'SELECTED'|'CANCELLED'|
    'CANCEL_PROPOSED'|'CANCEL_EXPIRED'|'CANCEL_ACCEPTED'|'CANCEL_DECLINED'|'CANCEL_RETRACTED'
}
export type Review = { mine:boolean; score:number; comment:string|null; published:boolean; at:string }
export type AgreementDetail = Agreement & {
  description:string|null; mediaIds:string[]; exactPlaces:JobPlace[]|null
  hasGroup:boolean; canMessage:boolean; events:AgreementEvent[]; reviews:Review[]
}
export type AgreementAction = 'submit'|'confirm'|'object'|'propose'|'accept'|'decline'|'retract'|'cancel'|'review'

export function actions(g:Agreement):AgreementAction[] {
  if (g.state==='DONE') return g.mayReview ? ['review'] : []
  if (g.state==='CANCELLED') return []
  const choices:AgreementAction[] = []
  if (g.state==='CANCEL_PENDING') {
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
