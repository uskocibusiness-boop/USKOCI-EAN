import type { Capacity } from './models.ts'

// Both the declaration and the submitted application use the current options.
// Never replace an explicit choice with a different one on a live refresh.
export function applicationCapacity(available: readonly Capacity[], chosen?: Capacity): Capacity | undefined {
  if (chosen) return available.includes(chosen) ? chosen : undefined
  return available.length === 1 ? available[0] : undefined
}
