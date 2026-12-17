import { useEffect } from 'react';
import { changeAreasOf, markChanged } from '../data/changeBus';
import { subscribeInboxSignal } from '../data/inboxSignalService';
import { subscribeInboxAgreementInvalidations } from '../data/agreementInvalidationService';
import { useSesija } from '../store/sesija';

/**
 * One listener for the whole signed-in app (17.12.2026): every server event for this account marks the parts of the app it
 * concerns as changed, so the screens showing them read again at once, and screens that show nothing of it stay as they are.
 * Two channels, each joined once for the app instead of once per screen visit: the account's event hint (with its type) and
 * the changes of the account's own Dogovori.
 */
/** How long after joining a catch-up hint is still the first join's (the app's first reads are still landing). */
const FIRST_JOIN_MS = 8_000;

export function useChangeSignal(): void {
  const { user, accountRevision, sessionEpoch } = useSesija();
  const accountId = user?.id;
  useEffect(() => {
    if (!accountId) return;
    let alive = true;
    const isCurrent = () => alive;
    const stopEvents = subscribeInboxSignal({ accountId, accountRevision, isCurrent,
      onHint: eventType => markChanged(changeAreasOf(eventType)) });
    // The channel says "you may have missed something" when it joins; the first join follows the screens' own first reads,
    // so only a later (re)join or a real change marks anything.
    const joinedAt = Date.now();
    const stopAgreements = subscribeInboxAgreementInvalidations({ accountId, accountRevision, sessionEpoch, isCurrent,
      refresh: async () => {}, onHint: () => {
        if (Date.now() - joinedAt < FIRST_JOIN_MS) return;
        markChanged(['agreements', 'tasks', 'applications', 'messages']);
      } });
    return () => { alive = false; stopEvents(); stopAgreements(); };
  }, [accountId, accountRevision, sessionEpoch]);
}
