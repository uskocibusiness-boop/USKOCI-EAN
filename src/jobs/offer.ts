import { parseMoney, type Language } from '../region/index.ts'
import type { Application, Job, Capacity } from './models.ts'

export type TaskAction = 'reopen'|'close'|'cancel'
export type OfferAction = 'select'|'withdraw'|'decline'

export function taskAction(job:Job, now=Date.now()):TaskAction|undefined {
  if (!job.mine || job.restricted) return
  const inTime = !job.closesAt || Date.parse(job.closesAt)>now
  if (job.state==='CLOSED' && inTime && job.free>0) return 'reopen'
  if (job.state==='OPEN' && inTime && job.free>0) return job.free===job.people ? 'cancel' : 'close'
}

export function offerActions(a:Application):OfferAction[] {
  if (a.state!=='PENDING' || a.agreementId) return []
  if (a.mine) return ['withdraw']
  if (a.blocked || !a.worker || a.selectionAmount==null) return ['decline']
  return ['select','decline']
}

export function applyStatus(job:Job) {
  if (job.mine) return 'owner'
  if (job.agreementId) return 'agreed'
  if (job.applicationId) return 'applied'
  if (job.restricted || job.state!=='OPEN' || job.free<1) return 'closed'
  if (job.calendarConflict) return 'conflict'
  if (!job.capacities.length) return 'unavailable'
  return job.workActive ? 'available' : 'profile'
}

// The server assigns concrete seats inside a transaction. The highest and
// lowest totals may differ when indivisible minor units remain in the budget.
export function quotation(job:Job,covers:number,offer:string,language:Language) {
  if (!Number.isInteger(covers) || covers<1 || covers>job.free) return
  const open=job.priceMode==='OFFERS'
  const amount=open ? parseMoney(offer,job.currency,language)?.minor : job.slotPrices?.[covers-1]
  const minimum=open ? amount : job.minimumPrices?.[covers-1]
  if (!amount || !minimum || minimum>amount) return
  const basis=job.basis==='HOURLY' ? 'HOURLY' as const : 'TOTAL' as const
  return {currency:job.currency,amount,minimum,basis}
}

export function applicationBody(job:Job,capacity:Capacity|undefined,covers:number,offer:string,note:string,language:Language) {
  const quote=quotation(job,covers,offer,language)
  if (!quote || applyStatus(job)!=='available' || !capacity || !job.capacities.includes(capacity)) return
  return {taskId:job.id,taskVersion:job.version,capacity,covers,...quote,note:note.trim()||undefined}
}

export const taskReads=['tasks.search','tasks.get','tasks.mine','applications.mine','applications.list',
  'applications.get','home.feed','questions.list'] as const
export const agreementReads=[...taskReads,'agreements.get','agreements.list','agreements.earnings',
  'agreements.reviews','schedule.days','schedule.list','schedule.get','messages.thread','messages.list'] as const
