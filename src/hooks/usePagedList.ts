import { useRef, useCallback, useEffect, useMemo, useSyncExternalStore } from 'react';
import { AppState } from 'react-native';
import { useFocusEffect } from 'expo-router';
import { changeStamp, onChange, type ChangeArea } from '../data/changeBus';
import type { PagedListReload } from '../data/pagedListPager';

/** A list is read again on a visit after this long even when nothing was signalled. */
const LIST_FRESH_MS = 5 * 60_000;
import { sesijaSada, useSesija } from '../store/sesija';

/** What the lifecycle needs from a paged-list pager (`createPagedListPager` and its wrappers). */
type PagerLike<Scope> = {
  snapshot: () => unknown; subscribe: (listener: () => void) => () => void;
  setScope: (scope: Scope | null) => void; ensureComplete: (on: boolean, until?: (items: readonly any[]) => boolean) => void;
  start: () => void; activate: () => void; stop: () => void; forget: () => void; reload: (how?: PagedListReload) => Promise<boolean>;
};

/**
 * The lifecycle of a personal list that is read a page at a time (EX-04 S1 Moji zadaci, S2 Moje prijave): the lifecycle of `useFocusedResource`. Focus starts it, blur
 * retires its reads, the app leaving the foreground forgets it, and a different account is a different pager that starts empty. The scope and the "read the whole set"
 * flag are inputs; everything a page may or may not do is the pager's.
 *
 * `focus: 'start'` — the pager reads for the screen at focus (Moji zadaci). `'activate'` — the screen owns its first read (Moje prijave, whose editor reads, reconciles a pending
 * command and then asks the pager for the first page): the pager is live and fences, and reads only when a scope change or a `reload` asks.
 */
export function usePagedList<Scope, Pager extends PagerLike<Scope>>(create: (isCurrent: () => boolean) => Pager,
  scope: Scope | null, complete: boolean, focus: 'start' | 'activate', until?: (items: readonly any[]) => boolean,
  /** 17.12.2026: the parts of the app this list shows; with them a visit reads only when one changed, and a change reads at once. */
  areas?: readonly ChangeArea[]) {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const pager = useMemo(() => create(() => !!accountId && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision),
    [create, accountId, accountRevision]);
  const snapshot = pager.snapshot as () => ReturnType<Pager['snapshot']>;
  const state = useSyncExternalStore(pager.subscribe, snapshot, snapshot);
  useEffect(() => { pager.setScope(scope); }, [pager, scope]);
  useEffect(() => { pager.ensureComplete(complete, until); }, [pager, complete, until]);
  const lastRead = useRef<{ stamp: string; at: number; scope: Scope | null } | null>(null);
  const areasKey = areas?.join(',') ?? '';
  useFocusEffect(useCallback(() => {
    const watched = areasKey ? areasKey.split(',') as ChangeArea[] : null;
    const begin = () => {
      if (focus !== 'start') { pager.activate(); return; }
      const shown = pager.snapshot() as unknown as { scope: Scope | null; loading: boolean; error: boolean; items: readonly unknown[] };
      const last = lastRead.current;
      // Nothing this list shows changed since its last read, and that read is recent: show it as it is.
      if (watched && last && last.scope === shown.scope && !shown.loading && !shown.error && last.stamp === changeStamp(watched)
        && Date.now() - last.at < LIST_FRESH_MS) { pager.activate(); return; }
      if (watched) lastRead.current = { stamp: changeStamp(watched), at: Date.now(), scope: shown.scope };
      pager.start();
    };
    const stopWatching = watched ? onChange(watched, () => {
      lastRead.current = { stamp: changeStamp(watched), at: Date.now(), scope: (pager.snapshot() as unknown as { scope: Scope | null }).scope };
      void pager.reload('silent');
    }) : null;
    // Never start a known-background read; every pause retires its epoch.
    let foreground = AppState.currentState !== 'background' && AppState.currentState !== 'inactive';
    if (foreground) begin();
    const subscription = AppState.addEventListener('change', value => {
      // Leaving the app is not leaving the screen: the recents switcher photographs what is on it, so that one forgets.
      const nextForeground = value === 'active';
      if (nextForeground === foreground) return;
      foreground = nextForeground;
      if (foreground) begin();
      else pager.forget();
    });
    return () => { subscription.remove(); stopWatching?.(); pager.stop(); };
  }, [pager, focus, areasKey]));
  return { state, pager };
}
