import { knownCapacity } from '../account/capacity.ts'
import { formatDateTime, isCurrencyCode, markets, type Language, type MarketCode } from '../region/index.ts'
import type { Application } from './models.ts'

// Only the applicant's own fields survive an unavailable listing. Keep a
// stale result from a previous account out of both the view and its actions.
export function ownSubmission(item:Application,userId:string,market:MarketCode,language:Language) {
  if (item.mine!==true || !userId || item.worker?.id!==userId) return
  let date:string|undefined
  try {
    date=formatDateTime(item.appliedAt,markets[market].timeZone,language)
  } catch {
    // No submission timestamp is preferable to guessing from the last edit.
  }
  const {amount,basis,currency,minimum,capacity,note}=item
  return {
    date,
    price:Number.isSafeInteger(amount) && amount>0 && isCurrencyCode(currency) &&
      (basis==='TOTAL' || basis==='HOURLY') ? {amount,basis,currency} : undefined,
    minimum:Number.isSafeInteger(minimum) && minimum>0 && minimum<amount ? minimum : undefined,
    capacity:knownCapacity(capacity) ? capacity : undefined,
    note:typeof note==='string' ? note.trim() || undefined : undefined,
  }
}
