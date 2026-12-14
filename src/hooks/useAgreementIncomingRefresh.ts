import { attemptSync } from '../lib/settle';
import { useSyncRef } from './useSyncRef';
import { useCallback, useRef } from 'react';
import { AppState, Platform } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { createAgreementIncomingRefresh, subscribeAgreementIncomingRefresh } from '../data/agreementIncomingRefresh';
import { subscribeAgreementInvalidations, subscribeInboxAgreementInvalidations } from '../data/agreementInvalidationService';
import type { Izvor } from '../data/ports';
import { sesijaSada, useSesija } from '../store/sesija';
import { publicInboxNotificationId } from '../ui/notifications/publicInboxCopy';

/** Foreground incoming hints complement the focused resource's existing focus /
 * foreground re-read. No permission prompt, registration, polling or read receipt.
 */
/** Loaded when a subscription starts (module scope: React Compiler cannot lower `import()` inside a hook, WI-40). */
const loadNotifications = () => import('expo-notifications');

export function useAgreementIncomingRefresh({ accountId, accountRevision, agreementId, enabled, source, refresh }: {
  accountId: string; accountRevision: number;
  /** A task hub can gain another agreement; null uses one existing RLS-scoped account channel. */
  agreementId: string | null; enabled: boolean;
  source: Pick<Izvor, 'poreklo'>; refresh: () => Promise<void>;
}): void {
  const { sessionEpoch } = useSesija();
  const rendered = useRef({ accountId, accountRevision, agreementId, enabled, source, refresh, sessionEpoch });
  useSyncRef(rendered, { accountId, accountRevision, agreementId, enabled, source, refresh, sessionEpoch });
  useFocusEffect(useCallback(() => {
    if (!enabled || (Platform.OS !== 'ios' && Platform.OS !== 'android')) return;
    let alive = true, foreground = AppState.currentState === 'active';
    let stopIncoming: (() => void) | undefined;
    let stopInvalidations: (() => void) | undefined;
    let coordinator: ReturnType<typeof createAgreementIncomingRefresh> | undefined;
    const stop = () => {
      coordinator?.stop(); coordinator = undefined;
      stopIncoming?.(); stopIncoming = undefined;
      stopInvalidations?.(); stopInvalidations = undefined;
    };
    const current = () => {
      const owner = rendered.current, session = sesijaSada();
      return alive && foreground && AppState.currentState === 'active' && owner.enabled
        && owner.accountId === accountId && owner.accountRevision === accountRevision && owner.agreementId === agreementId
        && owner.source === source && owner.refresh === refresh && owner.sessionEpoch === sessionEpoch
        && session.user?.id === accountId && session.accountRevision === accountRevision && session.sessionEpoch === sessionEpoch;
    };
    const listen = () => {
      stop();
      if (!current()) return;
      coordinator = createAgreementIncomingRefresh({ refresh, isCurrent: current });
      const onHint = coordinator.hint;
      const subscribed = attemptSync(() => {
        stopIncoming = subscribeAgreementIncomingRefresh({
          load: loadNotifications, identifier: publicInboxNotificationId, refresh, isCurrent: current, onHint,
        });
        if (source.poreklo === 'supabase' && current()) {
          const scope = { accountId, accountRevision, sessionEpoch, refresh, isCurrent: current, onHint };
          stopInvalidations = agreementId === null ? subscribeInboxAgreementInvalidations(scope)
            : subscribeAgreementInvalidations({ ...scope, agreementId });
        }
      });
      if (!subscribed) stop();
    };
    const app = AppState.addEventListener('change', state => {
      const nextForeground = state === 'active';
      if (nextForeground === foreground) return;
      foreground = nextForeground;
      if (foreground) listen();
      else stop();
    });
    listen();
    return () => { alive = false; stop(); app.remove(); };
  }, [accountId, accountRevision, agreementId, enabled, source, refresh, sessionEpoch]));
}
