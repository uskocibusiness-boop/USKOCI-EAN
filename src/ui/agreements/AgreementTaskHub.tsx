import { useCallback, useMemo, useRef, useState, type ReactNode } from 'react';
import { AppState, ScrollView, StyleSheet, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useFocusEffect, useRouter } from 'expo-router';
import { useCandidatesPager } from '../../hooks/useCandidatesPager';
import { useAgreementIncomingRefresh } from '../../hooks/useAgreementIncomingRefresh';
import { useSyncRef } from '../../hooks/useSyncRef';
import { T } from '../Text';
import { Press } from '../Press';
import { FactArt } from '../system/FactArt';
import { FACT_ROW_ART, FactRow } from '../system/FactRow';
import { Glyph } from '../system/Glyph';
import { Avatar, type AvatarSize } from '../system/Avatar';
import { StateView } from '../system/StateView';
import { ChromeIconButton } from '../system/ScreenChrome';
import { ActionSheet, type SheetAction } from '../system/ActionSheet';
import { PublicProfileSheet, type PublicProfileState } from '../system/PublicProfileSheet';
import { sys } from '../system/tokens';
import { layout } from '../system/layout';
import { ProfilePhoto } from '../media/ContextPhotos';
import { LocationMapPreview } from '../location/LocationMapPreview';
import { AgreementPrivateLocation } from '../AgreementPrivateLocation';
import { GroupConversationScreen } from '../groups/GroupConversationScreen';
import { ratingWords } from '../v2/TaskFace';
import { applicationPriceBasisText, BEZ_IZNOSA } from '../../lib/novac';
import { publicRatingText } from '../../lib/publicRatingText';
import { needScheduleText } from '../../data/needDetailPresentation';
import { V2Action } from '../v2/V2Action';
import { isNoTermText } from '../v2/AgreementPresentation';
import type { DogovorProjekcija, JavniProfilProjekcija, KandidatProjekcija, PotrebaProjekcija } from '../../contracts/projections';
import { readOwnAgreementTask } from '../../data/ownAgreementGroupsPage';
import type { CandidatesPageRequest } from '../../data/candidatesPage';
import { declineApplication } from '../../data/applicationDeclineClientService';
import { publicProfileClientService } from '../../data/publicProfileClientService';
import { noviZahtevId } from '../../lib/idempotencija';
import { sesijaSada, useSesija } from '../../store/sesija';
import { izvorSada, useIzvor } from '../../store/uloga';
import { agreementAttention, agreementChip, awaitsMyConfirmation, awaitsMyRating, cancellationDetailsOf, cancellationLine } from './agreementListModel';
import { agreementCancellationService, cancellationOf, type AgreementCancellations } from '../../data/agreementCancellationClientService';
import { AgreementStatusChip } from './AgreementStatusChip';
import { ApplicationSwipeCard } from './ApplicationSwipeCard';
import { TaskTopBar, type TaskTab } from './TaskTabs';
import { MyPeriodSheet, periodLine } from './MyPeriodSheet';
import { readMyAgreementPeriods, type AgreementPeriod } from '../../data/agreementPeriodClientService';
import { TaskDecisionTitle } from '../v2/detail/TaskDecision';
import { ProductHeader } from '../product/ProductDetails';
import { agreementPlace, agreementTaskSummary, fillText, groupTermsRetained, isLiveAgreement, isOpenAgreement, isRetainedAgreement, retainedCompletionText, type AgreementTaskPerson } from './agreementTaskModel';

type Role = 'narucilac' | 'uskocer';
type Pane = 'overview' | 'agreed' | 'applications' | 'messages' | 'group';
type Loaded = { items: DogovorProjekcija[]; run: number } | { error: true } | null;
/** Applications the owner can still decide on; declined, withdrawn, closed and selected ones are not drawn. */
const OPEN_APPLICATION = new Set(['SELECTABLE', 'STALE', 'OVERFILL']);

function Face({ person, size }: { person: { profileId: string | null; initials: string }; size: AvatarSize }) {
  const letters = <Avatar initials={person.initials} size={size} edge />;
  return person.profileId ? <ProfilePhoto profileId={person.profileId} size={size} fallback={letters} /> : letters;
}

/** A completed minimized row keeps its participants and canonical completion
 * facts. It has no term, price, map, calendar editor or pending business step. */
function RetainedPersonCard({ person, onProfile }: { person: AgreementTaskPerson; onProfile: () => void }) {
  const item = person.agreement;
  if (!isRetainedAgreement(item)) return null;
  const who = <>
    <Avatar initials={person.initials} size={48} edge />
    <View style={s.flex}>
      <T variant="bodyStrong" numberOfLines={1}>{person.name}</T>
      <T variant="note" tone="muted">Učesnik završene saradnje</T>
    </View>
  </>;
  return <View style={s.person} testID="agreement-retained-person">
    <View style={s.personHead}>
      {person.profileId ? <Press accessibilityRole="button" accessibilityLabel={`Profil: ${person.name}`}
        accessibilityHint="Otvara javni profil i ocene." onPress={onProfile} style={s.personWho}>{who}</Press>
        : <View style={s.personWho}>{who}</View>}
      <AgreementStatusChip chip={{ kind: 'status', key: 'task.completed' }} />
    </View>
    <FactRow art="calendar" value={retainedCompletionText(item)} />
    <FactRow art="users" value={`Pokrivena mesta: ${item.coreRetention.coveredSlots}`} />
  </View>;
}

/** An agreed person (🤝): avatar on the left with the name under it; rating, price, place and date; remove and a private message. */
function PersonCard({ person, owner, now, rating, onProfile, onMore, onComplete, onRate, onChanges, facts = true, period, onPeriod, periodError, cancelled }: {
  person: AgreementTaskPerson; owner: boolean; now: Date; rating: string | null;
  /** NOVO-01: "Otkazano {datum} · {ko} · {razlog}" from the server's cancellation read; null while it is not known (the chip still says "Otkazan"). */
  cancelled?: string | null;
  /** My own marked time for this Dogovor (owner, 25.11.2026): private, it fills my schedule. */ period?: AgreementPeriod | null; onPeriod?: () => void; periodError?: boolean;
  /** The price, place and term; a worker's Pregled already says them above the task owner's row. */ facts?: boolean;
  onProfile: () => void; onMore?: () => void; onComplete: () => void; onRate: () => void;
  onChanges: () => void;
}) {
  const item = person.agreement;
  if (isRetainedAgreement(item)) return <RetainedPersonCard person={person} onProfile={onProfile} />;
  const attention = agreementAttention(item), place = agreementPlace(item);
  // Completion is per person (owner, 22.11.2026). The server's allowed actions decide when they are known; the state is
  // only a fallback for a list row without them. The button opens the existing completion review of that Dogovor.
  const canConfirm = owner && (item.radnje ? item.radnje.mozePotvrditiZavrsetak && item.stanje === 'AWAITING_REQUESTER' : awaitsMyConfirmation(item));
  const canReport = !owner && (item.radnje ? item.radnje.mozeOznacitiZavrsetak : item.stanje === 'CONFIRMED' && !item.izmenaCeka);
  const autoConfirm = canConfirm && item.rokPotvrdeIso
    ? needScheduleText({ kind: 'FIXED_WINDOW', startsAt: null, endsAt: item.rokPotvrdeIso }, 'Europe/Belgrade') : null;
  const amount = item.cena.prikaz;
  const canMarkPeriod = item.stanje === 'CONFIRMED' && (!!period || isNoTermText(item.vremeTekst) || !item.prihvacenPocetak);
  const periodText = period && canMarkPeriod ? periodLine(period) : item.vremeTekst || 'Termin po dogovoru';
  // Every step of this Dogovor is on its card (owner's concept, 21.11.2026): answering a change, proposing a missing term,
  // completion and the rating; one action at a time, and the words of a step that has its own button are not said twice.
  const answersChange = attention?.kind === 'change';
  const waitsOnOther = !!item.izmenaCeka?.mojPredlog;
  const rates = !canConfirm && !canReport && !answersChange && awaitsMyRating(item);
  const sayAttention = attention && !answersChange && !(attention.kind === 'confirm' && canConfirm) && !(attention.kind === 'rate' && rates);
  // Owner, 25.11.2026: a person stands on the white page and breathes - no frame, the face and name on top, the facts across
  // the whole width, one wide step at the foot with the message and "···" beside it; a hairline parts one person from the next.
  const step = answersChange ? <V2Action kind="primary" tone="brand" label="Odgovorite na predlog" onPress={onChanges} style={s.flex} />
    : canConfirm ? <V2Action kind="primary" tone="brand" label="Potvrdite završetak" onPress={onComplete} style={s.flex} />
      : canReport ? <V2Action kind="primary" tone="brand" label="Zadatak je gotov" onPress={onComplete} style={s.flex} />
          : rates ? <V2Action tone="neutral" kind="secondary" label="Ocenite saradnju" onPress={onRate} style={s.flex} /> : null;
  const more = onMore ? <Press accessibilityRole="button" accessibilityLabel={`Više radnji: ${person.name}`}
    accessibilityHint="Uslovi saradnje, prijava problema, blokiranje i otkazivanje." onPress={onMore} style={s.iconButton}>
    <Glyph name="more" size={22} tone="ink" />
  </Press> : null;
  return <View style={s.person}>
    <View style={s.personHead}>
      <Press accessibilityRole="button" accessibilityLabel={`Profil: ${person.name}`} accessibilityHint="Otvara profil, ocene i recenzije."
        onPress={onProfile} style={s.personWho}>
        <Face person={person} size={48} />
        <View style={s.flex}>
          <T variant="bodyStrong" numberOfLines={1}>{person.name}</T>
          <T variant="note" tone="muted" numberOfLines={1}>{rating ?? (owner ? 'Uskače' : 'Objavio zadatak')}</T>
        </View>
      </Press>
      <AgreementStatusChip chip={agreementChip(item, now)} />
      {/* Without a step at the foot, "···" stays beside the status instead of standing alone on a line. */}
      {step ? null : more}
    </View>
    {/* The terms are read here; nothing more opens from them (owner, 26.11.2026: no step that shows the same again). */}
    {facts ? <View accessible accessibilityLabel={`Uslovi Dogovora sa: ${person.name}`} style={s.personFacts}>
      <View style={s.inline}><FactArt kind="money" size={26} />
        <T variant="bodyStrong" style={s.money}>{amount || BEZ_IZNOSA}</T>
        {amount ? <T variant="note" tone="muted">{applicationPriceBasisText(item.osnovaCene)}</T> : null}</View>
      <View style={s.inline}><FactArt kind={place.remote ? 'remote' : 'pin'} size={26} /><T variant="copy" numberOfLines={2} style={s.flex}>{place.text}</T></View>
      {canMarkPeriod && onPeriod ? <Press style={s.inline} accessibilityRole="button" onPress={onPeriod}
        accessibilityLabel={periodError ? 'Ponovo učitajte Vaše vreme' : period ? `U Vašem rasporedu: ${periodText}` : 'Dodajte u raspored'}>
        <FactArt kind="calendar" size={26} /><View style={s.flex}><T variant="copy">{periodText}</T>
          <T variant="note" style={s.periodAddInline}>{periodError ? 'Vaše vreme nije učitano · pokušajte ponovo' : period ? 'U Vašem rasporedu · promenite' : 'Dodajte u raspored'}</T></View>
      </Press> : <View style={s.inline}><FactArt kind="calendar" size={26} /><T variant="copy" numberOfLines={2} style={s.flex}>{periodText}</T></View>}
    </View> : null}
    {sayAttention ? <View style={s.inline}><View style={s.dot} /><T variant="note" style={s.warn} numberOfLines={2}>{attention!.title}</T></View> : null}
    {waitsOnOther ? <T variant="note" tone="muted">Čeka se odgovor na Vaš predlog izmene.</T> : null}
    {item.problemOtvoren ? <T variant="note" tone="danger">Prijavljen je problem</T> : null}
    {item.stanje === 'CANCELLED' && cancelled ? <T testID="task-person-cancellation" variant="note" tone="muted">{cancelled}</T> : null}
    {autoConfirm ? <T variant="note" tone="muted">Ako ne odgovorite, završetak se sam potvrđuje: {autoConfirm}.</T> : null}
    {step ? <View style={s.personFoot}>
      {step}
      {/* No message icon beside the step (owner, 26.11.2026): Poruke is one tap away in the bar on top. */}
      {more}
    </View> : null}
  </View>;
}

/**
 * The Dogovor of one task (owner's sketch and explanation, 22.11.2026). Top: back and four premium icons — 🤝 dogovoreni,
 * ✈️ prijave (the app's blue paper plane), 💬 grupni razgovor, ✏️ uređivanje. Below, the overview: title, coins and price,
 * globe or pin, calendar, the description (not on the card), the map and "Dogovoreno sa". A worker sees the task owner,
 * the description, the map and the group conversation, never other workers or their applications.
 */
export function AgreementTaskHub({ needId, role, title, fallbackAgreementId, initialPane }: { needId: string; role: Role; title: string; fallbackAgreementId?: string;
  /** The part opened from the owner's task page: Dogovoreni, Prijave or Poruke. */ initialPane?: TaskTab }) {
  const router = useRouter(), source = useIzvor(), { user, accountRevision } = useSesija();
  const owner = role === 'narucilac';
  const [loaded, setLoaded] = useState<Loaded>(null);
  const [pane, setPane] = useState<Pane>(initialPane && initialPane !== 'overview' ? initialPane : role === 'narucilac' ? 'agreed' : 'overview');
  const paneNow = useRef(pane); useSyncRef(paneNow, pane);
  const [menuFor, setMenuFor] = useState<{ person: AgreementTaskPerson; run: number } | null>(null);
  const [periodSnapshot, setPeriodSnapshot] = useState<{ run: number; items: ReadonlyMap<string, AgreementPeriod> } | null>(null);
  const [periodError, setPeriodError] = useState(false);
  const [periodFor, setPeriodFor] = useState<{ id: string; run: number } | null>(null);
  const [cancellations, setCancellations] = useState<{ run: number; value: AgreementCancellations } | null>(null);
  const periods = periodSnapshot?.items;
  const readCandidates = useCallback((request: CandidatesPageRequest, signal?: AbortSignal) =>
    source.prijaveZaPotrebuStrana(needId, request, { signal }), [source, needId]);
  const canReadTask = !!loaded && 'items' in loaded && !groupTermsRetained(loaded.items);
  const { state: candidatePage, pager: candidatePager } = useCandidatesPager(readCandidates, false, undefined, owner && pane === 'applications' && canReadTask);
  const candidateItemsRef = useRef(candidatePage.items); useSyncRef(candidateItemsRef, candidatePage.items);
  const [need, setNeed] = useState<PotrebaProjekcija | null>(null);
  // The task's own description, for a worker (owner, 26.11.2026): the Dogovor's accepted scope was the worker's application note.
  const [taskText, setTaskText] = useState<string | null>(null);
  const [profiles, setProfiles] = useState<ReadonlyMap<string, JavniProfilProjekcija>>(new Map());
  const [profile, setProfile] = useState<PublicProfileState>(null);
  const [deciding, setDeciding] = useState<{ id: string; error: string | null } | null>(null);
  const [declinedIds, setDeclinedIds] = useState<ReadonlySet<string>>(new Set());
  const declineIds = useRef(new Map<string, string>());
  const declineFlight = useRef<{ account: string; revision: number } | null>(null);
  const retiredCandidates = useRef(new WeakSet<KandidatProjekcija>());
  // Rendered ownership of the private task view; refs fence callbacks before React commits.
  const [shownFocused, setShownFocused] = useState(false);
  const [shownForeground, setShownForeground] = useState(false);
  const groupRead = useRef<AbortController | null>(null), periodRead = useRef<AbortController | null>(null);
  const generation = useRef(0), focused = useRef(false), foreground = useRef(false), navigating = useRef(false), profileRequest = useRef(0);
  const profileFor = useRef<string | null>(null);
  const owns = useCallback((run: number, account: string | undefined) => run === generation.current && sesijaSada().user?.id === account
    && sesijaSada().accountRevision === accountRevision && izvorSada() === source, [accountRevision, source]);

  const loadPeriods = useCallback((run: number, account: string) => {
    periodRead.current?.abort();
    setPeriodError(false);
    const day = 86_400_000, at = Date.now(), read = new AbortController(); periodRead.current = read;
    void readMyAgreementPeriods(new Date(at - 60 * day), new Date(at + 400 * day), read.signal, { accountId: account, accountRevision }).then(result => {
      if (!owns(run, account) || read.signal.aborted) return;
      if (result.ok) setPeriodSnapshot({ run, items: new Map(result.podatak.map(period => [period.agreementId.toLowerCase(), period])) });
      else setPeriodError(true);
    }, () => { if (owns(run, account) && !read.signal.aborted) setPeriodError(true); })
      .finally(() => { if (periodRead.current === read) periodRead.current = null; });
  }, [accountRevision, owns]);

  const load = useCallback(async () => {
    const run = ++generation.current, account = user?.id;
    profileRequest.current++; profileFor.current = null;
    groupRead.current?.abort(); periodRead.current?.abort(); periodRead.current = null;
    // The previous task read cannot speak for this run while its accepted status is being checked.
    setLoaded(null);
    // These reads finish independently after the agreement list. Without clearing them,
    // the new account/task could briefly draw the previous one's description or profile.
    setNeed(null); setTaskText(null); setProfiles(new Map()); setProfile(null); setMenuFor(null);
    setPeriodSnapshot(null); setPeriodError(false); setPeriodFor(null); setCancellations(null);
    setDeclinedIds(new Set());
    if (owner) {
      if (declineFlight.current && (declineFlight.current.account !== account || declineFlight.current.revision !== accountRevision))
        declineFlight.current = null;
      if (!declineFlight.current) setDeciding(null);
    }
    const controller = new AbortController(); groupRead.current = controller;
    const items = await readOwnAgreementTask(request => source.mojiDogovoriStrana(request), needId, role, controller.signal).catch(() => null);
    if (groupRead.current === controller) groupRead.current = null;
    if (!owns(run, account)) return;
    setLoaded(items ? { items, run } : { error: true });
    // The actual owned group decides whether source terms are still in scope.
    // Cancelled history cannot reintroduce source terms for retained live rows.
    const termsRetained = !!items && groupTermsRetained(items);
    if (items && !termsRetained) {
      // A fast task reread can batch away the temporary loaded=null render.
      // Refresh the active existing pager explicitly instead of relying on its
      // scope being disabled/re-enabled; a disabled scope itself performs no read.
      if (owner && paneNow.current === 'applications') void candidatePager.refresh();
      if (owner) source.potreba(needId).then(value => { if (owns(run, account)) setNeed(value); }, () => {});
      else source.prilika(needId).then(value => { if (owns(run, account)) setTaskText(value?.opis?.trim() || null); }, () => {});
    }
    if (items?.some(item => !isRetainedAgreement(item) && item.stanje === 'CONFIRMED') && account) loadPeriods(run, account);
    // NOVO-01: when, by whom and why each cancelled Dogovor of the task ended; a failed read leaves the chip alone ("Otkazan").
    const cancelledIds = (items ?? []).filter(item => item.stanje === 'CANCELLED').map(item => item.id);
    if (cancelledIds.length && account) void agreementCancellationService.read(cancelledIds, { accountId: account, accountRevision })
      .then(result => { if (owns(run, account) && result.ok) setCancellations({ run, value: result.podatak }); }, () => {});
    const ids = [...new Set((items ?? []).filter(item => !isRetainedAgreement(item)).flatMap(item => item.ucesnici.filter(p => !p.viSte && p.profilId).map(p => p.profilId!)))];
    if (ids.length) publicProfileClientService.javniProfili(ids).then(list => {
      if (!owns(run, account)) return;
      const known = new Map<string, JavniProfilProjekcija>();
      for (const [id, profile] of list) if (profile) known.set(id, profile);
      setProfiles(known);
    }, () => {});
  }, [source, needId, role, user?.id, owner, owns, accountRevision, loadPeriods, candidatePager]);
  useFocusEffect(useCallback(() => {
    const retire = () => {
      generation.current++; profileRequest.current++;
      groupRead.current?.abort(); groupRead.current = null;
      periodRead.current?.abort(); periodRead.current = null;
    };
    const activate = (active: boolean) => {
      if (!focused.current || foreground.current || !active) return;
      foreground.current = true; setShownForeground(true); void load();
    };
    const suspend = () => {
      if (!foreground.current) return;
      foreground.current = false; setShownForeground(false); retire();
    };
    focused.current = true; setShownFocused(true); navigating.current = false;
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active') activate(true); else suspend();
    });
    activate(AppState.currentState === 'active');
    return () => {
      subscription.remove(); focused.current = false; setShownFocused(false);
      foreground.current = false; setShownForeground(false); retire();
    };
  }, [load]));
  // A completion/cancellation or a newly selected participant can arrive while
  // the task stays open. Hints re-read this task; no wire row becomes UI state.
  // Keep the listener independent of loaded so refresh cannot cause a rejoin loop.
  useAgreementIncomingRefresh({ accountId: user?.id ?? '', accountRevision, agreementId: null,
    enabled: !!user?.id, source, refresh: load });
  const go = useCallback((action: () => void) => {
    if (!focused.current || navigating.current || AppState.currentState !== 'active') return;
    navigating.current = true; action();
  }, []);
  const items = loaded && 'items' in loaded ? loaded.items : null;
  const loadedRun = loaded && 'items' in loaded ? loaded.run : null;
  const appRows = candidatePage.items.filter(c => OPEN_APPLICATION.has(c.stanje) && !declinedIds.has(c.prijavaId));
  const openPeriod = (id: string) => {
    const item = items?.find(value => value.id === id);
    if (!item || isRetainedAgreement(item) || item.stanje !== 'CONFIRMED' || loadedRun === null
      || !focused.current || AppState.currentState !== 'active' || !owns(loadedRun, user?.id)) return;
    if (periodError && !groupRead.current && !periodRead.current && user?.id) { loadPeriods(loadedRun, user.id); return; }
    if (periodSnapshot && owns(periodSnapshot.run, user?.id)) setPeriodFor({ id, run: periodSnapshot.run });
  };
  const summary = useMemo(() => items?.length ? agreementTaskSummary({ key: needId, items }) : null, [items, needId]);
  const now = new Date();
  const availableItems = items?.filter(item => !isRetainedAgreement(item)) ?? [];
  const anchor = summary?.termsRetained ? null : availableItems.find(isOpenAgreement) ?? availableItems.find(isLiveAgreement) ?? availableItems[0] ?? null;
  const oneShownAgreement = (availableItems.filter(isLiveAgreement).length || availableItems.length) === 1;
  const goLoadedAgreement = (run: number | null, action: () => void) => {
    if (run !== null && owns(run, user?.id)) go(action);
  };
  const openAgreement = (id: string, run: number | null) => goLoadedAgreement(run, () => router.navigate({ pathname: '/dogovor/[id]', params: { id, tab: 'poruke' } }));
  const back = () => go(() => (router.canGoBack() ? router.back() : router.dismissTo('/dogovori')));
  const people = summary ? (owner || summary.termsRetained ? summary.people : [
    ...(summary.owner ? [summary.owner] : []),
    ...summary.people.filter(person => isRetainedAgreement(person.agreement) && person.agreementId !== summary.owner?.agreementId),
  ]) : [];
  const retained = people.filter(p => isRetainedAgreement(p.agreement));
  const live = people.filter(p => isLiveAgreement(p.agreement) && !isRetainedAgreement(p.agreement));
  const earlier = people.filter(p => !isLiveAgreement(p.agreement));
  // A closed task can lose its Poruke tab while this screen remains mounted.
  // Derive the visible pane from the current agreements instead of drawing an empty, unselectable tab.
  const visiblePane = (pane === 'messages' || pane === 'group') && !live.length ? owner ? 'agreed' : 'overview' : pane;
  const ratingOf = (profileId: string | null) => {
    const trust = profileId ? profiles.get(profileId)?.poverenje : null;
    if (!trust) return null;
    const rating = trust.ocenaDostupna && trust.ocenaProsek != null ? publicRatingText(trust.ocenaProsek) : null;
    return ratingWords(rating, trust.recenzijeDostupne ? trust.brojRecenzija : null)?.text ?? null;
  };
  const openProfile = (profileId: string | null) => {
    if (!profileId || !focused.current || !foreground.current || AppState.currentState !== 'active'
      || loadedRun === null || !owns(loadedRun, user?.id)) return;
    profileFor.current = profileId;
    const request = ++profileRequest.current, known = profiles.get(profileId) ?? null;
    setProfile(known ? { loading: false, data: known } : { loading: true, data: null });
    if (known) return;
    publicProfileClientService.javniProfil(profileId).then(value => { if (request === profileRequest.current) setProfile({ loading: false, data: value ?? null }); },
      () => { if (request === profileRequest.current) setProfile({ loading: false, data: null }); });
  };
  const candidateRun = (c: KandidatProjekcija) => {
    return owner && canReadTask && user?.id && focused.current && AppState.currentState === 'active' && !navigating.current
      && loadedRun !== null && owns(loadedRun, user.id) && candidateItemsRef.current.includes(c)
      && !retiredCandidates.current.has(c) ? loadedRun : null;
  };
  const accept = (c: KandidatProjekcija) => {
    if (declineFlight.current || candidateRun(c) === null) return;
    go(() => router.navigate({ pathname: '/potrebe/[id]/kandidati', params: { id: needId, prijavaId: c.prijavaId } }));
  };
  const decline = async (c: KandidatProjekcija) => {
    const run = candidateRun(c), account = user?.id;
    if (run === null || !account || declineFlight.current) return;
    if (!c.potrebaRevizija) { setDeciding({ id: c.prijavaId, error: 'Osvežite prijave pa pokušajte ponovo.' }); return; }
    // WI-21: one key per whole command (application, task revision, application version). A retry of the same command
    // replays on the server; after a refresh the changed command gets a new key instead of IDEMPOTENCY_KEY_REUSED.
    const command = `${c.prijavaId}:${c.potrebaRevizija}:${c.verzija}`;
    const requestId = declineIds.current.get(command) ?? noviZahtevId('odbijanje');
    declineIds.current.set(command, requestId);
    const flight = { account, revision: accountRevision };
    declineFlight.current = flight; setDeciding({ id: c.prijavaId, error: null });
    const result = await declineApplication({ prijavaId: c.prijavaId, potrebaRevizija: c.potrebaRevizija, verzija: c.verzija, clientRequestId: requestId }, { accountId: account, accountRevision });
    if (result.ok) retiredCandidates.current.add(c);
    if (declineFlight.current === flight) declineFlight.current = null;
    if (!focused.current || !owns(generation.current, account)) return;
    if (!owns(run, account)) { setDeciding(null); void load(); return; }
    if (result.ok) {
      declineIds.current.delete(command); setDeciding(null);
      setDeclinedIds(current => new Set(current).add(c.prijavaId));
      void candidatePager.refresh();
      void source.potreba(needId).then(value => { if (owns(run, account)) setNeed(value); }, () => {});
    } else setDeciding({ id: c.prijavaId, error: result.poruka });
  };
  // The owner task already carries the authoritative selectable count; do not
  // fetch every candidate page just to draw the Prijave tab badge.
  const appCount = need?.brojPrijavaZaIzbor ?? 0;
  const openPersonMenu = (person: AgreementTaskPerson, run: number | null) => {
    if (isRetainedAgreement(person.agreement) || run === null || !owns(run, user?.id) || !focused.current || navigating.current || AppState.currentState !== 'active') return;
    setMenuFor({ person, run });
  };
  // A person's "···": the steps that used to need the old Dogovor page, each on its own clean screen.
  const personActions = ({ person, run }: { person: AgreementTaskPerson; run: number }): SheetAction[] => {
    if (isRetainedAgreement(person.agreement)) return [];
    const id = person.agreementId, open = isOpenAgreement(person.agreement);
    // The sheet closes before dispatching its chosen action. A refresh can begin
    // during that close, so its old row must not navigate after the new read starts.
    const menuGo = (action: () => void) => { if (owns(run, user?.id)) go(action); };
    return [
      ...(open ? [{ key: 'change', label: 'Uslovi saradnje', icon: 'document' as const,
        onPress: () => menuGo(() => router.navigate({ pathname: '/dogovor/[id]/izmene', params: { id } })) }] : []),
      ...(open && !person.agreement.problemOtvoren ? [{ key: 'problem', label: 'Prijavite problem', icon: 'alert' as const,
        onPress: () => menuGo(() => router.navigate({ pathname: '/dogovor/[id]', params: { id, action: 'problem' } })) }] : []),
      { key: 'safety', label: 'Prijavite ili blokirajte osobu', icon: 'shield' as const,
        destructive: true, onPress: () => menuGo(() => router.navigate({ pathname: '/bezbednost', params: { targetAccountId: person.accountId, agreementId: id } })) },
      ...(open ? [{ key: 'cancel', label: owner ? 'Uklonite iz Dogovora' : 'Otkažite Dogovor', icon: 'tasks' as const, destructive: true,
        onPress: () => menuGo(() => router.navigate({ pathname: '/dogovor/[id]/izmene', params: { id, start: 'cancel' } })) }] : []),
    ];
  };
  // Poruke (owner's choice, 25.11.2026, after WhatsApp/Slack/Airbnb): one person on the task opens that conversation at once;
  // several open a short list - the group of everyone on top, then a private conversation with each person.
  // The requester's number of requested places is not a count of agreed people.
  // A worker sees only their own Agreement here. Their private conversation reads
  // the authorized group context and offers the group channel when it exists.
  const hasGroup = owner && live.length > 1;
  // The owner's Pregled is the task's own page (owner, 25.11.2026: the task looks like its Dogovor from the moment it is
  // published); the two pages carry the same top, so moving between them reads as one screen.
  const openOverview = () => {
    if (loadedRun === null || !owns(loadedRun, user?.id)) return;
    if (summary?.termsRetained) { setPane('overview'); return; }
    if (owner) go(() => router.replace({ pathname: '/potrebe/[id]/pregled', params: { id: needId } }));
    else setPane('overview');
  };
  const openMessages = () => {
    if (summary?.termsRetained || !live.length) return;
    if (!hasGroup && live.length === 1) openAgreement(live[0].agreementId, loadedRun);
    else setPane('messages');
  };

  // Owner-approved look (canvas of 25.11.2026, with the app's 3D pictures): back, the task and its pencil on top; under them
  // the four parts of the task - Pregled, Dogovoreni, Prijave, Poruke - each saying how many, the open one underlined.
  // Owner, 25.11.2026: the same quiet navigation as the task's own page - back, the parts, nothing more; the title is the large heading below.
  const bar = !loaded || 'error' in loaded || summary?.termsRetained ? <ProductHeader title="Dogovor" back={back} />
    : <TaskTopBar owner={owner} agreed={live.length + retained.length} applications={appCount} messages={!!anchor && live.length > 0}
    selected={visiblePane === 'group' ? 'messages' : visiblePane}
    onSelect={tab => tab === 'overview' ? openOverview() : tab === 'messages' ? openMessages() : setPane(tab)}
    onBack={back} backLabel="Nazad na Dogovore"
    right={!owner && live[0] && isLiveAgreement(live[0].agreement) && loadedRun !== null ? <ChromeIconButton glyph="more" label="Više radnji" onPress={() => openPersonMenu(live[0], loadedRun)} /> : undefined} />;
  const heading = <TaskDecisionTitle prominent onLayout={() => undefined}>{summary?.title || title || 'Dogovor'}</TaskDecisionTitle>;

  // Render card elements once; their ref-backed actions run only on press. A Dogovor may contain several people.
  const cards = new Map(people.map(person => [person, <PersonCard key={`${person.agreementId}:${person.accountId}`} person={person} owner={owner} facts={!!summary?.termsRetained || visiblePane !== 'overview'}
    onComplete={() => goLoadedAgreement(loadedRun, () => router.navigate({ pathname: '/dogovor/[id]', params: { id: person.agreementId, action: 'complete' } }))}
    onRate={() => goLoadedAgreement(loadedRun, () => router.navigate({ pathname: '/oceni-dogovor', params: { agreementId: person.agreementId } }))}
    now={now} rating={ratingOf(person.profileId)} onProfile={() => openProfile(person.profileId)}
    onChanges={() => goLoadedAgreement(loadedRun, () => router.navigate({ pathname: '/dogovor/[id]/izmene', params: { id: person.agreementId } }))}
    period={periods?.get(person.agreementId.toLowerCase()) ?? null} periodError={periodError}
    onPeriod={person.agreement.stanje === 'CONFIRMED' && (periodSnapshot || periodError) ? () => openPeriod(person.agreementId) : undefined}
    onMore={visiblePane === 'agreed' && isLiveAgreement(person.agreement) && !isRetainedAgreement(person.agreement) && loadedRun !== null ? () => openPersonMenu(person, loadedRun) : undefined}
    cancelled={person.agreement.stanje === 'CANCELLED' && cancellations
      ? (() => { const details = cancellationDetailsOf(cancellationOf(cancellations.value, person.agreementId), person.name); return details ? cancellationLine(details, now) : null; })()
      : null} />]));

  let body: ReactNode;
  if (!loaded) body = <StateView skeleton={{ rows: 3, face: true }} title="Učitavamo Dogovor…" body="Proveravamo dogovorene osobe i uslove." />;
  else if ('error' in loaded) body = <StateView kind="error" art="agreements" title="Dogovor nije učitan" body="Proverite vezu i pokušajte ponovo."
    primary={{ label: 'Pokušajte ponovo', onPress: () => { setLoaded(null); void load(); } }} />;
  else if (!summary && !owner) body = <StateView art="agreements" title="Dogovor nije pronađen" body="Možda je zadatak promenjen ili je Dogovor otkazan."
    primary={fallbackAgreementId ? { label: 'Otvorite Dogovor', onPress: () => openAgreement(fallbackAgreementId, loadedRun) } : { label: 'Nazad na Dogovore', onPress: back }} />;
  else if (summary?.termsRetained) body = <ScrollView contentContainerStyle={s.content}>
    {heading}
    <T variant="note" tone="muted">Uslovi su uklonjeni nakon tri godine. Sačuvana je osnovna evidencija završene saradnje.</T>
    <FactRow art="users" value={fillText(summary)} />
    {retained.map(person => cards.get(person))}
    {earlier.length ? <><T variant="label" tone="muted" style={s.earlierTitle}>Ranije</T>
      {earlier.map(person => cards.get(person))}</> : null}
  </ScrollView>;
  else if (visiblePane === 'group' && anchor) body = <View style={s.flex}><GroupConversationScreen agreementId={anchor.id} embedded /></View>;
  else {
    const first = summary?.termsAgreement;
    const amount = first?.cena.prikaz, priceCommon = summary?.priceCommon;
    const approx = need?.priblizno ?? null;
    body = <ScrollView contentContainerStyle={s.content} keyboardShouldPersistTaps="handled">
      {heading}
      {visiblePane === 'overview' && summary ? <View style={s.overview}>
        <View style={s.valueWithArt}>
          <View style={s.valueArt}><FactArt kind="money" size={FACT_ROW_ART} /></View>
          <View style={s.valueCopy}>
            <T variant="priceRow" style={s.money}>{priceCommon && amount ? amount : summary.priceText}</T>
            {priceCommon && amount ? <T variant="note" tone="muted">{applicationPriceBasisText(first!.osnovaCene)}</T> : null}
          </View>
        </View>
        <FactRow art={summary.remote ? 'remote' : 'pin'} value={summary.placeText} size="detail" />
        {/* Owner, 26.11.2026: a task with its own day is in the schedule by itself; only a flexible one asks which day, here. */}
        {(() => {
          const mine = oneShownAgreement && anchor?.stanje === 'CONFIRMED' ? periods?.get(anchor.id.toLowerCase()) ?? null : null;
          const flexible = oneShownAgreement && !!anchor && isLiveAgreement(anchor) && anchor.stanje === 'CONFIRMED'
            && (isNoTermText(anchor.vremeTekst) || !anchor.prihvacenPocetak);
          const text = mine ? periodLine(mine) : summary.whenText;
          return (flexible || mine) && (periodSnapshot || periodError) ? <Press accessibilityRole="button" accessibilityLabel={periodError ? 'Ponovo učitajte Vaše vreme' : mine ? `U Vašem rasporedu: ${text}` : `${text}. Dodajte u raspored`}
            onPress={() => openPeriod(anchor!.id)} style={s.calendarRow}>
            <FactRow art="calendar" value={text} size="detail" />
            <T variant="note" style={s.periodAdd}>{periodError ? 'Vaše vreme nije učitano · pokušajte ponovo' : mine ? 'U Vašem rasporedu · promenite' : 'Dodajte u raspored'}</T>
          </Press> : <FactRow art="calendar" value={text} size="detail" />;
        })()}
        {(owner ? need?.opis?.trim() : taskText) ? <View style={s.block}><T variant="label" tone="muted">Dogovoreni posao</T><T variant="copy">{owner ? need!.opis!.trim() : taskText}</T></View> : null}
        {!summary.placeCommon ? <T variant="meta" tone="muted">Mesto svakog Dogovora navedeno je uz odgovarajuću osobu.</T>
          : !summary.remote && anchor && isLiveAgreement(anchor)
          ? <AgreementPrivateLocation agreement={anchor} enabled={shownFocused} onRequestAddress={() => openAgreement(anchor.id, loadedRun)} />
          : !summary.remote && approx ? <View style={s.block}>
            <LocationMapPreview points={[{ id: 'area', label: 'Približno mesto', latitude: approx.lat, longitude: approx.lng }]} coarse height={184} scopeKey={`dogovor:${needId}`} />
            <T variant="meta" tone="muted">Približno mesto zadatka.</T>
          </View> : null}
        {/* A worker's Dogovor: the task owner, the message, "···" and the next step stand right here (owner, 25.11.2026). */}
        {!owner && live[0] ? cards.get(live[0]) : live.length ? <Press accessibilityRole="button" accessibilityLabel={`${owner ? 'Dogovoreno sa' : 'Objavio zadatak'}: ${live.map(person => person.name).join(', ')}`}
          accessibilityHint={owner ? 'Otvara dogovorene osobe.' : 'Otvara profil i ocene.'}
          onPress={() => owner ? setPane('agreed') : openProfile(live[0].profileId)} style={s.peopleRow}>
          <View style={s.peopleCopy}>
            <T variant="bodyStrong">{owner ? 'Dogovoreno sa' : 'Objavio zadatak'}</T>
            <T variant="note" tone="muted" numberOfLines={1}>{live.map(person => person.name.split(' ')[0]).join(', ')}</T>
          </View>
          <View style={s.peopleFaces}>{live.slice(0, 3).map((person, index) => <View key={person.agreementId} style={index ? s.peopleOverlap : undefined}>
            <Face person={person} size={40} /></View>)}</View>
          {owner && summary.total ? <T variant="bodyStrong">{summary.filled}/{summary.total}</T> : null}
        </Press> : <T variant="note" tone="muted">{owner ? 'Još niko nije izabran. Pogledajte prijave.' : 'Podaci o naručiocu nisu dostupni.'}</T>}
      </View> : null}
      {visiblePane === 'agreed' ? <View style={s.list}>
        {live.length ? live.map(person => cards.get(person))
          : retained.length ? null : <StateView compact art="agreements" title={owner ? 'Još nema dogovorenih osoba' : 'Dogovor nije aktivan'}
            body={owner ? 'Prevucite prijavu udesno da izaberete osobu.' : 'Ranije saradnje su ispod.'} />}
        {retained.length ? <><T variant="label" tone="muted" style={s.earlierTitle}>Sačuvana evidencija</T>
          <T variant="note" tone="muted">Uslovi ovih završenih saradnji uklonjeni su nakon tri godine.</T>
          {retained.map(person => cards.get(person))}</> : null}
        {earlier.length ? <><T variant="label" tone="muted" style={s.earlierTitle}>Ranije</T>{earlier.map(person => cards.get(person))}</> : null}
      </View> : null}
      {visiblePane === 'overview' && !owner && retained.length ? <View style={s.list}>
        <T variant="label" tone="muted">Sačuvana evidencija</T>
        <T variant="note" tone="muted">Uslovi ovih završenih saradnji uklonjeni su nakon tri godine.</T>
        {retained.map(person => cards.get(person))}
      </View> : null}
      {visiblePane === 'applications' && canReadTask ? <View style={s.list}>
        {candidatePage.loading && !candidatePage.items.length ? <StateView skeleton={{ rows: 2, face: true }} title="Učitavamo prijave…" body="Proveravamo ko se prijavio." />
          : candidatePage.error ? <StateView kind="error" art="applications" title="Prijave nisu učitane" body="Proverite vezu i pokušajte ponovo."
            primary={{ label: 'Pokušajte ponovo', onPress: () => { void candidatePager.reload(); } }} />
            : !appRows.length && !candidatePage.hasMore ? <StateView compact art="applications" title="Nema novih prijava" body="Kada se neko prijavi, videćete ga ovde." />
            : <>
                {appRows.length ? <T variant="note" tone="muted">Prevucite udesno da prihvatite, ulevo da odbijete.</T> : null}
                {appRows.map(c => <ApplicationSwipeCard key={`${c.prijavaId}:${c.potrebaRevizija}:${c.verzija}`} candidate={c} onAvatar={() => openProfile(c.radnikProfilId)}
                  busy={deciding !== null && deciding.error === null} error={deciding?.id === c.prijavaId ? deciding.error : null}
                  onAccept={() => accept(c)} onDecline={() => { void decline(c); }} />)}
                {candidatePage.hasMore ? <V2Action tone="neutral" kind="secondary" label={candidatePage.moreError ? 'Ponovite učitavanje prijava' : candidatePage.loadingMore ? 'Učitavamo prijave…' : 'Učitajte još prijava'}
                  disabled={candidatePage.loadingMore} onPress={() => { void candidatePager.loadMore(); }} /> : null}
              </>}
      </View> : null}
      {visiblePane === 'messages' ? <View style={s.list}>
        {hasGroup ? <Press accessibilityRole="button" accessibilityLabel="Grupni razgovor, svi učesnici zadatka" onPress={() => setPane('group')} style={s.peopleRow}>
          <FactArt kind="chat" size={40} />
          <View style={s.peopleCopy}><T variant="bodyStrong">Grupni razgovor</T>
            <T variant="note" tone="muted" numberOfLines={1}>Svi učesnici zadatka</T></View>
          <Glyph name="caret-right" size={20} tone="muted" />
        </Press> : null}
        {live.map(person => <Press key={person.agreementId} accessibilityRole="button" accessibilityLabel={`Privatna poruka: ${person.name}`}
          onPress={() => openAgreement(person.agreementId, loadedRun)} style={s.peopleRow}>
          <Face person={person} size={40} />
          <View style={s.peopleCopy}><T variant="bodyStrong" numberOfLines={1}>{person.name}</T>
            <T variant="note" tone="muted" numberOfLines={1}>Privatna poruka</T></View>
          <Glyph name="caret-right" size={20} tone="muted" />
        </Press>)}
      </View> : null}
    </ScrollView>;
  }

  if (!shownFocused || !shownForeground) return null;
  return <SafeAreaView edges={['top']} style={s.screen}>
    {bar}
    {body}
    {periodFor && user && shownFocused && loadedRun === periodFor.run
      && items?.some(item => item.id === periodFor.id && !isRetainedAgreement(item) && item.stanje === 'CONFIRMED') ? <MyPeriodSheet key={`${periodFor.id}:${periodFor.run}`} agreementId={periodFor.id}
      account={{ accountId: user.id, accountRevision }} isCurrent={() => focused.current && owns(periodFor.run, user.id)}
      current={periods?.get(periodFor.id.toLowerCase()) ?? null} onClose={() => setPeriodFor(null)}
      day={items?.find(item => item.id === periodFor.id)?.prihvacenPocetak ?? null}
      onSaved={period => {
        if (!owns(periodFor.run, user.id)) return;
        setPeriodSnapshot(current => {
          if (!current || current.run !== periodFor.run) return current;
          const next = new Map(current.items), key = periodFor.id.toLowerCase();
          if (period) next.set(key, period); else next.delete(key);
          return { run: current.run, items: next };
        });
      }} /> : null}
    {menuFor ? <ActionSheet label={`Radnje: ${menuFor.person.name}`} onClose={() => setMenuFor(null)} actions={personActions(menuFor)} /> : null}
    <PublicProfileSheet state={profile} onClose={() => { profileRequest.current++; profileFor.current = null; setProfile(null); }}
      onRetry={() => openProfile(profileFor.current)}
      photo={(profileId, size) => <ProfilePhoto profileId={profileId} size={72} fallback={<Avatar initials={null} size={72} />} />} />
  </SafeAreaView>;
}

const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: sys.color.ground },
  flex: { flex: 1, minWidth: 0 },
  content: { padding: layout.gutter, gap: sys.space.md, paddingBottom: sys.space.xl * 2 },
  overview: { gap: sys.space.md },
  valueArt: { width: FACT_ROW_ART, height: FACT_ROW_ART },
  valueWithArt: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, minHeight: FACT_ROW_ART },
  valueCopy: { flex: 1, minWidth: 0, flexDirection: 'row', flexWrap: 'wrap', alignItems: 'baseline', columnGap: sys.space.sm },
  money: { color: sys.color.money },
  block: { gap: sys.space.sm },
  peopleRow: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, padding: sys.space.md, minHeight: 64,
    borderRadius: sys.radius.card, backgroundColor: sys.color.wash },
  peopleCopy: { flex: 1, minWidth: 0, gap: 2 },
  peopleFaces: { flexDirection: 'row', alignItems: 'center' },
  peopleOverlap: { marginLeft: -10 },
  list: { gap: sys.space.md },
  earlierTitle: { marginTop: sys.space.sm },
  person: { gap: sys.space.md, paddingVertical: sys.space.lg, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: sys.color.line },
  personHead: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  personWho: { flex: 1, minWidth: 0, flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  personFacts: { gap: sys.space.sm },
  personFoot: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  periodAddInline: { color: sys.color.green },
  periodAdd: { color: sys.color.green, paddingLeft: FACT_ROW_ART + sys.space.md },
  calendarRow: { gap: 2 },
  iconButton: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', borderRadius: 22 },
  inline: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  dot: { width: 8, height: 8, borderRadius: 4, backgroundColor: sys.color.warn },
  warn: { color: sys.color.warn, flexShrink: 1 },
});
