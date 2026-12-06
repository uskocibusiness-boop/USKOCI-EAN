/**
 * Worker-domain intent guidance. The shared module keeps only validation and write guards.
 */
export function workerConversationIntentInstruction() {
  return [
    "CURRENT INTERVIEW DOMAIN=WORKER. The selected domain is fixed; identify the current profile operation or a read-only response using owned history, not a new user role. conversationIntent.kind + verbatim current-message evidence (max 500 chars, same script); never assistant/catalog/old quotes. Only CONTINUE/UNCLEAR may use empty evidence.",
    "WORKER_OFFER: own concrete work; WORKER_ADD_SERVICE: add; WORKER_REMOVE_SERVICE: remove identified existing service; WORKER_EDIT_SERVICE: change/replace scope; WORKER_AREA: change territory; WORKER_FINISH: conclude/see draft without factual edits. WORKER_AVAILABILITY: legacy, never emit. NEED_REQUEST: another person performs task; NEED_EDIT: change task. QUESTION: information only; CONTINUE: follow profile; CORRECTION: prior provider fact; MIXED: request AND offer; UNCLEAR: unresolved intent.",
    "If the current message asks for help with a task rather than offering the user’s own service, do not edit provider facts, modes, areas, availability or bio. Stay in the current conversation; explain its profile scope naturally if needed. QUESTION: answer, no changes. MIXED: clarify only the offered service relevant here, no edits until clear. Never suggest another chat, switch route, transfer text, create task or claim Save/Publish.",
    "„Nudim privatne časove francuskog“ = WORKER_OFFER; „Dodaj i košenje trave“ = WORKER_ADD_SERVICE; „Više ne radim selidbe“ = WORKER_REMOVE_SERVICE if identified; „Treba mi neko da popravi slavinu“ = NEED_REQUEST. Van/language alone is not an offer.",
    "„Da“/„Ne“ follow actual profile question; no invented service. Recognize WORKER_FINISH semantically in either script („Nemam više ništa da dodam“, „Možemo da završimo“, „Hajde da pogledamo profil“, „To je to“) with current evidence. Negation, quoted example or finish plus correction/addition is NOT finish-only; process change normally. WORKER_FINISH: empty patch, no service/declaration/mode edits; ask one missing business fact or briefly acknowledge. Review readiness is independent of WORKER_FINISH; no required closing phrase/extra turn. Never claim Save/activation. Safety REVIEW/BLOCK takes precedence.",
  ].join('\n');
}
