import type { Application, Capacity } from './models.ts'
import { knownCapacity } from '../account/capacity.ts'
import { deadlinePassed } from './deadline.ts'

// Both the declaration and the submitted application use the current options.
// Never replace an explicit choice with a different one on a live refresh.
export function applicationCapacity(available: readonly Capacity[], chosen?: Capacity | null): Capacity | undefined {
  if (chosen != null) return knownCapacity(chosen) && available.includes(chosen) ? chosen : undefined
  return available.length === 1 && knownCapacity(available[0]) ? available[0] : undefined
}

// An application keeps its own declaration after a profile edit. Only the
// applicant may correct it, and only while this exact application is open.
export function canCorrectCapacity(a:Application) {
  return a.mine && !a.blocked && !a.agreementId && a.state==='PENDING' &&
    !!a.task && !a.task.restricted && a.task.state==='OPEN' && a.selectionStatus!=='EXPIRED' && !deadlinePassed(a.task.closesAt) &&
    !!a.capacities?.some(value=>knownCapacity(value) && value!==a.capacity)
}

export function capacityCorrection(a:Application,next?:Capacity) {
  if (!canCorrectCapacity(a) || !knownCapacity(next) || a.capacity===next || !a.capacities?.includes(next)) return
  return {id:a.id,version:a.version,taskVersion:a.taskVersion,capacity:next,confirm:true}
}
