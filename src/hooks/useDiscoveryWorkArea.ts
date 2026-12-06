import { useCallback, useEffect, useEffectEvent, useMemo, useRef, useState } from 'react';
import type { MarketplaceView } from '../data/marketplaceView';
import { maySeedWorkArea, workAreaBounds, type WorkAreaCamera } from '../data/discoveryWorkArea';
import { workerLocationClientService } from '../data/locationClientService';
import { sesijaSada } from '../store/sesija';
import { izvorSada } from '../store/uloga';
import { useSyncRef } from './useSyncRef';

export const WORK_AREA_CAMERA_WAIT_MS = 4_000;
type Visit = { valid: boolean; dispatched: boolean; focus: object; timer?: ReturnType<typeof setTimeout> };
/** What one lifetime (account incarnation and source) has done: kept beside its token, which the render compares (WI-40). */
type Lifetime = { started: boolean; retired: boolean; visit: Visit | null };

/** One optional owned read. It never blocks the task collection, asks for GPS, writes a profile or changes filters. */
export function useDiscoveryWorkArea({ accountId, accountRevision, source, focus, focusRef, view, publication }: {
  accountId: string | null; accountRevision: number; source: unknown; focus: object | null; focusRef: { readonly current: object | null };
  view: MarketplaceView; publication: boolean;
}) {
  // The lifetime is a token; its mutable record lives beside it, written only by effects and callbacks.
  const lifetime = useMemo<object>(() => ({}), [accountId, accountRevision, source]);
  const records = useRef(new WeakMap<object, Lifetime>());
  const recordOf = useCallback((token: object) => {
    let record = records.current.get(token);
    if (!record) { record = { started: false, retired: false, visit: null }; records.current.set(token, record); }
    return record;
  }, []);
  const live = useRef({ lifetime, focus, publication }); useSyncRef(live, { lifetime, focus, publication });
  const [entry, setEntry] = useState<{ lifetime: object; visit: Visit; target: WorkAreaCamera } | null>(null);
  const entryRef = useRef(entry); useSyncRef(entryRef, entry);
  const owns = useCallback(() => !!accountId && live.current.lifetime === lifetime && !recordOf(lifetime).retired
    && live.current.focus !== null && focusRef.current === live.current.focus
    && sesijaSada().user?.id === accountId && sesijaSada().accountRevision === accountRevision && izvorSada() === source,
  [accountId, accountRevision, source, lifetime, focusRef, recordOf]);
  const retire = useCallback(() => {
    if (live.current.lifetime !== lifetime) return;
    const record = recordOf(lifetime);
    record.retired = true;
    if (record.visit) { record.visit.valid = false; clearTimeout(record.visit.timer); }
    setEntry(current => current?.lifetime === lifetime ? null : current);
  }, [lifetime, recordOf]);
  // `view` is sampled once on entry: a measured initial camera is not a manual pan. Actual user intent retires above.
  const seedable = useEffectEvent(() => maySeedWorkArea(view));
  useEffect(() => {
    const record = recordOf(lifetime);
    if (!focus || !owns() || record.started || publication || !seedable()) return;
    record.started = true;
    const visit: Visit = { valid: true, dispatched: false, focus }; record.visit = visit;
    const current = () => owns() && visit.valid && live.current.focus === focus && !live.current.publication;
    visit.timer = setTimeout(() => {
      visit.valid = false;
      setEntry(value => value?.visit === visit ? null : value);
    }, WORK_AREA_CAMERA_WAIT_MS);
    // Bound waiting, not server execution. A late reply after timeout/exit/new intent cannot move the camera.
    void Promise.resolve().then(() => {
      if (!current()) return null;
      visit.dispatched = true; return workerLocationClientService.read();
    }).then(result => {
      if (!current()) return;
      clearTimeout(visit.timer);
      if (!result?.ok || result.podatak.accountId !== accountId) { visit.valid = false; return; }
      const bounds = workAreaBounds(result.podatak);
      if (!bounds) { visit.valid = false; return; }
      setEntry({ lifetime, visit, target: { key: `${accountId}:${accountRevision}:${result.podatak.revision}`, bounds } });
    }, () => { clearTimeout(visit.timer); visit.valid = false; });
    return () => {
      visit.valid = false; clearTimeout(visit.timer);
      // StrictMode setup/cleanup replay before the first microtask must not consume the one real read.
      if (!visit.dispatched && !record.retired && record.visit === visit) record.started = false;
      // The drawn target follows the visit it belongs to (WI-40: the render reads state, not this flag alone).
      setEntry(value => value?.visit === visit ? null : value);
    };
  }, [accountId, accountRevision, source, focus, publication, lifetime, owns, recordOf]);
  const handled = useCallback((key: string) => {
    const value = entryRef.current;
    if (owns() && value?.lifetime === lifetime && value.target.key === key && value.visit.valid
      && value.visit.focus === live.current.focus) retire();
  }, [owns, lifetime, retire]);
  // Drawn from state (WI-40): every retirement of the lifetime or the visit clears `entry`, the focus and the account are the
  // drawn props, and the camera's own handler checks `owns()` again before it acts.
  const target = entry?.lifetime === lifetime && entry.visit.valid && entry.visit.focus === focus
    && !publication && !!accountId && focus !== null ? entry.target : null;
  return { target, retire, handled };
}
