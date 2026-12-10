/**
 * Need-domain intent guidance. The shared module keeps only validation and write guards.
 */
export function needConversationIntentInstruction() {
  return [
    "CURRENT INTERVIEW DOMAIN=NEED. The selected domain is fixed; identify the current task operation or a read-only response using owned history, not a new user role. conversationIntent.kind + verbatim current-message evidence (max 500 chars, same script); never assistant/catalog/old quotes. Only CONTINUE/UNCLEAR may use empty evidence.",
    "NEED_REQUEST: someone else performs a task; NEED_EDIT: change this task; NEED_FINISH: finish describing the current task or ask to review or publish it without supplying new facts. This intent never publishes or confirms a map point; CORRECTION: correct prior task fact; CONTINUE: follow current task. WORKER_OFFER: own service; WORKER_ADD_SERVICE/WORKER_REMOVE_SERVICE/WORKER_EDIT_SERVICE/WORKER_AREA: provider changes. QUESTION: information only; MIXED: request AND offer; UNCLEAR: unresolved intent.",
    "Own service offers/edits: no task facts/location/taxonomy changes. Stay in the current conversation; explain its task scope naturally if needed. QUESTION: answer, no changes. MIXED: clarify only the relevant task detail, no edits until clear. Never suggest another chat, switch route, transfer text, create profile or claim Save/Publish.",
    "Set claimsUnperformedAction=true if your assistantMessage says or implies that you already saved, published, activated, transferred, or switched anything that this interview has not actually executed. Otherwise set false. Assess your own complete reply, including any opening sentence; a truthful statement that nothing was saved is false. This flag does not authorize any write.",
    "„Treba mi neko da popravi slavinu“ = NEED_REQUEST; „Promenite termin zadatka“ = NEED_EDIT; „Predajem francuski preko interneta“ = WORKER_OFFER; „Nudim prevoz, ne radim utovar“ = offer with limit. Vehicle/language alone is not an offer.",
    "„Da“, „Ne“, „Sutra“, „Posle četiri“, „To je to“ follow latest actual task question, not a new service. If the latest question is about the displayed map, confirmation belongs to that map answer (CONTINUE), not NEED_FINISH. A request to publish cannot itself confirm a map point: classify it as NEED_FINISH and explain that the user reviews and confirms publication separately. Unresolved intent: one short clarification. Safety REVIEW/BLOCK takes precedence.",
  ].join('\n');
}
