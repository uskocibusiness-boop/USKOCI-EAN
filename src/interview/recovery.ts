import type { Draft, InterviewFocus, Outcome, PendingTurn } from './models.ts'

function sameFocus(a:InterviewFocus, b?:InterviewFocus) {
  return !!b && a.field === b.field && a.serviceIndex === b.serviceIndex && a.placeIndex === b.placeIndex
}

/** Display only. Keep the latest attempt in each run so recovery still
 * targets its real request. Receipt checks always use the original turns. */
export function visibleTurns({turns,role,stage,id,version}: Draft, pending?: PendingTurn) {
  // A work profile never has attachments. The same edit can be displayed
  // just once even while its retry is sending or after Gemini answers it.
  const work=role==='WORKER' && stage!=='BLOCK' && stage!=='REVIEW'
  const active=work && pending?.role===role && pending.draftId===id && pending.version===version
    && !pending.chatMediaIds?.length ? pending : undefined
  const outgoing=turns.at(-1)?.requestId===active?.requestId ? undefined : active
  return turns.filter((turn,index)=>{
    const next=turns[index+1]
    if (turn.state!=='FAILED' || !turn.text.trim() || turn.reply!=null || turn.afterMapReply || turn.placesChanged)
      return true
    const retry=next ?? outgoing
    if (!retry || turn.text!==retry.text ||
        (turn.focus ? turn.version==null || !sameFocus(turn.focus,retry.focus) : retry.focus)) return true
    if (!next) return (turn.version!=null && turn.version!==version) || !!turn.chatMediaIds || !!retry.chatMediaIds
    if (turn.version!==next.version) return true
    if (role==='NEED' && stage!=='BLOCK' && stage!=='REVIEW' && next.repeatOf===turn.requestId &&
        ((next.state==='DONE' && !!next.reply) || (next.state==='FAILED' && next.reply==null))) return false
    if (next.afterMapReply || next.placesChanged) return true
    const answered=work && next.state==='DONE' && !!next.reply
    const restored=next===turns.at(-1) && (next.state==='SENT' || next.state==='STARTED')
      && active?.requestId===next.requestId && active.text===next.text
      && (next.version==null || next.version===active.version)
      && (next.focus ? sameFocus(next.focus,active.focus) : !active.focus)
    if (!answered && ((next.state!=='FAILED' && !restored) || next.reply!=null)) return true
    // Failed task attempts may omit their photo IDs. Identical captions
    // alone cannot prove the same attachments. Work profiles have no photos.
    const a=turn.chatMediaIds, b=next.chatMediaIds
    if (!a || !b) return role!=='WORKER' || !!a || !!b
    return a.length!==b.length || a.some((id,i)=>id!==b[i])
  })
}

// Save only editor fields. A later explicit send must establish permissions anew.
export function editableFields(packet:PendingTurn) {
  return { text:packet.text, ...(packet.focus ? {focus:packet.focus} : {}),
    ...(packet.role === 'NEED' && packet.chatMediaIds?.length ? {chatMediaIds:[...packet.chatMediaIds]} : {}) }
}

export function retryFields(packet: PendingTurn, draft?: Draft) {
  const turn = draft?.turns.find(t => t.requestId === packet.requestId)
  if (!draft || draft.id !== packet.draftId || draft.role !== packet.role
    || draft.version !== packet.version || draft.stage === 'PUBLISHED'
    || (turn?.version != null && turn.version !== packet.version)
    || (turn?.focus && !sameFocus(turn.focus,packet.focus))) return { text:packet.text }
  return editableFields(packet)
}

/** A tap can copy the last failed message into the editor, never send it.
 * Text-only history does not carry a revision. A field index always needs
 * the original revision so it can't point to another place or service. */
export function interruptedEdit(draft?: Draft) {
  const turn = draft?.turns.at(-1)
  if (!draft || !['EMPTY','ASK','READY'].includes(draft.stage) || draft.profileChanged ||
    turn?.state !== 'FAILED' || !turn.text.trim()) return
  if ((turn.focus || turn.version != null) && turn.version !== draft.version) return
  return { requestId:turn.requestId, text:turn.text, focus:turn.focus }
}

/** A fresh draft includes up to 60 turns. Only its exact last turn can
 * replace the receipt lookup. Earlier, missing or inconsistent records
 * fall back to drafts.turn without mutating the original request. */
export function restoredOutcome(draft: Draft, packet: PendingTurn): Outcome | undefined {
  if (draft.id !== packet.draftId || draft.role !== packet.role) return
  const turn = draft.turns.at(-1)
  if (!turn || turn.requestId !== packet.requestId || turn.text !== packet.text) return
  if (turn.version != null && turn.version !== packet.version) return
  if (turn.focus && !sameFocus(turn.focus,packet.focus)) return
  if (draft.turns.filter(t => t.requestId === packet.requestId).length !== 1) return
  if (turn.state === 'DONE') {
    const ids = packet.chatMediaIds ?? []
    if ((turn.chatMediaIds?.length ?? 0) !== ids.length || ids.some((id,i) => id !== turn.chatMediaIds?.[i])) return
    if (!turn.reply || draft.version !== packet.version + 1) return
  } else if (!['FAILED','STARTED','SENT'].includes(turn.state) || draft.version !== packet.version) return
  return { id:draft.id, state:turn.state, draft }
}

/** A separate status receipt can refer to an older turn if the draft was
 * edited on another screen. A watcher has no access to pending image IDs. */
export function verifiedTurn(draft:Draft, packet:PendingTurn, state:'DONE'|'FAILED', watchOnly=false) {
  if (draft.id !== packet.draftId || draft.role !== packet.role || !Array.isArray(draft.turns) ||
      !Number.isSafeInteger(draft.version) || draft.version < packet.version + Number(state==='DONE')) return false
  const matching = draft.turns.filter(turn=>turn.requestId===packet.requestId)
  const turn = matching[0]
  if (!turn || matching.length !== 1 || turn.state !== state || turn.text !== packet.text ||
      (turn.version != null && turn.version !== packet.version) ||
      (turn.focus && !sameFocus(turn.focus,packet.focus))) return false
  if (state==='FAILED') return true
  if (typeof turn.reply !== 'string' || !turn.reply.trim()) return false
  const ids = packet.chatMediaIds ?? []
  return watchOnly || (ids.length === (turn.chatMediaIds?.length ?? 0) &&
    ids.every((id,i)=>turn.chatMediaIds?.[i]===id))
}
