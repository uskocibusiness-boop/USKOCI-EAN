import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { ScreenHeader } from '../../../ui/system/ScreenHeader';
import { ProfileMenuEntry } from '../../../ui/profile/ProfileMenuEntry';
import { ChromeIconButton } from '../../../ui/system/ScreenChrome';
import { AppState, BackHandler, Keyboard } from 'react-native';
import { router, useFocusEffect, useLocalSearchParams } from 'expo-router';
import type { DogovorProjekcija } from '../../../contracts/projections';
import { useOwnAgreementGroupsPager } from '../../../hooks/useOwnAgreementGroupsPager';
import { useAgreementIncomingRefresh } from '../../../hooks/useAgreementIncomingRefresh';
import { ownAgreementView, ownAgreementScope, type OwnAgreementPageRequest } from '../../../data/ownAgreementGroupsPage';
import { sesijaSada, useSesija } from '../../../store/sesija';
import { izvorSada, useIzvor } from '../../../store/uloga';
import type { AgreementTaskGroup, HistoryFilter, AgreementRoleFilter } from '../../../ui/agreements/agreementListModel';
import { AGREEMENT_SEARCH_MAX_LENGTH } from '../../../ui/agreements/agreementSearch';
import { AgreementCollectionPresentation, type AgreementCollectionSection } from '../../../ui/v2/AgreementCollectionPresentation';
import { useSyncRef } from '../../../hooks/useSyncRef';

export default function Dogovori() {
  const { user, accountRevision } = useSesija();
  return <AgreementListSession key={`${user?.id ?? ''}:${accountRevision}`} />;
}
type SearchChoice = { query: string; open: boolean };
type AgreementChoices = {
  routeSection: string | undefined;
  section: AgreementCollectionSection;
  confirmationOnly: boolean;
  historyFilter: HistoryFilter;
  roleFilter: AgreementRoleFilter;
  searches: { active: SearchChoice; history: SearchChoice };
};
const emptySearch = (): SearchChoice => ({ query: '', open: false });
const initialChoices = (routeSection: string | undefined): AgreementChoices => ({
  routeSection, section: routeSection === 'istorija' ? 'history' : 'active',
  confirmationOnly: false, historyFilter: 'all', roleFilter: 'all',
  searches: { active: emptySearch(), history: emptySearch() },
});
function AgreementListSession() {
  // Display choices contain no private rows. Keep them through the foreground
  // privacy gate, but retire them with the account incarnation above.
  // The profile's "završeni Dogovori" lands on the section that holds the finished ones (`odeljak=istorija`), also when the tab is
  // already mounted; without the param nothing changes.
  const { odeljak } = useLocalSearchParams<{ odeljak?: string }>();
  const [choices, setChoices] = useState(() => initialChoices(odeljak));
  // A new route entry resets the list before its children render. Clearing the
  // parameter below makes the next profile/planner entry observable as a new one.
  if (choices.routeSection !== odeljak) {
    setChoices(current => odeljak === 'istorija'
      ? { ...initialChoices(odeljak), searches: { ...current.searches, history: emptySearch() } }
      : { ...current, routeSection: odeljak });
  }
  const { section, confirmationOnly, historyFilter, roleFilter, searches } = choices;
  const search = searches[section];
  const setSection = (value: AgreementCollectionSection) => setChoices(current => ({ ...current, section: value }));
  const setConfirmationOnly = (value: boolean) => setChoices(current => ({ ...current, confirmationOnly: value }));
  const setHistoryFilter = (value: HistoryFilter) => setChoices(current => ({ ...current, historyFilter: value }));
  const setRoleFilter = (value: AgreementRoleFilter) => setChoices(current => ({ ...current, roleFilter: value, confirmationOnly: false }));
  const changeSearch = (value: SearchChoice) => setChoices(current => ({ ...current,
    searches: { ...current.searches, [current.section]: value } }));
  // Previous collaborations are a child view, not a second root tab. Android
  // Back returns to the same list and filters before leaving Dogovori.
  useFocusEffect(useCallback(() => {
    if (section !== 'history' && !search.open) return;
    const subscription = BackHandler.addEventListener('hardwareBackPress', () => {
      if (search.open) { Keyboard.dismiss(); changeSearch(emptySearch()); }
      else setSection('active');
      return true;
    });
    return () => subscription.remove();
  }, [section, search.open]));
  // Consume the entry once. Back from a detail then preserves the chosen view.
  useEffect(() => {
    if (odeljak !== 'istorija') return;
    router.setParams({ odeljak: undefined });
  }, [odeljak]);
  // The live visit answers retained callbacks; the drawn copy (WI-40) is written with it, so a batched
  // background→foreground transition still draws a new generation.
  const [initialVisit] = useState(() => ({ active: AppState.currentState !== 'background' && AppState.currentState !== 'inactive', generation: 0 }));
  const foregroundRef = useRef({ ...initialVisit });
  const [visit, setVisit] = useState(initialVisit);
  useEffect(() => {
    const subscription = AppState.addEventListener('change', value => {
      const active = value === 'active';
      if (foregroundRef.current.active === active) return;
      foregroundRef.current.active = active; foregroundRef.current.generation++;
      setVisit({ ...foregroundRef.current });
    });
    return () => subscription.remove();
  }, []);
  // Retire private rows and callbacks synchronously, including a batched
  // background→foreground transition; returning creates a fresh owned read.
  return visit.active ? <OwnedAgreements key={visit.generation}
    search={search} onSearch={changeSearch} foregroundRef={foregroundRef} foregroundGeneration={visit.generation} section={section} confirmationOnly={confirmationOnly} historyFilter={historyFilter} roleFilter={roleFilter}
    onSection={setSection} onConfirmationOnly={setConfirmationOnly} onHistoryFilter={setHistoryFilter} onRoleFilter={setRoleFilter} /> : null;
}
function OwnedAgreements({ foregroundRef, foregroundGeneration, section, confirmationOnly, historyFilter, roleFilter, onSection, onConfirmationOnly, onHistoryFilter, onRoleFilter, search, onSearch }: {
  search: { query: string; open: boolean }; onSearch: (value: { query: string; open: boolean }) => void;
  foregroundRef: { readonly current: { active: boolean; generation: number } }; foregroundGeneration: number; section: AgreementCollectionSection; confirmationOnly: boolean; historyFilter: HistoryFilter; roleFilter: AgreementRoleFilter;
  onSection: (value: AgreementCollectionSection) => void; onConfirmationOnly: (value: boolean) => void; onHistoryFilter: (value: HistoryFilter) => void; onRoleFilter: (value: AgreementRoleFilter) => void;
}) {
  const source = useIzvor(), { user, accountRevision } = useSesija();
  const focus = useRef<object | null>(null), navigating = useRef(false);
  const [scope, setScope] = useState<object | null>(null);
  const readGeneration = useRef(0);
  // The read generation as drawn (WI-40): written together with the ref when a read starts.
  const [renderedReadGeneration, setReadGenerationShown] = useState(0);
  useFocusEffect(useCallback(() => {
    const owner = {}; focus.current = owner; navigating.current = false;
    // Publish the focus token as state, exactly as Početna does. A ref written inside an effect
    // re-renders nothing, so a screen that read it during render kept the token of its FIRST
    // visit: come back to the screen and the guard compared an old token against a new one and
    // refused every press, silently, for the rest of that screen's life.
    setScope(owner);
    return () => { if (focus.current === owner) { focus.current = null; setScope(null); } };
  }, [source]));
  const load = useCallback(async (request: OwnAgreementPageRequest) => {
    // A root read advances the drawn generation so callbacks from older rows cannot act on the new list.
    if (request.cursor === null) {
      readGeneration.current++; setReadGenerationShown(readGeneration.current);
    }
    return source.mojiDogovoriStrana(request);
  }, [source]);
  const view = useMemo(() => ownAgreementView({ section, role: roleFilter, outcome: historyFilter,
    confirmationOnly, query: search.query }), [section, roleFilter, historyFilter, confirmationOnly, search.query]);
  const { state: pages, pager, inView } = useOwnAgreementGroupsPager(load, view);
  const refreshIncoming = useCallback(async () => { await pager.refresh(); }, [pager]);
  useAgreementIncomingRefresh({ accountId: user?.id ?? '', accountRevision, agreementId: null,
    enabled: !!user?.id && source.poreklo === 'supabase', source, refresh: refreshIncoming });
  const data = useMemo(() => inView ? pages.items.flatMap(group => group.items) : null, [inView, pages.items]);
  // Only the displayed view loads. A failed later page keeps the prior cards;
  // a failed refresh keeps them explicitly stale. Detail reads remain authoritative.
  const resource = { data, loading: !inView || pages.loading, refreshing: inView && pages.refreshing,
    error: inView && pages.error, refreshError: inView && pages.refreshError, refresh: () => pager.refresh() };
  const pageCounts = inView && pages.counts?.viewKey === ownAgreementScope(view) ? pages.counts : null;
  const latest = useRef(resource); useSyncRef(latest, resource);
  const current = () => foregroundRef.current.active && foregroundRef.current.generation === foregroundGeneration && renderedReadGeneration === readGeneration.current
    && !!scope && focus.current === scope && !!user?.id && sesijaSada().user?.id === user.id
    && sesijaSada().accountRevision === accountRevision && izvorSada() === source
    && AppState.currentState !== 'background' && AppState.currentState !== 'inactive';
  const navigate = (action: () => void) => {
    if (current() && !navigating.current) { navigating.current = true; action(); }
  };
  // A card is acted on only while it is a row of the list on screen: a retained card from an older read is refused.
  const shown = (agreement: DogovorProjekcija) => {
    const value = latest.current;
    return !value.loading && !value.refreshing && !value.error && value.data === resource.data && !!value.data?.includes(agreement);
  };
  const open = (agreement: DogovorProjekcija) => {
    if (!shown(agreement)) return;
    navigate(() => router.navigate({ pathname: '/dogovor/[id]', params: { id: agreement.id } }));
  };
  // The rating strip of a finished Dogovor goes straight to its rating (round-1 critique A2), the same route the
  // Dogovor's own footer opens, behind the same guards. The list offers it only while the Dogovor says the rating is
  // possible; the rating screen reads for itself whether mine is still due. `from` names where Back returns.
  const rate = (agreement: DogovorProjekcija) => {
    if (!shown(agreement) || agreement.stanje !== 'COMPLETED' || !agreement.ocenaMoguca) return;
    navigate(() => router.navigate({ pathname: '/oceni-dogovor', params: { agreementId: agreement.id, from: 'dogovori' } }));
  };
  // One Dogovor screen per task (owner's design 22.11.2026). A Dogovor without a known task keeps its own screen.
  const openTask = (group: AgreementTaskGroup) => {
    const first = group.items[0];
    if (!first || !shown(first)) return;
    const needId = first.izvor?.zadatakId, role = first.ucesnici.find(person => person.viSte)?.uloga;
    if (!needId || (role !== 'narucilac' && role !== 'uskocer')) { open(first); return; }
    navigate(() => router.navigate({ pathname: '/dogovor/zadatak', params: { needId, role, title: first.naslov, id: first.id } }));
  };
  const onProfile = () => navigate(() => router.navigate('/profil'));
  return <AgreementCollectionPresentation header={<ScreenHeader title="Dogovori" showTitle onProfile={onProfile} profileEntry={<ProfileMenuEntry />}
    right={<>{search.open || search.query || !resource.loading && !resource.error && !!resource.data?.length ? <ChromeIconButton glyph="search"
      label={search.open ? 'Zatvorite pretragu Dogovora' : 'Pretražite Dogovore'} active={search.open}
      onPress={() => { if (current()) { if (search.open) Keyboard.dismiss(); onSearch(search.open ? { query: '', open: false } : { ...search, open: true }); } }} /> : null}<ChromeIconButton glyph="calendar" label="Raspored" onPress={() => navigate(() => router.navigate('/raspored'))} /></>} />} items={resource.data ?? []} loading={resource.loading} refreshing={resource.refreshing} refreshError={resource.refreshError} error={!!resource.error}
    search={{ ...search, onChange: query => { if (current()) onSearch({ query: query.slice(0, AGREEMENT_SEARCH_MAX_LENGTH), open: true }); },
      onToggle: () => { if (current()) onSearch(search.open ? { query: '', open: false } : { ...search, open: true }); } }}
    section={section} confirmationOnly={confirmationOnly} historyFilter={historyFilter} roleFilter={roleFilter}
    pagination={{ hasMore: inView && pages.hasMore, loadingMore: inView && pages.loadingMore, moreError: inView && pages.moreError,
      loadedGroups: inView ? pages.items.length : 0, counts: pageCounts,
      onMore: () => { if (current() && inView && !resource.loading && !resource.refreshing && !resource.error && !resource.refreshError) void pager.loadMore(); } }}
    onSection={value => { if (current()) onSection(value); }}
    onConfirmationOnly={value => { if (current()) onConfirmationOnly(value); }}
    onHistoryFilter={value => { if (current()) onHistoryFilter(value); }}
    onRoleFilter={value => { if (current()) onRoleFilter(value); }}
    onRefresh={() => { if (current()) void resource.refresh(); }} onOpenTask={openTask} onRate={rate}
    onCalendar={() => navigate(() => router.navigate('/raspored'))}
    onProfile={onProfile}
    onHome={() => navigate(() => router.navigate('/'))}
    // The two ways a first Dogovor begins, for the empty list: apply to a task, or publish one.
    onTasks={() => navigate(() => router.navigate('/zadaci'))} onPublish={() => navigate(() => router.navigate('/nova'))} />;
}
