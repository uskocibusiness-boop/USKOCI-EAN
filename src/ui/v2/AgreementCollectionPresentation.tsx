import { useCallback, useMemo, useRef, useState, type ReactNode } from 'react';
import { FlatList, Keyboard, Platform, StyleSheet, View, type ListRenderItemInfo } from 'react-native';
import { V2Action } from './V2Action';
import { SafeAreaView } from 'react-native-safe-area-context';
import type { DogovorProjekcija } from '../../contracts/projections';
import type { OwnAgreementCounts } from '../../data/ownAgreementGroupsPage';
import { Press } from '../Press';
import { useAppear } from '../system/Appear';
import { usePullRefresh } from '../system/usePullRefresh';
import { Glyph } from '../system/Glyph';
import { layout } from '../system/layout';
import { ChromeIconButton } from '../system/ScreenChrome';
import { StateView } from '../system/StateView';
import { SkeletonList } from '../system/Skeleton';
import { Surface } from '../system/Surface';
import { Segmented } from '../system/Segmented';
import { Disclosure } from '../system/Disclosure';
import { ProductSheet } from '../product/ProductSheet';
import { SettingsSwitchRow } from '../settings/SettingsPresentation';
import { sys } from '../system/tokens';
import { T } from '../Text';
import { SearchField } from './discovery/SearchParts';
import { agreementGroupMatchesSearch, agreementSearchQuery, AGREEMENT_SEARCH_MAX_LENGTH } from '../agreements/agreementSearch';
import { AgreementTaskCard } from '../agreements/AgreementTaskCard';
import { DiscoveryChipRow, type QuickChip } from './discovery/DiscoveryChipRow';
import { DateRangeGrid } from './discovery/DateRangeGrid';
import { GroupHeader } from '../agreements/GroupHeader';
import { agreementAttention, filterHistory, groupActiveAgreementTasks, type HistoryFilter, filterAgreementRole, groupAgreementTasks, isActiveAgreementTask, type AgreementTaskGroup, type AgreementRoleFilter } from '../agreements/agreementListModel';
import { useSyncRef } from '../../hooks/useSyncRef';

/** The root and its previous-collaborations view share the same owned list and filters. */
export type AgreementCollectionSection = 'active' | 'history';
type AgreementDateRange = { from: string; to: string | null };
type FilterDraft = { role: AgreementRoleFilter; confirmationOnly: boolean; outcome: HistoryFilter; range: AgreementDateRange | null };
const SECTIONS = [{ key: 'active' as const, label: 'Aktivni' }, { key: 'history' as const, label: 'Prethodni' }];
const ROLES = [
  ['all', 'Sve uloge', 'Vaši zadaci i zadaci na kojima uskačete'],
  ['narucilac', 'Moji zadaci', 'Kada drugi pomažu Vama'],
  ['uskocer', 'Uskačem', 'Kada Vi obavljate zadatak'],
] as const;
const OUTCOMES = [{ key: 'all' as const, label: 'Sve' }, { key: 'completed' as const, label: 'Završeni' }, { key: 'cancelled' as const, label: 'Otkazani' }];
type Props = {
  pagination?: { hasMore: boolean; loadingMore: boolean; moreError: boolean; loadedGroups: number;
    counts: OwnAgreementCounts | null; onMore: () => void };
  search?: { query: string; open: boolean; onChange: (value: string) => void; onToggle: () => void };
  items: readonly DogovorProjekcija[]; loading: boolean; refreshing?: boolean; refreshError?: boolean; error: boolean;
  section: AgreementCollectionSection; confirmationOnly: boolean;
  onSection: (value: AgreementCollectionSection) => void; onConfirmationOnly: (value: boolean) => void;
  onRefresh: () => void;
  /** The task card (owner's design 22.11.2026) opens one Dogovor screen per task. */
  onOpenTask: (group: AgreementTaskGroup) => void;
  /**
   * Opens the rating of a finished Dogovor straight from its card (round-1 critique A2). The route owns the guard and
   * the navigation. Without it the card still says the rating waits, as words inside the card's own press.
   */
  onRate?: (agreement: DogovorProjekcija) => void;
  /** Opens the planner (Raspored); the route owns the navigation. */
  onCalendar: () => void; onProfile: () => void; onHome: () => void;
  /**
   * The two ways to a first Dogovor, for the empty list: look at the tasks (to apply) or publish one. The route owns the navigation.
   * Without them the empty list can only lead to Početna, which is all a list drawn by itself can do.
   */
  onTasks?: () => void; onPublish?: () => void;
  /** The authorized root bar, including its search/calendar actions and account menu. Galleries may hand in a still one. */
  header?: ReactNode;
  /** Istorija shows "Sve · Završeni · Otkazani". The route may keep the choice through the foreground gate; without it the list keeps its own. */
  historyFilter?: HistoryFilter; onHistoryFilter?: (value: HistoryFilter) => void;
  roleFilter?: AgreementRoleFilter; onRoleFilter?: (value: AgreementRoleFilter) => void;
  /** "Now" for the day groups ("Danas", "Sutra"…). The screen leaves it out; the tests and the gallery fix it. */
  now?: Date;
};
/** The Aktivni list is groups, each a heading followed by its cards; one flat list keeps the virtualised window and the row memo. */
type ListRow = { id: string; kind: 'group'; title: string } | { id: string; kind: 'item'; task: AgreementTaskGroup };
const keyOf = (row: ListRow) => row.id;
/** Group titles belong to the next card; keep the full separation between two task cards. */
const Separator = ({ leadingItem }: { leadingItem?: ListRow }) => <View style={leadingItem?.kind === 'group' ? s.headingSeparator : s.separator} />;
/** Cells scrolled out of view are detached on Android; iOS gains nothing from it. No row holds a text input. */
const CLIP_OFFSCREEN = Platform.OS === 'android';
/** The minute the day groups are taken at: a number that changes once a minute, so rows memoised on it are not drawn again inside one. */
const minuteOf = (now?: Date) => Math.floor((now ?? new Date()).getTime() / 60_000) * 60_000;
/** Count the tasks shown in this group, not the separate people collaborating on each task. */
/** A civil day in Serbian time, YYYY-MM-DD. */
const serbianDayFormatter = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Europe/Belgrade', year: 'numeric', month: '2-digit', day: '2-digit' });
const serbianDayOf = (date: Date) => serbianDayFormatter.format(date);
const dayLabel = (day: string) => { const [y, m, d] = day.split('-'); return `${Number(d)}. ${Number(m)}. ${y}.`; };
/** A task is in the date range when one of its Dogovori starts on a day inside it; no range keeps everything. */
function inRange(task: AgreementTaskGroup, range: { from: string; to: string | null } | null): boolean {
  if (!range) return true;
  const to = range.to ?? range.from;
  return task.items.some(item => {
    const at = item.prihvacenPocetak ?? item.tacanTermin?.pocetak ?? null;
    if (!at) return false;
    const time = Date.parse(at);
    if (!Number.isFinite(time)) return false;
    const day = serbianDayOf(new Date(time));
    return day >= range.from && day <= to;
  });
}
/**
 * The offsets of the lists (WI-40): a search result starts at its top and keeps its place while the same search stays, the
 * plain list of a section keeps its place. Kept outside React state on purpose: a scroll must not draw the list again.
 */
function scrollMemory() {
  const search: Record<AgreementCollectionSection, { query: string; offset: number }> = { active: { query: '', offset: 0 }, history: { query: '', offset: 0 } };
  const plain: Record<AgreementCollectionSection, number> = { active: 0, history: 0 };
  const own = (section: AgreementCollectionSection, query: string) => {
    if (search[section].query !== query) search[section] = { query, offset: 0 };
    return search[section];
  };
  return {
    // Every read and write first retires the search offset of a different query, also the empty one (as drawing did before).
    read: (section: AgreementCollectionSection, query: string) => { const held = own(section, query); return query ? held.offset : plain[section]; },
    write(section: AgreementCollectionSection, query: string, y: number) { const held = own(section, query); if (query) held.offset = y; else plain[section] = y; },
  };
}
/** D01 shares the accepted Agreement projection in both account roles. Presentation only. */
export function AgreementCollectionPresentation(props: Props) {
  const { items, section, confirmationOnly, loading, error, onRate } = props;
  const [ownSearch, setOwnSearch] = useState({ active: { query: '', open: false }, history: { query: '', open: false } });
  const search = props.search ?? { ...ownSearch[section],
    onChange: (query: string) => setOwnSearch(value => ({ ...value, [section]: { open: true, query: query.slice(0, AGREEMENT_SEARCH_MAX_LENGTH) } })),
    onToggle: () => setOwnSearch(value => ({ ...value, [section]: value[section].open ? { query: '', open: false } : { ...value[section], open: true } })) };
  const query = agreementSearchQuery(search.query);
  // Where each list stood, kept across its remounts (one per section and search); written by scrolling, read when a list mounts.
  const [offsets] = useState(scrollMemory);
  const stale = !!props.refreshError && !loading && !error;
  // The pull spinner answers a pull only; a read of its own (a focus, a tab) does not raise it (the owner's "dot", 8 Oct 2026).
  const pull = usePullRefresh(props.onRefresh, !!(props.refreshing ?? loading));
  // "Čeka Vas" (owner 22.11.2026) is a filter, not a section: it narrows the active Dogovori to those waiting for my action.
  const filtering = section === 'active' && confirmationOnly;
  // Istorija's chips: the route may keep the choice through the foreground gate; a list drawn without that keeps its own.
  const [ownHistoryFilter, setOwnHistoryFilter] = useState<HistoryFilter>('all');
  const historyFilter = props.historyFilter ?? ownHistoryFilter;
  const setHistoryFilter = props.onHistoryFilter ?? setOwnHistoryFilter;
  const [ownRoleFilter, setOwnRoleFilter] = useState<AgreementRoleFilter>('all');
  // Date filter (from - to): the accepted start of a Dogovor, in Serbian time.
  const [dateRange, setDateRange] = useState<AgreementDateRange | null>(null);
  const [filterDraft, setFilterDraft] = useState<FilterDraft | null>(null);
  const [periodOpen, setPeriodOpen] = useState(false);
  const roleFilter = props.roleFilter ?? ownRoleFilter;
  const setRoleFilter = props.onRoleFilter ?? setOwnRoleFilter;
  const openFilters = () => {
    Keyboard.dismiss();
    setPeriodOpen(!!dateRange);
    setFilterDraft({ role: roleFilter, confirmationOnly: filtering, outcome: historyFilter, range: dateRange });
  };
  const closeFilters = () => setFilterDraft(null);
  const applyFilters = () => {
    if (!filterDraft) return;
    if (filterDraft.role !== roleFilter) setRoleFilter(filterDraft.role);
    if (filterDraft.confirmationOnly !== filtering) props.onConfirmationOnly(section === 'active' && filterDraft.confirmationOnly);
    if (filterDraft.outcome !== historyFilter) setHistoryFilter(filterDraft.outcome);
    setDateRange(filterDraft.range);
    closeFilters();
  };
  const roleItems = useMemo(() => filterAgreementRole(items, roleFilter), [items, roleFilter]);
  const counts = props.pagination?.counts;
  const now = minuteOf(props.now);
  const todayDay = serbianDayOf(new Date(now));
  const tasks = useMemo(() => groupAgreementTasks(roleItems), [roleItems]);
  const activeItems = useMemo(() => tasks.filter(isActiveAgreementTask), [tasks]);
  const historyItems = useMemo(() => tasks.filter(task => !isActiveAgreementTask(task)), [tasks]);
  // Aktivni is groups ("Čeka tebe" first, then the days), each a heading and its cards; Istorija keeps the newest-first order
  // the server gave, narrowed by its chips. One flat list, so the window and the row memo stay as they were.
  const rows = useMemo<ListRow[]>(() => {
    if (section === 'history') return historyItems.filter(task => filterHistory(task.items, historyFilter).length > 0 && agreementGroupMatchesSearch(task, query, historyFilter) && inRange(task, dateRange))
      .map(task => ({ id: task.key, kind: 'item' as const, task }));
    const pool = activeItems.filter(task => (!filtering || task.items.some(item => agreementAttention(item) !== null)) && agreementGroupMatchesSearch(task, query) && inRange(task, dateRange));
    const groups = groupActiveAgreementTasks(pool, new Date(now));
    let upcomingStarted = false;
    return groups.flatMap(group => {
      const upcoming = group.key === 'tomorrow' || group.key === 'week' || group.key === 'later';
      // A clean list: what waits for me stays on top (the server's order) without a "Čeka Vas" heading.
      const heading: ListRow[] = upcoming && upcomingStarted || group.key === 'waiting' ? [] : [{ id: upcoming ? 'group:upcoming' : `group:${group.key}`, kind: 'group',
        title: upcoming ? 'Sledeće' : group.key === 'undated' ? 'Bez tačnog termina' : group.key === 'past' ? 'Ranije, još otvoreno' : group.title }];
      if (upcoming) upcomingStarted = true;
      // Keep the accepted chronology and whole task groups, including overdue
      // unfinished work. The cards themselves carry the exact day and time.
      return [...heading, ...group.items.map(task => ({ id: task.key, kind: 'item' as const, task }))];
    });
  }, [section, filtering, activeItems, historyItems, historyFilter, now, query, dateRange]);
  const settledRead = !loading && !error;
  const freshRead = settledRead && !stale;
  const activeCount = counts?.active ?? activeItems.length, historyCount = counts?.history ?? historyItems.length;
  const appear = useAppear();
  // The waiting state was on screen before these rows: they are news, so the first few arrive once (M-02). A warm return
  // with rows already there and a change of set or filter stay still.
  // Once loading was seen it stays seen (WI-40: state adjusted while drawing, instead of a ref written there).
  const [sawLoading, setSawLoading] = useState(false);
  if (loading && !sawLoading) setSawLoading(true);
  appear.settle(rows.filter(row => row.kind === 'item').map(keyOf), JSON.stringify([section, filtering, historyFilter, roleFilter, query]), { afterLoading: sawLoading || loading });
  // `useAppear` returns a new object each render over the same two refs, and the route's `onOpenTask`
  // is a fresh closure each render; both are read through refs so `renderItem` keeps its identity.
  const appearRef = useRef(appear); useSyncRef(appearRef, appear);
  const rateRef = useRef(onRate); useSyncRef(rateRef, onRate);
  const rateItem = useCallback((item: DogovorProjekcija) => rateRef.current?.(item), []);
  const rates = !!onRate;
  const taskRef = useRef(props.onOpenTask); useSyncRef(taskRef, props.onOpenTask);
  const openTask = useCallback((group: AgreementTaskGroup) => taskRef.current(group), []);
  const renderItem = useCallback(({ item: row, index }: ListRenderItemInfo<ListRow>) => row.kind === 'group'
    ? <GroupHeader title={row.title} first={index === 0} />
    : <AgreementTaskCard group={row.task} index={index} animate={appearRef.current.isNew(row.id)} stale={stale}
      onOpen={openTask} onRate={rates ? rateItem : undefined} />, [openTask, rateItem, rates, stale]);
  // A set that is empty while the other one is not leads to the one that has Dogovori, with the filter off, so the
  // way forward never lands on another empty view (review r3 item 7).
  const target: AgreementCollectionSection = (section === 'active' && !filtering) || !activeCount ? 'history' : 'active';
  const showOther = () => { props.onSection(target); props.onConfirmationOnly(false); };
  // A chip of Istorija that holds nothing while the other chips do: the way forward is "Sve", not another set.
  const narrowedEmpty = section === 'history' && historyFilter !== 'all' && historyCount > 0;
  const emptyRole = roleFilter !== 'all' && (counts ? counts.active + counts.history === 0 && counts.hasAny : roleItems.length === 0 && items.length > 0);
  const clearRole = () => {
    setRoleFilter('all'); props.onConfirmationOnly(false); setHistoryFilter('all');
  };
  const historyInActive = section === 'history' && (counts?.historyInActive ?? activeItems.some(task => task.items.some(item => item.stanje === 'COMPLETED' || item.stanje === 'CANCELLED')));
  const historyEmptyTitle = historyFilter === 'completed' ? 'Nema završenih Dogovora'
    : historyFilter === 'cancelled' ? 'Nema otkazanih Dogovora' : 'Još nema prethodnih saradnji';
  // Reading, a failed read, nothing in this set and nothing yet remain distinct. Nothing yet leads to the two
  // ways a Dogovor begins (look at the tasks; publish one) when the route can take the person there, and otherwise to Početna.
  const first = props.onTasks ? { label: 'Pogledajte zadatke', onPress: props.onTasks } : { label: 'Idite na Početnu', onPress: props.onHome };
  const second = props.onTasks ? props.onPublish ? { label: 'Objavi zadatak', onPress: props.onPublish } : { label: 'Idite na Početnu', onPress: props.onHome } : undefined;
  const empty = <View style={s.empty}>
    {/* Owner, 24.11.2026: while the first read is on its way, cards of the same shape stand where the Dogovori will be, so nothing jumps. */}
    {loading ? <SkeletonList variant="record" count={3} foot label={section === 'history' ? 'Učitavamo prethodne saradnje' : 'Učitavamo Dogovore'} />
      : error ? <StateView kind="error" art="agreements" title="Ne možemo da učitamo Dogovore" body="Pokušajte ponovo da proverite stanje."
        primary={{ label: 'Pokušajte ponovo', onPress: props.onRefresh }} />
        : query ? <StateView compact art="agreements" title={stale || props.refreshing ? 'Rezultati pretrage nisu potvrđeni' : 'Nema rezultata u ovom pregledu'}
          body={stale || props.refreshing ? 'Pretraga obuhvata samo poslednje učitane podatke. Osvežite Dogovore.' : 'Pokušajte sa drugim naslovom, imenom saradnika ili prikazanim mestom. Izabrana uloga i ishod ostaju važeći.'}
          primary={stale || props.refreshing ? { label: 'Osvežite Dogovore', onPress: props.onRefresh } : { label: 'Obrišite pretragu', onPress: () => search.onChange('') }} />
        : dateRange ? <StateView compact art="agreements" title={stale || props.refreshing ? 'Rezultati za ovaj period nisu potvrđeni'
          : props.pagination?.hasMore ? 'Nema Dogovora u ovom periodu među učitanim saradnjama' : 'Nema Dogovora u izabranom periodu'}
          body={stale || props.refreshing ? 'Prikaz obuhvata poslednje učitane podatke. Osvežite Dogovore.'
            : props.pagination?.hasMore ? 'Učitajte još saradnji ili izmenite period.' : 'Izmenite period ili uklonite filter.'}
          primary={stale || props.refreshing ? { label: 'Osvežite Dogovore', onPress: props.onRefresh } : { label: 'Izmenite filtere', onPress: openFilters }} />
        : emptyRole ? <StateView compact art="agreements" title="Nema Dogovora u ovoj ulozi" primary={{ label: 'Prikažite sve uloge', onPress: clearRole }} />
        : (counts?.hasAny ?? items.length > 0) ? <StateView compact art="agreements"
          title={filtering ? 'Nijedan Dogovor ne čeka Vašu potvrdu' : section === 'active' ? 'Nema aktivnih Dogovora'
            : historyInActive && !narrowedEmpty ? 'Saradnje su uz aktivne zadatke' : historyEmptyTitle}
          body={historyInActive ? 'Završene i otkazane saradnje ostaju uz isti zadatak dok još ima obaveza. Pronađite ih u Dogovorima.' : undefined}
          primary={narrowedEmpty ? { label: 'Prikažite sve', onPress: () => setHistoryFilter('all') }
            : target === 'history' ? first : { label: 'Pogledajte Dogovore', onPress: showOther }} />
          : <StateView hero art="agreements" title={section === 'history' ? historyEmptyTitle : 'Još nemate Dogovora'}
            body={section === 'history' ? 'Ovde će biti završeni i otkazani Dogovori.' : 'Dogovor nastaje kada izaberete prijavu ili druga strana prihvati Vašu prijavu.'}
            primary={first} quiet={second} />}
  </View>;
  // Lifecycle is independent of the existing role/confirmation/date filters. The panel edits a local draft only.
  const applied: QuickChip[] = [
    ...(roleFilter !== 'all' ? [{ key: 'role', label: roleFilter === 'narucilac' ? 'Moji zadaci' : 'Uskačem', selected: true, removable: true,
      onPress: () => setRoleFilter('all') }] : []),
    ...(filtering ? [{ key: 'waiting', label: 'Čeka Vas', selected: true, removable: true, onPress: () => props.onConfirmationOnly(false) }] : []),
    ...(section === 'history' && historyFilter !== 'all' ? [{ key: 'outcome', label: historyFilter === 'completed' ? 'Završeni' : 'Otkazani', selected: true, removable: true,
      onPress: () => setHistoryFilter('all') }] : []),
    ...(dateRange ? [{ key: 'period', label: dayLabel(dateRange.from) + (dateRange.to && dateRange.to !== dateRange.from ? ` – ${dayLabel(dateRange.to)}` : ''),
      selected: true, removable: true, onPress: () => setDateRange(null) }] : []),
  ];
  const hasRootHeader = props.header != null;
  const back = <ChromeIconButton glyph="back" label={section === 'history' ? 'Nazad na aktivne Dogovore' : 'Nazad na Početnu'}
    onPress={() => { if (section === 'history') { props.onSection('active'); return; } props.onHome?.(); }} />;
  const filters = <ChromeIconButton glyph="filters" label={applied.length ? `Filteri, primenjeno ${applied.length}` : 'Filteri'}
    active={applied.length > 0} onPress={openFilters} />;
  const choices = <Segmented appearance="underline" equal options={SECTIONS} value={section}
    onChange={value => { props.onSection(value); props.onConfirmationOnly(false); }} />;
  return <SafeAreaView edges={['top', 'left', 'right']} style={s.screen}>
    {props.header}
    {/* The route already owns the root search toggle. A retained query stays visible; isolated galleries keep their standalone search. */}
    {!hasRootHeader || search.open || query ? <View style={s.topBar}>
      {!hasRootHeader ? back : null}
      <View style={s.searchGrow}>
        <SearchField testID="agreement-search-input" label="Pretraga Dogovora po zadatku ili osobi" placeholder="Zadatak ili osoba" clearLabel="Obrišite pretragu"
          value={search.query} onChangeText={value => { if (!search.open) search.onToggle(); search.onChange(value); }}
          autoFocus={hasRootHeader && search.open} maxLength={AGREEMENT_SEARCH_MAX_LENGTH} returnKeyType="search" onSubmit={() => Keyboard.dismiss()} />
      </View>
      {!hasRootHeader ? filters : null}
    </View> : null}
    {hasRootHeader ? <View style={s.filterBar}>
      {/* The "Aktivni" tab beside it is the way back; an arrow here looked like leaving Dogovori. */}
      <View style={s.searchGrow}>{choices}</View>
      {filters}
    </View> : choices}
    {applied.length ? <DiscoveryChipRow chips={applied} testID="agreement-applied-filters" /> : null}
    {query && props.refreshing && !loading && !error ? <T variant="note" tone="muted" style={s.searchNote} accessibilityLiveRegion="polite">Osvežavamo rezultate. Pretraga trenutno obuhvata poslednje učitane podatke.</T> : null}
    {filterDraft ? <ProductSheet title="Filteri Dogovora" placement="bottom" onClose={closeFilters}
      footer={() => <View style={s.sheetActions}>
        <View style={s.sheetAction}><V2Action tone="neutral" kind="quiet" label="Obrišite izbor"
          onPress={() => setFilterDraft({ role: 'all', confirmationOnly: false, outcome: 'all', range: null })} /></View>
        <View style={s.sheetAction}><V2Action tone="neutral" label="Primenite" onPress={applyFilters} /></View>
      </View>}>
      {() => <View style={s.filterSections}>
        <View style={s.filterSection} accessibilityRole="radiogroup" accessibilityLabel="Vaša uloga">
          <T variant="bodyStrong" accessibilityRole="header">Vaša uloga</T>
          {ROLES.map(([key, label, help]) => <Press key={key} accessibilityRole="radio" accessibilityLabel={label}
            accessibilityHint={help} accessibilityState={{ checked: filterDraft.role === key }}
            onPress={() => setFilterDraft(current => current && ({ ...current, role: key }))} style={s.filterOption}>
            <View style={[s.radio, filterDraft.role === key && s.radioOn]}>{filterDraft.role === key ? <View style={s.radioDot} /> : null}</View>
            <View style={s.filterCopy}><T variant="bodyStrong">{label}</T><T variant="note" tone="muted">{help}</T></View>
          </Press>)}
        </View>
        {section === 'active' ? <SettingsSwitchRow label="Čeka Vas" help="Dogovori koji čekaju Vašu potvrdu." last
          value={filterDraft.confirmationOnly} onChange={value => setFilterDraft(current => current && ({ ...current, confirmationOnly: value }))} />
          : <View style={s.filterSection}><T variant="bodyStrong" accessibilityRole="header">Ishod saradnje</T>
            <Segmented options={OUTCOMES} value={filterDraft.outcome} onChange={value => setFilterDraft(current => current && ({ ...current, outcome: value }))} /></View>}
        <Disclosure label="Period" hint={filterDraft.range ? dayLabel(filterDraft.range.from) + (filterDraft.range.to ? ` – ${dayLabel(filterDraft.range.to)}` : '') : 'Bilo kada'}
          expanded={periodOpen} onToggle={setPeriodOpen} divider>
          <T variant="note" tone="muted">Dogovori čiji dogovoreni početak pripada izabranom periodu.</T>
          <DateRangeGrid today={todayDay} now={new Date(now)} allowPast from={filterDraft.range?.from ?? null} to={filterDraft.range?.to ?? null}
            onDay={day => setFilterDraft(current => current && ({ ...current, range: !current.range || current.range.to || day < current.range.from
              ? { from: day, to: null } : { from: current.range.from, to: day } }))} />
          <T variant="note" tone="muted">{filterDraft.range && !filterDraft.range.to ? 'Za jedan dan primenite izbor. Za period izaberite još jedan dan.' : 'Izaberite početak i kraj perioda.'}</T>
          {filterDraft.range ? <V2Action tone="neutral" kind="quiet" label="Obrišite datume"
            onPress={() => setFilterDraft(current => current && ({ ...current, range: null }))} /> : null}
        </Disclosure>
      </View>}
    </ProductSheet> : null}
    {props.refreshError && !loading && !error ? <View style={s.refreshNotice} accessibilityLiveRegion="polite">
      <Surface kind="note" tone="warn">
        <T variant="note">Nismo uspeli da osvežimo Dogovore. Prikazano je poslednje učitano stanje.</T>
        <Press accessibilityRole="button" accessibilityLabel="Ponovo osvežite Dogovore"
          onPress={props.onRefresh} style={s.refreshAction}>
          <Glyph name="refresh" size={20} tone="green" />
          <T variant="note" tone="green">Pokušajte ponovo</T>
        </Press>
      </Surface>
    </View> : null}
    <FlatList<ListRow> key={`${section}:${query}`} data={loading || error ? [] : rows} keyExtractor={keyOf} refreshing={pull.refreshing}
      contentOffset={{ x: 0, y: offsets.read(section, query) }}
      onScroll={event => { offsets.write(section, query, Math.max(0, event.nativeEvent.contentOffset.y)); }} scrollEventThrottle={32}
      onRefresh={pull.onRefresh} keyboardShouldPersistTaps="handled" keyboardDismissMode="on-drag" showsVerticalScrollIndicator={false} contentContainerStyle={s.list} ListEmptyComponent={empty}
      onEndReached={() => { if (freshRead && !props.refreshing && props.pagination?.hasMore && !props.pagination.loadingMore && !props.pagination.moreError) props.pagination.onMore(); }}
      onEndReachedThreshold={0.4}
      ListFooterComponent={settledRead ? <View>
        {props.pagination?.hasMore ? <View style={s.more}>
          {props.pagination.moreError ? <T variant="note" tone="muted" accessibilityLiveRegion="polite">Nismo učitali naredne saradnje. Prethodno učitane su sačuvane.</T> : null}
          {counts ? <T variant="meta" tone="muted">Učitano {props.pagination.loadedGroups} od {counts.matching} zadataka.</T> : null}
          <Press accessibilityRole="button" accessibilityLabel={props.pagination.moreError ? 'Pokušajte ponovo da učitate saradnje' : 'Učitajte još saradnji'}
            accessibilityState={{ disabled: !!props.pagination.loadingMore || !!props.refreshing || stale, busy: props.pagination.loadingMore }}
            disabled={!!props.pagination.loadingMore || !!props.refreshing || stale} onPress={props.pagination.onMore} style={s.moreAction}>
            <T variant="note" tone="green">{props.pagination.loadingMore ? 'Učitavamo još saradnji…' : props.pagination.moreError ? 'Pokušajte ponovo' : 'Učitajte još saradnji'}</T>
          </Press>
        </View> : null}
        {section === 'active' && items.length === 0 ? <Press accessibilityRole="button" accessibilityLabel="Prethodne saradnje"
          onPress={() => { props.onSection('history'); props.onConfirmationOnly(false); }} style={s.historyLink}>
          <T variant="body" style={s.attentionText}>Prethodne saradnje</T><Glyph name="caret-right" size={20} />
        </Press> : null}
      </View> : undefined}
      // Six of these cards are more than one phone screen; a modest window fills a fast scroll quickly.
      initialNumToRender={6} maxToRenderPerBatch={6} windowSize={7} removeClippedSubviews={CLIP_OFFSCREEN}
      ItemSeparatorComponent={Separator} renderItem={renderItem} />
  </SafeAreaView>;
}
const s = StyleSheet.create({
  screen: { flex: 1, backgroundColor: sys.color.ground },
  // Local rhythm keeps all controls visible while bringing the first task closer; touch targets retain their full height.
  refreshNotice: { paddingHorizontal: layout.gutter, paddingTop: sys.space.sm },
  refreshAction: { minHeight: layout.touch, alignSelf: 'flex-start', flexDirection: 'row', alignItems: 'center', gap: sys.space.xs },
  historyLink: { minHeight: layout.touch, marginTop: layout.group, flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  more: { paddingTop: layout.group, gap: sys.space.sm },
  moreAction: { minHeight: layout.touch, justifyContent: 'center', alignItems: 'center' },
  attentionText: { flex: 1, color: sys.color.ink, fontWeight: '600' },
  list: { paddingHorizontal: layout.gutter, paddingTop: sys.space.sm, paddingBottom: layout.zone, flexGrow: 1 },
  empty: { flex: 1 },
  separator: { height: layout.group },
  headingSeparator: { height: sys.space.sm },
  topBar: { flexDirection: 'row', alignItems: 'center', gap: sys.space.xs, paddingHorizontal: sys.space.sm, paddingTop: sys.space.xs },
  filterBar: { flexDirection: 'row', alignItems: 'center', paddingRight: sys.space.sm },
  searchGrow: { flex: 1, minWidth: 0 },
  searchNote: { paddingHorizontal: layout.gutter },
  filterSections: { gap: sys.space.lg },
  filterSection: { gap: sys.space.sm },
  filterOption: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, minHeight: 64, paddingVertical: sys.space.sm },
  filterCopy: { flex: 1, minWidth: 0, gap: sys.space.xs },
  radio: { width: 22, height: 22, borderRadius: 11, borderWidth: 1.5, borderColor: sys.color.lineStrong, alignItems: 'center', justifyContent: 'center' },
  radioOn: { borderColor: sys.color.green },
  radioDot: { width: 12, height: 12, borderRadius: 6, backgroundColor: sys.color.green },
  sheetActions: { flexDirection: 'row', flexWrap: 'wrap', gap: sys.space.sm },
  sheetAction: { flexGrow: 1, flexBasis: 130, minWidth: 0 },
});
