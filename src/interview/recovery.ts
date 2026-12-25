import { mapAnswer, type Draft, type InterviewFocus, type Outcome, type PendingTurn, type Turn } from './models.ts'

/** A watcher cannot repeat a request and does not know the sending device's grants. */
function answeredTurn(turn:Turn,packet:PendingTurn,watchOnly=false) {
  if (!turn.mapAck) return typeof turn.reply==='string' && !!turn.reply.trim()
  return packet.role==='NEED' && mapAnswer(turn) &&
    (watchOnly || (packet.locationAllowed===true && packet.inlineLookup===true && packet.mapAck===true))
}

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
    if (turn.state!=='FAILED' || turn.reply!=null || turn.afterMapReply || turn.placesChanged)
      return true
    const retry=next ?? outgoing
    if (!retry || turn.text!==retry.text ||
        (turn.focus ? turn.version==null || !sameFocus(turn.focus,retry.focus) : retry.focus)) return true
    if (!next) return !turn.text.trim() || (turn.version!=null && turn.version!==version) ||
      !!turn.chatMediaIds || !!retry.chatMediaIds
    if (turn.version!==next.version) return true
    // Only the server can verify both location consent and the ordered
    // attachments, including when there was no caption.
    if (role==='NEED') {
      if (stage==='BLOCK' || stage==='REVIEW' || next.repeatOf!==turn.requestId) return true
      const ids=turn.chatMediaIds
      if (ids && (ids.length!==next.chatMediaIds?.length || ids.some((id,i)=>id!==next.chatMediaIds?.[i]))) return true
      return !((next.state==='DONE' && (!!next.reply || mapAnswer(next))) || (next.state==='FAILED' && next.reply==null))
    }
    if (!turn.text.trim() || next.afterMapReply || next.placesChanged || turn.chatMediaIds || next.chatMediaIds) return true
    const answered=work && next.state==='DONE' && !!next.reply
    const restored=next===turns.at(-1) && (next.state==='SENT' || next.state==='STARTED')
      && active?.requestId===next.requestId && active.text===next.text
      && (next.version==null || next.version===active.version)
      && (next.focus ? sameFocus(next.focus,active.focus) : !active.focus)
    return !answered && ((next.state!=='FAILED' && !restored) || next.reply!=null)
  })
}

// A different device may have retried this exact failure while we were away.
// Never consume a free-standing edit, an attachment, or a similar later turn.
export function answeredRetry(draft:Draft|undefined, id:string|undefined,
  input:Pick<PendingTurn,'version'|'text'|'chatMediaIds'|'focus'>) {
  if (!draft || !id || draft.version<=input.version || !input.text || input.chatMediaIds?.length ||
      draft.stage==='BLOCK' || draft.stage==='REVIEW') return false
  const first=draft.turns.findIndex(t=>t.requestId===id)
  if (first<0 || draft.turns[first]?.state!=='FAILED') return false
  for (let i=first;i<draft.turns.length;i++) {
    const turn=draft.turns[i]!
    if (turn.version!==input.version || turn.text!==input.text || turn.chatMediaIds?.length ||
        (input.focus ? !sameFocus(input.focus,turn.focus) : turn.focus)) return false
    if (i>first && draft.role==='NEED' && turn.repeatOf!==draft.turns[i-1]!.requestId) return false
    if (turn.state==='DONE') return !!turn.reply?.trim() || (draft.role==='NEED' && mapAnswer(turn))
    if (turn.state!=='FAILED' || turn.reply!=null || turn.afterMapReply || turn.placesChanged) return false
  }
  return false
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
 * Legacy text-only history can omit the revision. A field index always needs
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
    if (!answeredTurn(turn,packet) || draft.version !== packet.version + 1) return
  } else if (!['FAILED','STARTED','SENT'].includes(turn.state) || draft.version !== packet.version) return
  return { id:draft.id, state:turn.state, draft }
}

// JSON object order can differ between a receipt and a history read.
// Compare the data in place, without retaining the previous private draft.
function sameData(a:unknown,b:unknown):boolean {
  if (a===b) return true
  if (!a || !b || typeof a!=='object' || typeof b!=='object' || Array.isArray(a)!==Array.isArray(b)) return false
  return Object.keys(a).length===Object.keys(b).length && Object.entries(a).every(([key,value])=>
    Object.hasOwn(b,key) && sameData(value,(b as Record<string,unknown>)[key]))
}

export type ReviewField='Cena'|'Broj osoba'|'Termin'|'Trajanje'|'Naslov'|'Opis'

function fieldsOf({priceMode,price,priceBasis,people,schedule,durationMinutes,title,description,...other}:Draft['facts']) {
  return {payment:[priceMode,price,priceBasis],people,schedule,durationMinutes,title,description,other}
}

function sameInstant(a?:string,b?:string) {
  return a===b || (!!a && !!b && Date.parse(a)===Date.parse(b))
}

/** Compare only consecutive, confirmed reviews on this screen. An empty
 * list means unchanged. When we cannot name every edit, keep the usual
 * heading. Neither the prompt nor the assistant's prose is evidence. */
export function reviewChanges(before:Draft|undefined,after:Draft,packet:PendingTurn):ReviewField[]|undefined {
  const last=after.turns.at(-1)
  if (!before || before.stage!=='READY' || after.stage!=='READY' || before.id!==after.id || before.role!==after.role ||
    packet.draftId!==before.id || packet.role!==before.role ||
    before.market!==after.market || before.baseProfileVersion!==after.baseProfileVersion ||
    before.version!==packet.version || after.version!==packet.version+1 ||
    last?.requestId!==packet.requestId || last.state!=='DONE' ||
    !sameData(before.points,after.points) || !sameData(before.mediaIds,after.mediaIds) ||
    !sameData(before.publicMediaIds,after.publicMediaIds)) return
  if (sameData(before.facts,after.facts)) return []
  if (before.role!=='NEED' || before.missing.length || after.missing.length) return
  const a=fieldsOf(before.facts),b=fieldsOf(after.facts)
  if (!sameData(a.other,b.other)) return
  const changes:ReviewField[]=[]
  if (!sameData(a.payment,b.payment)) changes.push('Cena')
  if (a.people!==b.people) changes.push('Broj osoba')
  if (!sameData(a.schedule,b.schedule)) {
    if (a.schedule?.kind===b.schedule?.kind && sameInstant(a.schedule?.startsAt,b.schedule?.startsAt) &&
      sameInstant(a.schedule?.endsAt,b.schedule?.endsAt)) return
    changes.push('Termin')
  }
  if (a.durationMinutes!==b.durationMinutes) changes.push('Trajanje')
  if (a.title!==b.title) changes.push('Naslov')
  if (a.description!==b.description) changes.push('Opis')
  if (changes.length && changes.length<=2) return changes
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
  if (!answeredTurn(turn,packet,watchOnly)) return false
  const ids = packet.chatMediaIds ?? []
  return watchOnly || (ids.length === (turn.chatMediaIds?.length ?? 0) &&
    ids.every((id,i)=>turn.chatMediaIds?.[i]===id))
}
