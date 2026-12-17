import { AppState } from 'react-native';
import { sesijaSada } from '../store/sesija';
import { uuid } from './serverReceipt';
import { supabaseKlijent } from './supabaseClient';

/**
 * WI-39 (owner, 06.12.2026: the notification list refreshes itself when something new arrives, without polling).
 * A new server event sends one empty private Broadcast "changed" on `inbox:<account>`; RLS lets only that account join.
 * The hint carries nothing to show: the owner of the list re-reads it through the existing inbox RPC. One channel per
 * account is shared by every mounted reader (the bell and the list), and it closes with the last of them.
 */
export type InboxSignalScope = {
  accountId: string; accountRevision: number;
  /** The caller's own focus/role/account fence. */
  isCurrent: () => boolean;
  /** The event type the server named (17.12.2026), or nothing for a catch-up after a reconnect. */
  onHint: (eventType?: string) => void;
};
export type InboxSignalTransport = {
  broadcast: (callback: (eventType?: string) => void) => void;
  subscribe: (callback: (status: string) => void) => void;
  remove: () => unknown;
};
type Owner = { accountId: string | null; accountRevision: number };
type Dependencies = {
  open: (topic: string) => InboxSignalTransport;
  owner: () => Owner;
  activity: () => string | null;
};
const revision = (value: number) => Number.isSafeInteger(value) && value >= 0;

export function createInboxSignalService(dependencies: Dependencies) {
  type Hub = { key: string; channel: InboxSignalTransport | null; listeners: Set<InboxSignalScope>; joined: boolean };
  let hub: Hub | null = null;
  const close = (old: Hub) => {
    if (hub === old) hub = null;
    old.listeners.clear();
    const channel = old.channel; old.channel = null;
    try { void Promise.resolve(channel?.remove()).catch(() => undefined); } catch { /* Nothing retained can act. */ }
  };
  const live = (scope: InboxSignalScope) => {
    try {
      const owner = dependencies.owner();
      return dependencies.activity() === 'active' && scope.isCurrent() && owner.accountId === scope.accountId
        && owner.accountRevision === scope.accountRevision;
    } catch { return false; }
  };
  const deliver = (target: Hub, eventType?: string) => {
    if (hub !== target) return;
    for (const scope of [...target.listeners]) {
      if (live(scope)) { try { scope.onHint(eventType); } catch { /* One reader cannot stop another. */ } }
    }
  };
  return (scope: InboxSignalScope): (() => void) => {
    const input = { ...scope };
    let stopped = false;
    const stop = () => {
      if (stopped) return; stopped = true;
      const own = hub;
      if (!own) return;
      own.listeners.delete(input);
      if (own.listeners.size === 0) close(own);
    };
    if (!uuid(input.accountId) || !revision(input.accountRevision) || !live(input)) return stop;
    const key = `${input.accountId}:${input.accountRevision}`;
    if (hub && hub.key !== key) close(hub); // Another account incarnation: the old channel never serves the new one.
    if (hub) { hub.listeners.add(input); return stop; }
    const next: Hub = { key, channel: null, listeners: new Set([input]), joined: false };
    hub = next;
    try {
      const channel = dependencies.open('inbox:' + input.accountId);
      next.channel = channel;
      channel.broadcast(eventType => deliver(next, eventType));
      // The first join follows the reader's own opening read. A later join is a reconnect: what arrived while the
      // socket was away is caught up with one read.
      channel.subscribe(status => {
        if (hub !== next || status !== 'SUBSCRIBED') return;
        if (next.joined) deliver(next); else next.joined = true;
      });
    } catch { close(next); }
    return stop;
  };
}

/** The authenticated singleton forwards Auth token changes to Realtime; one account channel survives token refresh. */
export const subscribeInboxSignal = createInboxSignalService({
  owner: () => {
    const session = sesijaSada();
    return { accountId: session.session?.user.id ?? null, accountRevision: session.accountRevision };
  },
  activity: () => AppState.currentState ?? null,
  open: topic => {
    const client = supabaseKlijent(), channel = client.channel(topic, { config: { private: true } });
    return {
      broadcast: callback => { channel.on('broadcast', { event: 'changed' }, message => {
        const type = (message as { payload?: { type?: unknown } })?.payload?.type;
        callback(typeof type === 'string' && /^[A-Z_]{3,64}$/.test(type) ? type : undefined);
      }); },
      subscribe: callback => { channel.subscribe(status => callback(status)); },
      remove: () => client.removeChannel(channel),
    };
  },
});
