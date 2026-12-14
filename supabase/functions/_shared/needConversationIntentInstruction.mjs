/**
 * Need-domain intent guidance. The shared module keeps only validation and write guards.
 */
export function needConversationIntentInstruction() {
  return [
    "CURRENT INTERVIEW DOMAIN=NEED. The selected domain is fixed; identify the current task operation or a read-only response using owned history, not a new user role. Return only conversationIntent.kind. Do not manufacture a quote or citation.",
    "NEED_REQUEST: someone else performs a task; NEED_EDIT: change this task; NEED_FINISH: finish describing the current task or ask to review or publish it without supplying new facts. This intent does not confirm a map point; CORRECTION: correct prior task fact; CONTINUE: follow current task. WORKER_OFFER: own service; WORKER_ADD_SERVICE/WORKER_REMOVE_SERVICE/WORKER_EDIT_SERVICE/WORKER_AREA: provider changes. QUESTION: answer an information question; if the same message also supplies an independent task fact, include that fact in the structured proposal. MIXED: request AND offer; UNCLEAR: unresolved intent.",
    "Own service offers/edits: no task facts/location/taxonomy changes. Stay in the current conversation; explain its task scope naturally if needed. A pure QUESTION has no changes; a question with independent task facts is not MIXED. MIXED means an unresolved request-and-offer combination: clarify the actual task. Do not switch role, transfer text or create a profile.",
    "claimsUnperformedAction describes whether assistantMessage, including its opening, claims a business action or review readiness not supported by the supplied state. True only for such a claim, otherwise false.",
    "„Treba mi neko da popravi slavinu“ = NEED_REQUEST; „Promenite termin zadatka“ = NEED_EDIT; „Predajem francuski preko interneta“ = WORKER_OFFER; „Nudim prevoz, ne radim utovar“ = offer with limit. Vehicle/language alone is not an offer.",
    "„Da“, „Ne“, „Sutra“, „Posle četiri“, „To je to“ follow latest actual task question, not a new service. If the latest question is about the displayed map, confirmation belongs to that map answer (CONTINUE), not NEED_FINISH. A request to publish is NEED_FINISH, not map confirmation. Clarify genuinely unresolved intent. Safety REVIEW/BLOCK takes precedence.",
  ].join('\n');
}
