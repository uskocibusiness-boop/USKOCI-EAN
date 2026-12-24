import type { Capacity } from './models.ts'
import { knownCapacity } from '../account/capacity.ts'

// Both the declaration and the submitted application use the current options.
// Never replace an explicit choice with a different one on a live refresh.
export function applicationCapacity(available: readonly Capacity[], chosen?: Capacity | null): Capacity | undefined {
  // A single permitted option is still not the applicant's declaration.
  return knownCapacity(chosen) && available.includes(chosen) ? chosen : undefined
}
