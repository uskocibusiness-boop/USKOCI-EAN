import { useCallback, useEffect, useEffectEvent, useMemo, useRef, useState } from 'react';
import { useIsFocused } from 'expo-router';
import type { DogovorProjekcija } from '../../contracts/projections';
import { agreementClientService } from '../../data/agreementClientService';
import type { Ishod } from '../../data/ports';
import { reviewCommentsClientService } from '../../data/reviewCommentsClientService';
import type { ReviewContext } from '../../data/reviewsClientService';
import type { ReceiptAccount } from '../../data/serverReceipt';
import { sesijaSada, useSesija } from '../../store/sesija';
import { useFocusedResource } from '../../hooks/useFocusedResource';
import { useSyncRef } from '../../hooks/useSyncRef';
import { GIVEN_STEP, afterNextGiven, afterRetryGiven, failedGiven, finishedAgreements, hasOlderGiven, newestFirst, nextGiven, readGivenStep, startGiven,
  type GivenRating, type GivenState } from './givenRatings';

/** The list of Dogovori is read with the same patience the Dogovori screen has. */
const AGREEMENTS_MS = 15_000;
async function within<T>(read: (signal: AbortSignal) => Promise<T>, signal: AbortSignal): Promise<T> {
  const controller = new AbortController();
  const cancel = () => controller.abort();
  if (signal.aborted) cancel();
  else signal.addEventListener('abort', cancel, { once: true });
  let timer: ReturnType<typeof setTimeout> | undefined;
  try { return await Promise.race([read(controller.signal), new Promise<never>((_, reject) => {
    timer = setTimeout(() => { controller.abort(); reject(new Error('AGREEMENTS_READ_TIMEOUT')); }, AGREEMENTS_MS);
  })]); }
  finally { if (timer !== undefined) clearTimeout(timer); signal.removeEventListener('abort', cancel); controller.abort(); }
}

/** The two reads, as module constants: a hook whose defaults were new functions on every render would restart its walk on every render. */
const readAllAgreements = (signal: AbortSignal) => agreementClientService.mojiDogovori({ includeRatings: false, scope: 'HISTORY', signal });
const readReceipt = (agreementId: string, owner: ReceiptAccount) => reviewCommentsClientService.context(agreementId, owner);

export type GivenRatingsView = {
  /** `loading` until the first step has answered; `error` when the list of Dogovori itself could not be read. */
  phase: 'loading' | 'error' | 'ready';
  rows: readonly GivenRating[];
  /** How many Dogovori could not be asked about, so the screen never reads them as "not rated". */ failedCount: number;
  /** Finished Dogovori that have not been asked about yet. */ older: boolean;
  /** A step is running: the next page, retry, or a retained refresh. */ working: 'more' | 'retry' | 'refresh' | null;
  more: () => void; retryFailed: () => void; refresh: () => void;
};

/**
 * The ratings a person gave (T4a, 2026-10-07), read in steps from what the app already reads. It reads when it mounts (the screen
 * mounts it only when the person opens the tab), keeps what it has when the screen is left and entered again, and refreshes the opened receipts on return
 * or when the set of finished Dogovori changes.
 */
export function useGivenRatings(readAgreements: (signal: AbortSignal) => Promise<DogovorProjekcija[]> = readAllAgreements,
  readContext: (agreementId: string, owner: ReceiptAccount) => Promise<Ishod<ReviewContext>> = readReceipt): GivenRatingsView {
  const { user, accountRevision } = useSesija();
  const accountId = user?.id;
  const focused = useIsFocused();
  const owned = useCallback(() => !!accountId && sesijaSada().user?.id === accountId
    && sesijaSada().accountRevision === accountRevision, [accountId, accountRevision]);
  const readForOwner = useCallback((agreementId: string) => readContext(agreementId, { accountId: accountId!, accountRevision }),
    [readContext, accountId, accountRevision]);
  const load = useCallback((signal: AbortSignal) => within(readAgreements, signal), [readAgreements]);
  const agreements = useFocusedResource(load);
  const finished = useMemo(() => agreements.data ? finishedAgreements(agreements.data) : null, [agreements.data]);
  // The set of finished Dogovori, by what it is, not by which array carried it.
  const key = finished && accountId ? `${accountId}:${accountRevision}:${finished.map(agreement => agreement.id).join('|')}` : null;
  const [held, setHeld] = useState<{ key: string; state: GivenState } | null>(null);
  const [working, setWorking] = useState<'first' | 'more' | 'retry' | 'refresh' | null>(null);
  const run = useRef(0), busy = useRef(false), latest = useRef(held);
  useSyncRef(latest, held);
  // The finished set is sampled when its identity (`key`) changes, not for every new array that carries the same set.
  const sampledFinished = useEffectEvent(() => finished);

  // Release only after the successful/current state was committed. A late
  // retired step must not unlock the replacement, or read its old cursor again.
  useEffect(() => { if (working === null) busy.current = false; }, [working, held]);

  useEffect(() => {
    const finished = sampledFinished();
    if (finished === null || key === null || !focused || !owned()) return;
    const mine = ++run.current;
    busy.current = true;
    const state = startGiven(finished);
    const previous = latest.current?.key === key ? latest.current.state : null;
    // Refresh every already-opened step on a genuine screen return, even if the Agreement IDs are unchanged.
    // Preserve the last good rows until the new owner read answers, and never merge an old rating over the new one.
    const slice = nextGiven(state, Math.max(GIVEN_STEP, previous?.asked ?? 0));
    if (!previous) { setHeld({ key, state }); setWorking('first'); }
    else setWorking('refresh');
    const current = () => run.current === mine && owned();
    void readGivenStep(slice, readForOwner, current).then(step => {
      if (!step || !current()) return;
      const fresh = afterNextGiven(state, step, slice.length);
      // A failed context read is unknown, not proof that an existing rating disappeared.
      const retained = previous?.rows.filter(row => step.failed.includes(row.agreementId)
        && !fresh.rows.some(next => next.agreementId === row.agreementId)) ?? [];
      setHeld(current => current && current.key === key ? { key,
        state: { ...fresh, rows: retained.length ? newestFirst([...fresh.rows, ...retained]) : fresh.rows } } : current);
      setWorking(null);
    });
    const runNow = run;
    return () => { runNow.current++; };
    // A different finished set or genuine screen return restarts the owner receipt read.
  }, [key, readForOwner, focused, owned]);

  const step = useCallback((kind: 'more' | 'retry') => {
    const current = latest.current;
    if (!current || current.key !== key || !focused || !owned() || busy.current) return;
    const slice = kind === 'more' ? nextGiven(current.state) : failedGiven(current.state);
    if (!slice.length) return;
    const mine = run.current;
    busy.current = true; setWorking(kind);
    const active = () => run.current === mine && owned();
    void readGivenStep(slice, readForOwner, active).then(done => {
      if (!done || !active()) return;
      setHeld(now => now && now.key === current.key ? { key: now.key,
        state: kind === 'more' ? afterNextGiven(now.state, done, slice.length) : afterRetryGiven(now.state, done, slice.map(agreement => agreement.id)) } : now);
      setWorking(null);
    });
  }, [key, focused, owned, readForOwner]);

  const state = held && held.key === key ? held.state : null;
  const phase = agreements.error ? 'error' : agreements.loading || !state || working === 'first' ? 'loading' : 'ready';
  return {
    phase, rows: state?.rows ?? [], failedCount: state?.failed.length ?? 0, older: state ? hasOlderGiven(state) : false,
    working: working === 'more' || working === 'retry' || working === 'refresh' ? working : null,
    more: () => step('more'), retryFailed: () => step('retry'), refresh: () => { void agreements.refresh('load'); },
  };
}
