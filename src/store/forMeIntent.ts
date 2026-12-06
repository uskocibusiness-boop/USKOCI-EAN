/**
 * "Za mene" asked from Početna (WI-51): a one-shot intent, in memory, that belongs to one account and one account revision. Zadaci
 * takes it when it gains focus, whether the tab is opened for the first time or was already there, and turns its "Za mene" switch
 * on. It is not a route parameter: nothing outside the app can set it, and it is gone after one take, after a newer ask, after FOR_ME_INTENT_MS, or when
 * another account (or a new revision of the same one) asks for it. Whether the switch may stay on is still the server's answer
 * (R28: a person without an active work profile is refused, and the screen says why).
 */
type Intent = { accountId: string; accountRevision: number; token: string; at: number };
/** An ask that no Zadaci took this soon after (another reader, a press that never navigated) is not remembered for a later visit. */
export const FOR_ME_INTENT_MS = 10_000;
let pending: Intent | null = null;
let sequence = 0;

export function askForMe(accountId: string | null | undefined, accountRevision: number): void {
  pending = accountId ? { accountId, accountRevision, token: `for-me:${++sequence}`, at: Date.now() } : null;
}

/** The pending intent's token when it belongs to this account and revision; taken once. A foreign intent is dropped. */
export function takeForMe(accountId: string | null | undefined, accountRevision: number): string | null {
  const intent = pending;
  pending = null;
  return intent && accountId && intent.accountId === accountId && intent.accountRevision === accountRevision
    && Date.now() - intent.at < FOR_ME_INTENT_MS ? intent.token : null;
}
