import type { Draft, Outcome, PendingTurn } from './models.ts'

/** A fresh draft includes up to 60 turns. Only its exact last turn can
 * replace the receipt lookup. Earlier, missing or inconsistent records
 * fall back to drafts.turn without mutating the original request. */
export function restoredOutcome(draft: Draft, packet: PendingTurn): Outcome | undefined {
  if (draft.id !== packet.draftId || draft.role !== packet.role) return
  const turn = draft.turns.at(-1)
  if (!turn || turn.requestId !== packet.requestId || turn.text !== packet.text) return
  if (draft.turns.filter(t => t.requestId === packet.requestId).length !== 1) return
  if (turn.state === 'DONE') {
    if (!turn.reply || draft.version !== packet.version + 1) return
  } else if (!['FAILED','STARTED','SENT'].includes(turn.state) || draft.version !== packet.version) return
  return { id:draft.id, state:turn.state, draft }
}
