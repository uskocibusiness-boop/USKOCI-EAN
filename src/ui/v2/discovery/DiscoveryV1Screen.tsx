import { useCallback, useEffect, useInsertionEffect, useMemo, useRef, useState } from 'react';
import { View } from 'react-native';
import type { Izvor } from '../../../data/ports';
import { createDiscoveryV1SupabaseTransport, DISCOVERY_V1_FOR_ME_REFUSED } from '../../../data/discoveryV1ClientTransport';
import { discoveryV1ErrorCode, traceDiscoveryV1 } from '../../../data/discoveryV1Trace';
import { createDiscoveryV1ExistingOverlayLoaders, discoveryV1OverlayRelation } from '../../../data/discoveryV1OverlayOwner';
import { createDiscoveryV1RouteCoordinator, discoveryV1RouteIntentKey, type DiscoveryV1RouteSnapshot } from '../../../data/discoveryV1RouteCoordinator';
import type { DiscoveryV1MapMarker } from '../../../data/discoveryV1MarketplaceAdapter';
import { pointKey, type MarketplaceItem, type MarketplaceView, type PublicBounds } from '../../../data/marketplaceView';
import type { WorkAreaCamera } from '../../../data/discoveryWorkArea';
import type { TaskRelation } from '../../../data/taskRelation';
import { discoveryWorkMode } from '../../../data/discoveryWorkMode';
import { DiscoveryV1PresentationBridge } from '../../../data/discoveryV1PresentationBridge';
import type { DiscoveryV1WarmReturn } from '../../../data/discoveryV1WarmReturn';
import type { SearchDraft } from './DiscoverySearchPanel';
import { SafeAreaView } from 'react-native-safe-area-context';
import { layout } from '../../system/layout';
import { DiscoveryListState } from './DiscoveryListState';
import { CLEAR_ALL } from './discoveryWords';
import type { DiscoveryTrace } from '../DiscoveryPresentation';
import { useSyncRef } from '../../../hooks/useSyncRef';
import { useCommittedGetter } from '../../../hooks/useCommittedGetter';
import { attempt as attemptRun, settle as settleAfter } from '../../../lib/settle';

type Coordinator = ReturnType<typeof createDiscoveryV1RouteCoordinator>;

export type DiscoveryV1ScreenProps = {
  /** Optional route visit lease. null suspends a retained surface; undefined preserves standalone behavior. */
  activity?: object | null;
  canRetainMap?: () => boolean;
  source: Pick<Izvor, 'odnosiPremaZadacima'>;
  scopeKey: string;
  initialView: MarketplaceView;
  initialWorkArea?: WorkAreaCamera | null;
  onInitialWorkAreaHandled?: (key: string) => void;
  isCurrent: () => boolean;
  onPersistView: (view: MarketplaceView) => void;
  onOpen: (item: MarketplaceItem, relation: TaskRelation) => void;
  onBack?: () => void;
  onProfile: () => void;
  onNew: () => void;
  onNotifications: () => void;
  /** The way into the work profile, offered beside the refusal when "Za mene" is asked of a person without an active one. */
  onWorkProfile?: () => void;
  /**
   * WI-51: "Za mene" asked from Početna, as a one-shot token. Once the screen has a view it turns the switch on (if it is not on already)
   * and hands the token back; the server may still refuse it, which the refusal path below says.
   */
  forMeRequest?: string | null;
  onForMeRequestHandled?: (token: string) => void;
  trace?: DiscoveryTrace;
} & ({
  /** What the route keeps of a screen that left (EX-03 warm return). The route must replace the surface if that coordinator retires before attachment. */
  warmReturn: DiscoveryV1WarmReturn<Coordinator>;
  onRetentionFailed: () => void;
} | {
  warmReturn?: undefined;
  onRetentionFailed?: () => void;
});

const SEARCH_SETTLE_MS = 250;
/** The next frame (or the next turn where there is no frame clock, as in a test): what must not share a commit with the work that came first. */
const nextFrame = (work: () => void) => { if (typeof requestAnimationFrame === 'function') requestAnimationFrame(() => work()); else setTimeout(work, 0); };
/**
 * A call through to the handler of the latest commit, made once per screen (WI-40). The coordinator is built during render and
 * must reach `commit`, which is declared after it; `execute` must reach `refuseForMe`, which refers back to it. Each handler is
 * handed in by an insertion effect; before the first commit a call does nothing, as the render-assigned ref it replaces did
 * before the coordinator's first asynchronous call.
 */
function lateHandler() {
  let latest: () => void = () => {};
  return { call: () => latest(), set: (next: () => void) => { latest = next; } };
}

export function DiscoveryV1Screen(props: DiscoveryV1ScreenProps) {
  const initialViewRef = useRef(discoveryWorkMode(props.initialView));
  const currentNow = useCommittedGetter(props.isCurrent);
  const persistRef = useRef(props.onPersistView); useSyncRef(persistRef, props.onPersistView);
  // EX-03 (owner approval 2026-09-30): the coordinator the route kept from the last visit, if it is still warm for this account and this view, is shown again without a read. It is picked
  // once, in the first render (a pure read); the effect below takes it over. A kept coordinator that was retired in the meantime is
  // never used again: the route remounts a fresh surface.
  const [kept] = useState<{ coordinator: Coordinator; ageMs: number; source: DiscoveryV1ScreenProps['source'] } | null>(() => {
    const offered = props.warmReturn?.candidate(props.scopeKey, props.source, props.initialView) ?? null;
    return offered && { ...offered, source: props.source };
  });
  // `commit` and `refuseForMe` are declared below; the coordinator and `execute` reach the latest committed ones through these.
  const [optionalCommit] = useState(lateHandler), [refusal] = useState(lateHandler);
  const coordinator = useMemo<Coordinator>(() => (kept && kept.source === props.source ? kept.coordinator : null) ?? createDiscoveryV1RouteCoordinator(
    createDiscoveryV1SupabaseTransport(),
    createDiscoveryV1ExistingOverlayLoaders(props.source),
    () => currentNow()(),
    optionalCommit.call,
  ), [props.source, kept, currentNow, optionalCommit]);
  const warmStart = !!kept && coordinator === kept.coordinator;
  const [state, setState] = useState<DiscoveryV1RouteSnapshot | null>(() => warmStart ? coordinator.snapshot() : null);
  const persistedView = useRef(warmStart && state?.view ? JSON.stringify(state.view) : null);
  const [loading, setLoading] = useState(!warmStart), [error, setError] = useState(false);
  // "Za mene" was refused (no active work profile): the switch is back off and the screen says why, once, until the person closes it.
  const [forMeRefused, setForMeRefused] = useState(false);
  const errorRef = useRef(false); useSyncRef(errorRef, error);
  const mounted = useRef(true), searchTimer = useRef<ReturnType<typeof setTimeout> | null>(null), searchGeneration = useRef(0);

  // eslint-disable-next-line react-hooks/exhaustive-deps -- identity key: rebuilt only when these values change (stale-answer fence)
  const visit = useMemo(() => ({}), [props.activity, coordinator]);
  const latestVisit = useRef(visit); useSyncRef(latestVisit, visit);
  const resumed = useRef(false);
  const activityRef = useRef(props.activity); useSyncRef(activityRef, props.activity);
  const live = useCallback(() => mounted.current && latestVisit.current === visit
    && props.activity !== null && currentNow()(), [visit, props.activity, currentNow]);
  const commit = useCallback(() => {
    if (!live()) return;
    const next = coordinator.snapshot();
    setState(next);
    if (next.view) {
      const key = JSON.stringify(next.view);
      if (persistedView.current !== key) { persistedView.current = key; persistRef.current(next.view); }
    }
  }, [coordinator, live]);
  useInsertionEffect(() => { optionalCommit.set(commit); });

  // A search draft has its own PAGE/PLACES preview; its outcome cannot prove or invalidate the displayed list.
  const execute = useCallback(async (action: () => Promise<unknown>, busy = false, publishPending = false,
    readScope: 'list' | 'search' | 'selection' = 'list') => {
    if (!live()) return;
    if (busy && live()) { setLoading(true); setError(false); }
    let publishCompletion = true;
    let publishedStart = false;
    let transientStart = false;
    await settleAfter(async () => {
      const outcome = await attemptRun(async () => {
        const before = publishPending ? coordinator.snapshot() : null;
        const pending = action();
        // Only replacement/paging actions publish their start. Pin feedback deliberately keeps
        // the halo in its own frame before the known card, even while another read is pending.
        if (before) {
          const started = coordinator.snapshot();
          transientStart = started.replacing !== before.replacing || started.loadingMore !== before.loadingMore
            || started.screen.mapRead !== before.screen.mapRead;
          if (transientStart || JSON.stringify(started.view) !== JSON.stringify(before.view)) {
            publishedStart = true;
            commit();
          }
        }
        return await pending;
      });
      if (!outcome.threw) {
        const kind = (outcome.value as { kind?: string } | undefined)?.kind;
        if ((kind === 'noop' || kind === 'stale') && !transientStart) { publishCompletion = false; return; }
        if (kind === 'passive' && publishedStart && !transientStart) { publishCompletion = false; return; }
        // A read that failed keeps the error state until a later read APPLIES: a passive or superseded action proves nothing.
        if (live() && kind === 'applied' && readScope === 'list') setError(false);
        return;
      }
      const failure = outcome.error;
      if (live()) {
        // The one refusal that is about the person and not about the read: the list is read again WITHOUT "Za mene" and the reason is said beside it.
        if (failure instanceof Error && failure.message === DISCOVERY_V1_FOR_ME_REFUSED) { refusal.call(); return; }
        traceDiscoveryV1('read-failed', discoveryV1ErrorCode(failure));
        if (readScope === 'list') setError(true);
      }
    }, () => {
      if (busy && live()) setLoading(false);
      if (publishCompletion) commit();
    });
  }, [commit, coordinator, live, refusal]);

  // MAP has its own status. Only anchor recovery that actually accepted a new PAGE can clear a list failure.
  const executeMap = useCallback(async (action: () => Promise<unknown>) => {
    if (!live()) return;
    const priorMapRead = coordinator.snapshot().screen.mapRead;
    let changed = false;
    await settleAfter(async () => {
      const outcome = await attemptRun(async () => {
        const pending = action();
        // A repeated settle over the MAP already in flight is a no-op. Publishing it would
        // re-render the map and persist the same view twice despite no new read or state.
        if (coordinator.snapshot().screen.mapRead !== priorMapRead) { changed = true; commit(); }
        return await pending as { kind?: string; pageApplied?: boolean };
      });
      if (!outcome.threw) {
        if (outcome.value.kind !== 'noop' && outcome.value.kind !== 'stale') changed = true;
        if (live() && outcome.value.kind === 'applied' && outcome.value.pageApplied) setError(false);
        return;
      }
      changed = true;
      // Ordinary MAP failures are contained by the session; rejection here is a failed traversal renewal.
      const failure = outcome.error;
      if (live()) {
        if (failure instanceof Error && failure.message === DISCOVERY_V1_FOR_ME_REFUSED) { refusal.call(); return; }
        traceDiscoveryV1('read-failed', discoveryV1ErrorCode(failure)); setError(true);
      }
    }, () => { if (changed) commit(); });
  }, [commit, coordinator, live, refusal]);

  // Declared before the visit's effect, whose cleanup resets them (see `handleView` and `selectMarker` below).
  const askedView = useRef<MarketplaceView | null>(null);
  // The asked view as render sees it, written with the ref.
  const [askedShown, setAskedShown] = useState<MarketplaceView | null>(null);
  // Keep the touched marker's identity with its halo, so an older card cannot be shown under a newer pin.
  const [pendingMarker, setPendingMarker] = useState<DiscoveryV1MapMarker | null>(null);
  const touches = useRef(0);
  const tap = useRef<{ key: string; at: number; feedback: number | null; touch: number; cardAt: number | null } | null>(null);
  useEffect(() => {
    if (props.activity === null) return;
    mounted.current = true;
    let parkable = true;
    if (resumed.current) {
      const view = coordinator.snapshot().view;
      const candidate = view && props.warmReturn?.candidate(props.scopeKey, props.source, view);
      if (!candidate || candidate.coordinator !== coordinator) {
        props.onRetentionFailed?.();
        return;
      }
    }
    if (warmStart || resumed.current) {
      resumed.current = false;
      if (coordinator.attach({ isCurrent: () => currentNow()(), onOptionalState: optionalCommit.call })) {
        // The kept picture is already on screen (first render). Nothing is read: attaching asks the optional overlay again in the background.
        props.warmReturn?.claim(coordinator);
        const read = coordinator.snapshot().screen, rows = Math.min(read.items.length, 9999);
        traceDiscoveryV1('restored', `${rows}/${Math.min(read.mapMarkers.length, 9999)}`);
        traceDiscoveryV1('warm', `${Math.min(Math.round((kept?.ageMs ?? 0) / 1000), 9999)}/${rows}`);
      } else {
        // The route owns surface replacement. A retired candidate cannot be attached; remounting
        // selects a fresh coordinator because the retired one is no longer a warm candidate.
        parkable = false;
        props.onRetentionFailed?.();
      }
    } else {
      props.warmReturn?.discard(coordinator);
      setLoading(true); setError(false);
      const restoreFrom = (from: MarketplaceView): Promise<void> => coordinator.restore(from).then(() => {
        if (!live()) return;
        const read = coordinator.snapshot().screen;
        traceDiscoveryV1('restored', `${Math.min(read.items.length, 9999)}/${Math.min(read.mapMarkers.length, 9999)}`);
        commit(); setLoading(false);
      }, failure => {
        if (!live()) return;
        // A view kept from before the work profile went inactive still asks "Za mene": the list is read again without it, and the refusal is said.
        if (from.forMe && failure instanceof Error && failure.message === DISCOVERY_V1_FOR_ME_REFUSED) {
          setForMeRefused(true);
          return restoreFrom({ ...from, forMe: false });
        }
        traceDiscoveryV1('restore-failed', discoveryV1ErrorCode(failure));
        setError(true); setLoading(false);
      });
      void restoreFrom(initialViewRef.current);
    }
    const activityRefNow = activityRef, errorRefNow = errorRef, searchGenerationNow = searchGeneration, touchesNow = touches;
    return () => {
      mounted.current = false;
      if (searchTimer.current) clearTimeout(searchTimer.current);
      searchGenerationNow.current++; touchesNow.current++; tap.current = null; askedView.current = null; setAskedShown(null);
      if (activityRefNow.current === null) setPendingMarker(null);
      // The route may keep the coordinator for the next screen (a screen that leaves in its error state is not worth keeping).
      if (parkable && props.warmReturn && !errorRefNow.current) {
        props.warmReturn.park(props.scopeKey, props.source, coordinator);
        resumed.current = true;
        const view = coordinator.snapshot().view;
        if (activityRefNow.current === null && (!view || !props.warmReturn.candidate(props.scopeKey, props.source, view)))
          props.onRetentionFailed?.();
      } else {
        coordinator.retire();
        if (activityRefNow.current === null) props.onRetentionFailed?.();
      }
    };
  // eslint-disable-next-line react-hooks/exhaustive-deps -- reads the latest values at run time; re-runs only on the listed fields
  }, [coordinator, commit]);

  // The view the person has just asked for, until the read for it lands. The presentation builds its next change on the view it was last
  // handed, and the committed view is one read behind: the search panel applied a place, the sheet then settled, and that change (built on the
  // old view) read the place away again (found on the emulator: the place was read and, next, read away). The asked view is handed back at once.
  const handleView = useCallback((requested: MarketplaceView) => {
    if (!live()) return;
    const view = discoveryWorkMode(requested);
    const previous = askedView.current ?? coordinator.snapshot().view;
    // Applying a search/filter supersedes its queued draft preview. A sheet or viewport change
    // leaves the open panel's preview alone because it does not change the server traversal intent.
    if (searchTimer.current && previous && discoveryV1RouteIntentKey(view) !== discoveryV1RouteIntentKey(previous)) {
      searchGeneration.current++;
      clearTimeout(searchTimer.current); searchTimer.current = null;
    }
    // Asking "Za mene" again is a new attempt: the last refusal is not repeated until this one is refused too.
    if (view.forMe) setForMeRefused(false);
    askedView.current = view; setAskedShown(view);
    void execute(() => coordinator.updateView(view), false, true).finally(() => {
      if (askedView.current === view) { askedView.current = null; setAskedShown(shown => shown === view ? null : shown); }
    });
  }, [coordinator, execute, live]);
  const refuseForMe = useCallback(() => {
    setForMeRefused(true);
    const view = coordinator.snapshot().view;
    if (view?.forMe) handleView({ ...view, forMe: false });
  }, [coordinator, handleView]);
  useInsertionEffect(() => { refusal.set(refuseForMe); });
  const shownView = state?.view ?? null;
  const forMeRequest = props.forMeRequest ?? null;
  const forMeHandledRef = useRef(props.onForMeRequestHandled); useSyncRef(forMeHandledRef, props.onForMeRequestHandled);
  const forMeInFlight = useRef<{ token: string; visit: object } | null>(null);
  useEffect(() => {
    if (!forMeRequest || !shownView || !live()) return;
    if (shownView.forMe) { forMeHandledRef.current?.(forMeRequest); return; }
    if (forMeInFlight.current?.token === forMeRequest && forMeInFlight.current.visit === visit) return;
    const request = { token: forMeRequest, visit };
    forMeInFlight.current = request;
    void execute(() => coordinator.updateView({ ...shownView, forMe: true })).then(() => {
      if (forMeInFlight.current !== request) return;
      forMeInFlight.current = null;
      if (live()) {
        if (coordinator.snapshot().view?.forMe) setForMeRefused(false);
        forMeHandledRef.current?.(forMeRequest);
      }
    });
  }, [forMeRequest, shownView, coordinator, execute, live, visit]);
  const handleRefresh = useCallback(() => {
    const view = coordinator.snapshot().view;
    // The coordinator retains the complete previous picture while opening the
    // replacement. Keep the native map mounted and show its refresh state.
    if (view) void execute(() => coordinator.open(view), false, true);
  }, [coordinator, execute]);
  // A cluster is navigation only: the map's camera goes into it and the settled region reads the list and the map (`onArea`).
  // A touch on a task or a place answers at once: the bucket's halo shows while the exact read is on its way and the card follows when that lands. The halo
  // is the map layer's own filter (no geometry, no card); the read still owns the selection, so one that does not apply takes the halo away again, and the
  // newest touch keeps it when an older read finishes late. The DEV package traces the milliseconds to the halo and to the card data (P6-10).
  useEffect(() => {
    const touch = tap.current;
    if (pendingMarker && touch && touch.key === pendingMarker.key && touch.feedback === null) touch.feedback = Date.now() - touch.at;
  }, [pendingMarker]);
  const selectMarker = useCallback((marker: DiscoveryV1MapMarker) => {
    if (!live()) return;
    if (marker.kind !== 'CLUSTER') {
      const current = coordinator.snapshot();
      const chosen = current.screen.chosenMarker;
      const confirmed = marker.kind === 'TASK' ? current.screen.exactTaskId === marker.taskId
        : current.screen.verifiedPlaceKey === pointKey(marker.point);
      const sameChoice = marker.kind === 'TASK' ? chosen?.kind === 'TASK' && chosen.taskId === marker.taskId
          && pointKey(chosen.point) === pointKey(marker.point)
        : chosen?.kind === 'PLACE' && pointKey(chosen.point) === pointKey(marker.point) && chosen.taskCount === marker.taskCount;
      if (confirmed && sameChoice && current.selectedMarkerKey === marker.key && coordinator.peekNow()) return;
    }
    const touch = ++touches.current;
    const record = { key: marker.key, at: Date.now(), feedback: null as number | null, touch, cardAt: null as number | null };
    tap.current = record;
    setPendingMarker(marker);
    let applied = false;
    // EX-03: a task or place the list already holds sets its card in this very call (before the read's first await), so the card is handed over in the touch's own turn instead
    // of when the read lands; the read goes on and only confirms or refreshes it. A new card object is the sign that one was set (the cheap look: no snapshot of the list and
    // the map). The halo is the first thing the person sees, so it commits alone and the card follows one frame later (the BEFORE/AFTER on the HONOR showed the halo slipping
    // from 63 to 140 ms when both shared one commit). A newer touch takes over its own frame.
    const shown = coordinator.peekNow();
    const reading = coordinator.selectMarker(marker);
    let settled = false;
    if (marker.kind !== 'CLUSTER') {
      const known = coordinator.peekNow();
      if (known && known !== shown) nextFrame(() => { if (!settled && live() && tap.current === record) { record.cardAt = Date.now(); commit(); } });
    }
    void execute(async () => {
      const result = await reading;
      applied = (result.kind === 'TASK' || result.kind === 'PLACE') && result.applied;
      return result;
    }, false, false, 'selection').then(() => {
      settled = true;
      if (!live()) return;
      const latest = tap.current;
      if (applied && latest && latest.touch === touch) {
        const content = Math.min((latest.cardAt ?? Date.now()) - latest.at, 9999);
        traceDiscoveryV1('pin', `${Math.min(latest.feedback ?? content, 9999)}/${content}`);
      }
      if (live() && touches.current === touch) setPendingMarker(null);
    });
  }, [coordinator, execute, live, commit]);
  // The list reads what the person can see; the map reads its whole frame.
  const onArea = useCallback((bounds: PublicBounds, frame?: PublicBounds) => { void execute(() => coordinator.settleMap(bounds, frame), false, true); }, [coordinator, execute]);
  // The rows the list shows: their details are read in the background when they are outside the window read so far; the overlay commits when it lands.
  const onVisibleRange = useCallback((first: number, last: number) => { if (live()) coordinator.showRows(first, last); }, [coordinator, live]);
  // The markers follow a camera move that is not the person's own; the list and the peek are not touched, and a read that proves nothing about
  // the list never clears its error.
  const onViewportSettled = useCallback((bounds: PublicBounds) => { void executeMap(() => coordinator.refreshMap(bounds)); }, [coordinator, executeMap]);
  const onRetryMap = useCallback(() => { void executeMap(() => coordinator.retryMap()); }, [coordinator, executeMap]);
  const onShowPlace = useCallback(() => {
    const peek = coordinator.snapshot().screen.peek;
    if (peek?.kind === 'PLACE') void execute(() => coordinator.showPoint(peek.point), false, true);
  }, [coordinator, execute]);
  const onShowAll = useCallback(() => { void execute(() => coordinator.showAll(), false, true); }, [coordinator, execute]);
  const onNextPage = useCallback(() => { void execute(() => coordinator.nextPage(), false, true); }, [coordinator, execute]);
  const onClearPeek = useCallback(() => {
    if (!live()) return;
    // Dismissal supersedes the in-flight exact read and its optimistic halo.
    // The coordinator invalidates the read; the screen must retire its own
    // temporary selection in the same turn, even if the network never replies.
    touches.current++;
    tap.current = null;
    setPendingMarker(null);
    coordinator.clearPeek();
    commit();
  }, [coordinator, commit, live]);

  const onSearchDraft = useCallback((draft: SearchDraft, mapArea: PublicBounds | null) => {
    if (!live()) return;
    const generation = ++searchGeneration.current;
    if (searchTimer.current) clearTimeout(searchTimer.current);
    searchTimer.current = setTimeout(() => {
      searchTimer.current = null;
      if (generation !== searchGeneration.current || !live()) return;
      void execute(() => coordinator.previewSearch(draft, mapArea), false, false, 'search');
    }, SEARCH_SETTLE_MS);
  }, [coordinator, execute, live]);
  const onNextSearchPlaces = useCallback(() => {
    if (!live()) return;
    void settleAfter(async () => {
      const outcome = await attemptRun(async () => {
        const pending = coordinator.nextSearchPlaces();
        commit();
        await pending;
      });
      // The search owner retains its rows and exposes facetError for this retry.
      // A places read cannot set or clear the independent list/map error.
      if (outcome.threw && live()) traceDiscoveryV1('read-failed', discoveryV1ErrorCode(outcome.error));
    }, () => { commit(); });
  }, [coordinator, commit, live]);

  // Before the first read lands (or when it failed) there is no list to hold the state, so the state stands on its own, in the words of the list's own states.
  if (!state?.screen.active || !state.screen.view) {
    return <SafeAreaView edges={['top']} style={{ flex: 1 }}><View style={{ paddingHorizontal: layout.gutter, paddingVertical: layout.section }}>
      <DiscoveryListState state={error ? { kind: 'error', onRetry: handleRefresh } : { kind: 'loading' }} clearAllLabel={CLEAR_ALL} />
    </View></SafeAreaView>;
  }

  const pendingKey = pendingMarker?.kind === 'CLUSTER' ? null : pendingMarker?.key ?? null;
  const pendingPeek = state.screen.peek;
  const pendingPeekMatches = pendingMarker?.kind === 'TASK' ? pendingPeek?.kind === 'TASK' && pendingPeek.item.id === pendingMarker.taskId
    : pendingMarker?.kind === 'PLACE' ? pendingPeek?.kind === 'PLACE' && pointKey(pendingPeek.point) === pointKey(pendingMarker.point) : false;
  const waitingForSelection = pendingMarker?.kind === 'CLUSTER' || (!!pendingKey && pendingKey !== state.selectedMarkerKey);
  const requestedView = forMeRequest && !shownView?.forMe
    ? { ...(askedShown ?? state.screen.view), forMe: true } : askedShown;
  return <DiscoveryV1PresentationBridge snapshot={waitingForSelection
      ? { ...state.screen, view: requestedView ?? state.screen.view, peek: pendingPeekMatches ? pendingPeek : null, exactTaskId: null, verifiedPlaceKey: null }
      : requestedView ? { ...state.screen, view: requestedView } : state.screen} overlay={state.overlay} search={state.search}
    selectedMarkerKey={pendingMarker?.kind === 'CLUSTER' ? null : pendingKey ?? state.selectedMarkerKey} loadingMore={state.loadingMore}
    actions={{ onSelectMarker: selectMarker, onViewportSettled, onRetryMap, onArea, onClearPeek, onShowPlace, onShowAll, onNextPage, onSearchDraft, onNextSearchPlaces, onVisibleRange }}
    canRetainMap={props.canRetainMap}
    loading={loading} refreshing={state.replacing} error={error} scopeKey={props.scopeKey}
    initialWorkArea={props.initialWorkArea} onInitialWorkAreaHandled={props.onInitialWorkAreaHandled}
    trace={props.trace} onView={handleView} onRefresh={handleRefresh}
    onOpen={item => { if (live()) props.onOpen(item, discoveryV1OverlayRelation(state.overlay, item.id)); }}
    onBack={props.onBack} onProfile={props.onProfile} onNew={props.onNew} onNotifications={props.onNotifications}
    arriveAfterLoading={!warmStart} forMeRefused={forMeRefused && !forMeRequest} onWorkProfile={props.onWorkProfile} onDismissForMeRefused={() => setForMeRefused(false)} />;
}
