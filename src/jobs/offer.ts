import { parseMoney, type Language } from '../region/index.ts'
import type { Application, Job, Capacity } from './models.ts'
import { knownCapacity } from '../account/capacity.ts'
import { deadlinePassed } from './deadline.ts'

export type TaskAction = 'reopen'|'close'|'cancel'
export type OfferAction = 'select'|'withdraw'|'decline'

export function taskActions(job:Job, now=Date.now()):TaskAction[] {
  if (!job.mine || job.restricted || deadlinePassed(job.closesAt,now) || !(job.free>0)) return []
  // Only cancelled agreements return their slots. Completed work still occupies them.
  const allFree=job.free===job.people
  if (job.state==='CLOSED') return allFree ? ['reopen','cancel'] : ['reopen']
  if (job.state==='OPEN') return allFree ? ['cancel'] : ['close']
  return []
}

export function offerActions(a:Application,now=Date.now()):OfferAction[] {
  if (a.state!=='PENDING' || a.agreementId) return []
  if (a.selectionStatus==='EXPIRED' || deadlinePassed(a.task?.closesAt,now)) return []
  if (a.mine) return ['withdraw']
  if ((a.selectionStatus!==undefined && a.selectionStatus!=='ELIGIBLE') ||
      a.blocked || !a.worker || !a.task || a.task.restricted || a.task.state!=='OPEN' ||
      !Number.isSafeInteger(a.selectionAmount) || !a.selectionAmount || a.selectionAmount < 1 ||
      !knownCapacity(a.capacity)) return ['decline']
  return ['select','decline']
}

export function selectionBody(item:Application) {
  if (!offerActions(item).includes('select')) return
  return {id:item.id,version:item.version,taskVersion:item.taskVersion,amount:item.selectionAmount,
    capacity:item.capacity,confirm:true}
}

// Compare only the part being confirmed. Closing a sheet must not keep
// another person's note, profile or location in a second copy of the row.
export function offerSnapshot({id,version,taskVersion,blocked,selectionAmount,selectionStatus,capacity,mine,state,agreementId}:Application) {
  return {id,version,taskVersion,blocked,selectionAmount,selectionStatus,capacity,mine,state,agreementId}
}

export function sameOffer(previous:ReturnType<typeof offerSnapshot>,current:Application) {
  return previous.id===current.id && previous.version===current.version && previous.taskVersion===current.taskVersion &&
    previous.mine===current.mine && previous.state===current.state && previous.agreementId===current.agreementId &&
    previous.blocked===current.blocked && previous.capacity===current.capacity &&
    previous.selectionAmount===current.selectionAmount && previous.selectionStatus===current.selectionStatus
}

export function applyStatus(job:Job,now=Date.now()) {
  if (job.mine) return 'owner'
  if (job.agreementId) return 'agreed'
  if (job.applicationId) return 'applied'
  if (job.restricted || job.state!=='OPEN' || job.free<1 || deadlinePassed(job.closesAt,now)) return 'closed'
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
  if (!quote || applyStatus(job)!=='available' || !knownCapacity(capacity) || !job.capacities.includes(capacity)) return
  return {taskId:job.id,taskVersion:job.version,capacity,covers,...quote,note:note.trim()||undefined}
}

export const taskReads=['tasks.search','tasks.get','tasks.mine','applications.mine','applications.list',
  'applications.get','home.feed','questions.list'] as const
export const agreementReads=[...taskReads,'agreements.get','agreements.list','agreements.earnings',
  'agreements.reviews','work.person','schedule.days','schedule.list','schedule.get','messages.thread','messages.list'] as const
