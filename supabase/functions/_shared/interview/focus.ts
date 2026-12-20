import { isPlain } from './text.ts'
import type { InterviewFacts, InterviewField, InterviewFocus, Role } from './types.ts'

const fields: Record<Role, InterviewField[]> = {
  NEED: ['title','description','service','mode','handoff','places','people','time','duration','price'],
  WORKER: ['bio','service','mode','handoff','capacity','places','radius'],
}

function isIndex(index: unknown): index is number {
  return typeof index === 'number' && Number.isInteger(index) && index >= 0
}

/** Shape is checked before acquiring a turn. Bounds are checked against the
 * server's locked revision, and checked again here for pure module callers. */
export function validFocus(focus: unknown, role: Role, facts?: InterviewFacts): focus is InterviewFocus {
  if (!isPlain(focus) || !fields[role].includes(focus.field as InterviewField)
    || !Object.keys(focus).every(k => ['field','serviceIndex','placeIndex'].includes(k))) return false
  if ('serviceIndex' in focus) {
    if (!isIndex(focus.serviceIndex) || focus.serviceIndex >= (role === 'NEED' ? 1 : 100)
      || !['mode','capacity','service','handoff'].includes(String(focus.field))) return false
    if (facts && focus.serviceIndex >= facts.services.length) return false
  }
  if ('placeIndex' in focus) {
    if (focus.field !== 'places' || !isIndex(focus.placeIndex) || focus.placeIndex >= 1_000_000_000) return false
    if (focus.placeIndex >= 12 && (role === 'NEED' || (facts && !facts.territoryIds))) return false
    if (facts && focus.placeIndex >= ((role === 'NEED' ? facts.locations : facts.areas)?.length ?? 0)) return false
  }
  return true
}
