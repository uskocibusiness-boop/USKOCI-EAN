import type { FocusedResourceOptions } from '../../../data/focusedResource';
import { useCallback, useMemo, useRef, useState } from 'react';
import { ScreenHeader } from '../../../ui/system/ScreenHeader';
import { ProfileMenuEntry } from '../../../ui/profile/ProfileMenuEntry';
import { AppState } from 'react-native';
import { noviUuidZahtevId } from '../../../lib/idempotencija';
import { router, useFocusEffect } from 'expo-router';
import { composeHome, readHomeOptional, type HomeReads, type HomeTarget } from '../../../data/homeSnapshot';
import { useFocusedResource } from '../../../hooks/useFocusedResource';
import { useSettledReveal } from '../../../hooks/useSettledReveal';
import { askForMe } from '../../../store/forMeIntent';
import { sesijaSada, useSesija } from '../../../store/sesija';
import { izvorSada, useIzvor } from '../../../store/uloga';
import { HomePresentation } from '../../../ui/home/HomePresentation';
import { IntakeResume } from '../../../ui/home/IntakeResume';
import type { HomeOwnedTasksSummary } from '../../../data/homeOwnedTasksContract';

/**
 * Početna: the root of the one shell (owner decision 1, 2026-09-19). This route used to be a
 * redirect that read a global mode and sent the person to Zadaci or to Prijave. It now answers
 * "what waits for me" from the account-owned server aggregate, shows the next Dogovor, counts my own
 * tasks and my applications from the reads it already makes, and offers the two things a person can
 * start. It reads no mode and sets none.
 */
export default function Pocetna() {
  const { user, accountRevision } = useSesija();
  return <Home key={`${user?.id ?? ''}:${accountRevision}`} />;
}
/**
 * A failed re-read keeps what the last read said (R31): on a bad connection the person still sees the overview they had, with one
 * line that says it is the last one, instead of an empty screen with an error. Module-level so the resource keeps one identity.
 */
const KEEP_LAST_READ = { retainOnRefresh: true } as const;
/** 17.12.2026: each part of Početna reads again only when what it shows changed (or it is old), and at once when it does. */
const HOME_READ = {
  tasks: { ...KEEP_LAST_READ, areas: ['tasks'] }, applications: { ...KEEP_LAST_READ, areas: ['applications'] },
  agreements: { ...KEEP_LAST_READ, areas: ['agreements'] }, forMe: { ...KEEP_LAST_READ, areas: ['forMe'] },
  profile: { ...KEEP_LAST_READ, areas: ['profile'] },
} as const satisfies Record<string, FocusedResourceOptions>;

function Home() {
  const source = useIzvor(), { user, accountRevision } = useSesija();
  const focus = useRef<object | null>(null), navigating = useRef(false);
  const retrying = useRef<object | null>(null);
  const workerRetrying = useRef<object | null>(null);
  const [retainedCompleteOverview, setRetainedCompleteOverview] = useState<{ source: typeof source; reads: HomeReads } | null>(null);
  const [scope, setScope] = useState<object | null>(null);
  const [focused, setFocused] = useState(false);
  useFocusEffect(useCallback(() => {
    const owner = {}; focus.current = owner; navigating.current = false; retrying.current = null;
    workerRetrying.current = null;
    // A silent refresh keeps the old snapshot without an immediate render. Publish
    // this focus token now so current actions do not wait for a network response;
    // callbacks retained from a previous focus still fail the identity check below.
    setScope(owner); setFocused(true);
    const subscription = AppState.addEventListener('change', state => {
      if (state !== 'active') workerRetrying.current = null;
      if (focus.current === owner) setFocused(state === 'active');
    });
    return () => { subscription.remove(); if (focus.current === owner) { focus.current = null; setFocused(false); } };
  }, []));
  // Each bounded read owns its own cancellation and retained refresh. The old
  // Promise.all held every section behind the slowest one, even when the others
  // had already returned. Agreement prompt pages still belong only to the panel.
  const loadNeeds = useCallback((signal: AbortSignal) => readHomeOptional<HomeOwnedTasksSummary>(readSignal =>
    source.mojePotrebeZaPocetnu({ signal: readSignal }), signal), [source]);
  const loadApplications = useCallback((signal: AbortSignal) => readHomeOptional(async readSignal => {
    const page = await source.mojePrijaveStrana({ scope: 'ALL', limit: 6, cursor: null }, { signal: readSignal });
    if (!page.counts) throw new Error('HOME_APPLICATION_COUNTS_UNAVAILABLE');
    return { counts: page.counts, items: page.items ?? [] };
  }, signal), [source]);
  const loadAgreements = useCallback((signal: AbortSignal) => readHomeOptional(
    readSignal => source.dogovoriZaPocetnu({ signal: readSignal }), signal), [source]);
  const loadOpportunities = useCallback((signal: AbortSignal) => readHomeOptional(
    readSignal => source.prilikeZaPocetnu({ signal: readSignal }), signal), [source]);
  const loadAgreementCarousel = useCallback((signal: AbortSignal) => readHomeOptional(async readSignal => {
    if (typeof source.mojiDogovoriStrana !== 'function') throw new Error('HOME_AGREEMENT_CAROUSEL_UNAVAILABLE');
    const page = await source.mojiDogovoriStrana({
      view: { section: 'active', role: 'all', outcome: 'all', confirmationOnly: false, query: '' },
      limit: 6, cursor: null, signal: readSignal,
    });
    return page.items.flatMap(g => g.items).slice(0, 6);
  }, signal), [source]);
  const needsResource = useFocusedResource(loadNeeds, HOME_READ.tasks);
  const applicationsResource = useFocusedResource(loadApplications, HOME_READ.applications);
  const agreementsResource = useFocusedResource(loadAgreements, HOME_READ.agreements);
  const opportunitiesResource = useFocusedResource(loadOpportunities, HOME_READ.forMe);
  const agreementCarouselResource = useFocusedResource(loadAgreementCarousel, HOME_READ.agreements);
  const loading = needsResource.loading || applicationsResource.loading || agreementsResource.loading;
  const refreshing = needsResource.refreshing || applicationsResource.refreshing || agreementsResource.refreshing
    || opportunitiesResource.refreshing || agreementCarouselResource.refreshing;
  const stale = !!(needsResource.refreshError || applicationsResource.refreshError || agreementsResource.refreshError
    || opportunitiesResource.refreshError || agreementCarouselResource.refreshError);
  const reads = useMemo<HomeReads>(() => ({
    needs: needsResource.data ? { kind: 'known', value: needsResource.data.value } : { kind: 'unavailable' },
    applications: applicationsResource.data ? { kind: 'known', value: applicationsResource.data.value } : { kind: 'unavailable' },
    agreements: agreementsResource.data ? { kind: 'known', value: agreementsResource.data.value } : { kind: 'unavailable' },
    ...(opportunitiesResource.data ? { opportunities: { kind: 'known' as const, value: opportunitiesResource.data.value } } : {}),
    ...(agreementCarouselResource.data ? { agreementCarousel: { kind: 'known' as const, value: agreementCarouselResource.data.value } } : {}),
  }), [needsResource.data, applicationsResource.data, agreementsResource.data, opportunitiesResource.data, agreementCarouselResource.data]);
  // The last complete overview, kept for a stale refresh: recorded in the render that shows it (WI-40), so a render
  // that React throws away records nothing, as the layout effect before it did.
  if (!stale && [reads.needs, reads.applications, reads.agreements].every(part => part.kind === 'known')
    && (retainedCompleteOverview?.source !== source || retainedCompleteOverview.reads !== reads))
    setRetainedCompleteOverview({ source, reads });
  const loadWorker = useCallback((signal: AbortSignal) => readHomeOptional(() => source.mojRadnikProfil(), signal), [source]);
  const workerResource = useFocusedResource(loadWorker, HOME_READ.profile);
  const home = useMemo(() => {
    const hasRead = !!(needsResource.data || applicationsResource.data || agreementsResource.data
      || opportunitiesResource.data?.value.length || agreementCarouselResource.data?.value.length);
    if (!hasRead) return null;
    const complete = retainedCompleteOverview;
    const visibleReads = stale && complete?.source === source ? complete.reads : reads;
    return composeHome({ ...visibleReads,
    workerProfile: workerResource.data ? { kind: 'known', value: workerResource.data.value }
      : workerResource.error ? { kind: 'unavailable' } : undefined,
    });
  }, [reads, source, stale, retainedCompleteOverview, needsResource.data, applicationsResource.data, agreementsResource.data,
    opportunitiesResource.data, agreementCarouselResource.data, workerResource.data, workerResource.error]);
  // The sections are separate reads; drawn as each answered, they landed one above another and every card moved (owner, 05.12.2026).
  // The first paint waits for all of them, at most FIRST_PAINT_WAIT_MS; after that a refresh keeps its rows in place.
  const everySettled = [needsResource, applicationsResource, agreementsResource, opportunitiesResource, agreementCarouselResource, workerResource]
    .every(resource => !resource.loading);
  const revealed = useSettledReveal(everySettled, !home);
  const shownHome = revealed ? home : null;
  const userId = user?.id;
  const current = useCallback(() => !!scope && focus.current === scope && !!userId && sesijaSada().user?.id === userId
    && sesijaSada().accountRevision === accountRevision && izvorSada() === source
    && AppState.currentState !== 'background' && AppState.currentState !== 'inactive', [scope, userId, accountRevision, source]);
  const navigate = (action: () => void) => { if (current() && !navigating.current) { navigating.current = true; action(); } };
  const refreshWorker = () => {
    if (!current() || workerResource.loading || workerResource.refreshing || workerRetrying.current) return;
    const retry = {}; workerRetrying.current = retry;
    void workerResource.refresh(true).finally(() => { if (workerRetrying.current === retry) workerRetrying.current = null; });
  };
  const open = (target: HomeTarget) => navigate(() => {
    if (target.kind === 'NEED') router.navigate({ pathname: '/potrebe/[id]/pregled', params: { id: target.needId } });
    else if (target.kind === 'OPPORTUNITY') router.navigate({ pathname: '/prilike/[id]', params: { id: target.needId } });
    else if (target.kind === 'CANDIDATES') router.navigate({ pathname: '/potrebe/[id]/kandidati', params: { id: target.needId } });
    else if (target.kind === 'AGREEMENT') router.navigate({ pathname: '/dogovor/[id]', params: { id: target.agreementId } });
    // R02: the form of Izmene Dogovora that proposes a term, the same one its "···" menu opens ("Izmenite uslove").
    // The term is arranged in Poruke (owner, 16.12.2026: no formal change of terms in the first release).
    else if (target.kind === 'AGREEMENT_TERM') router.navigate({ pathname: '/dogovor/[id]', params: { id: target.agreementId, tab: 'poruke' } });
    // The other side's proposal waits for my answer: the changes screen, where it is shown.
    else if (target.kind === 'AGREEMENT_CHANGE') router.navigate({ pathname: '/dogovor/[id]/izmene', params: { id: target.agreementId } });
    // R20: the conversation that builds the work profile.
    else if (target.kind === 'WORKER_PROFILE') router.navigate('/profil/razgovor');
    else router.navigate({ pathname: '/moje-prijave', params: { prijavaId: target.applicationId } });
  });
  // My own tasks and my applications are reached from here, as two front doors; "Moje aktivnosti" is no longer a
  // destination (2026-09-23). Every press keeps the focus, account and foreground guards above.
  const onProfile = () => navigate(() => router.navigate('/profil'));
  return <HomePresentation active={focused} header={<ScreenHeader title="Početna" onSettings={() => navigate(() => router.navigate('/profil/podesavanja'))} onProfile={onProfile} profileEntry={<ProfileMenuEntry />} />} home={shownHome} loading={loading || (!!home && !revealed)} refreshing={refreshing}
    error={!home && !loading && needsResource.error && applicationsResource.error && agreementsResource.error}
    workProfileRead={{ loading: workerResource.loading, refreshing: workerResource.refreshing, error: workerResource.error,
      stale: !!workerResource.refreshError, onRetry: refreshWorker }}
    stale={stale && !!shownHome}
    intakeResume={<IntakeResume onOpen={conversationId => navigate(() => router.navigate({ pathname: '/nova', params: { conversationId } }))} />}
    onPublish={() => navigate(() => router.push({ pathname: '/nova', params: { entryKey: noviUuidZahtevId() } }))} onEarn={() => navigate(() => router.navigate('/zadaci'))}
    onForMe={() => navigate(() => { askForMe(sesijaSada().user?.id, sesijaSada().accountRevision); router.navigate('/zadaci'); })}
    onProfile={onProfile} onOpen={open}
    // One completed Dogovor waiting for my rating, named by the Dogovori read: its rating opens in one tap (critique A1,
    // 2026-09-24), exactly as the Dogovor screen opens it. Several, or none known: Dogovori, where each one waits.
    // `from` tells the rating where Back returns, so its button says "Nazad na Početnu" and not "Nazad na Dogovor".
    onRatings={agreementId => navigate(() => agreementId
      ? router.navigate({ pathname: '/oceni-dogovor', params: { agreementId, from: 'pocetna' } }) : router.navigate('/dogovori'))}
    onMyTasks={() => navigate(() => router.navigate('/potrebe'))}
    onMyApplications={() => navigate(() => router.navigate('/moje-prijave'))}
    onAgreements={() => navigate(() => router.navigate('/dogovori'))}
    onRefresh={() => {
      if (!current() || loading || retrying.current) return;
      const retry = {}; retrying.current = retry;
      refreshWorker();
      void Promise.all([needsResource.refresh(true), applicationsResource.refresh(true), agreementsResource.refresh(true),
        opportunitiesResource.refresh(true), agreementCarouselResource.refresh(true)])
        .finally(() => { if (retrying.current === retry) retrying.current = null; });
    }} />;
}
