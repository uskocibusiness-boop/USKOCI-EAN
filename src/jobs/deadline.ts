import { instantMillis } from '../region/index.ts'

// Only explicit server deadlines limit an existing action. A flexible
// assignment without a closing instant has no device-derived expiry.
export function deadlineMillis(until?:string|null) {
  if (until == null) return Infinity
  try { return instantMillis(until) } catch { return -Infinity }
}

export function deadlinePassed(until?:string|null,now=Date.now()) {
  return deadlineMillis(until)<=now
}
