import { useSyncRef } from '../../../hooks/useSyncRef';
import { discoveryWorkMode } from '../../../data/discoveryWorkMode';
import type { CoarsePosition } from '../../../contracts/location';
import type { ConfirmedMapPlace } from '../../../data/confirmedDiscoveryMapPlace';
import { createProductionLocationResolver } from '../../../data/productionLocationResolver';
import { useEffect, useMemo, useRef, useState, type ReactNode, type RefObject } from 'react';
import { discoveryV1Opportunity } from '../../../data/discoveryV1MarketplaceAdapter';
import { Keyboard, Linking, Platform, ScrollView, StyleSheet, TextInput, View, useWindowDimensions, type TextInputInstance, type ViewInstance } from 'react-native';
import { atLeast, dateRange, placeKey, remoteDiscoveryScope, serbianToday,
  type DateRange, type MarketplaceItem, type MarketplaceView, type PublicBounds, type WhenFilter, type WhereFilter } from '../../../data/marketplaceView';
import { discoveryV1SearchPreviewKey, type DiscoveryV1SearchSnapshot, type SearchPreviewView } from '../../../data/discoveryV1SearchOwner';
import { Press } from '../../Press';
import { T } from '../../Text';
import { TurningCaret } from '../../system/Disclosure';
import { Glyph } from '../../system/Glyph';
import { FlowFooter } from '../../system/FlowFooter';
import { ChromeIconButton } from '../../system/ScreenChrome';
import { layout } from '../../system/layout';
import { zadataka } from '../../system/plural';
import { useTextScale } from '../../system/textScale';
import { brandAction, sys } from '../../system/tokens';
import { V2Action } from '../V2Action';
import { displayedPinPosition } from '../../location/ResolvedPinMap.types';
import { DateRangeGrid } from './DateRangeGrid';
import { CLEAR, FILTER_WHEN, SEARCH_WORDS, WHEN, quoted, said, undatedWords, whenWords } from './discoveryWords';
import { PLACE_WORDS, PlacePicker } from './PlacePicker';
import type { PlaceRow } from './popularCities';
import type { RecentSearch } from './recentSearches';
import { searchBackdropKind, useReducedTransparency } from './SearchBackdrop';
import { Choice, GroupTitle, PlaceRow as Row, SearchField } from './SearchParts';
import { SearchSheet } from './SearchSheet';

/**
 * The panel is TWO things (the owner's phone of 8 Oct 2026: "filteri odvojeni od pretrage"; the approved plan, U4 and U5): the SEARCH, which is a word and a place
 * and fills the whole screen (a field for the words, the places with how many tasks each, and what was searched before), and the FILTERS, which are conditions
 * and open in a centred dialog (place, work mode, price and time). The map opens filters; search is available from inside them. `mode` says
 * which. Both are one draft over the whole view, so what the other leaves is kept as it is. In the search a choice of a place (or of a search made before) is
 * the end of it: it is applied and the screen is the list again, with what was found. In the filters the choices are a draft, and the one green action applies it
 * and says how many tasks the list will then show.
 */
export type PanelMode = 'search' | 'filters';
export type { ConfirmedMapPlace } from '../../../data/confirmedDiscoveryMapPlace';

/** Everything the search panel chooses, as a draft: in the filters nothing reaches the list before "Prikažite N zadataka". */
export type SearchDraft = { query: string; place: string | null; area: PublicBounds | null;
  /** One public point the list is narrowed to (a place's "Prikažite sve u listi"); any other "Gde" choice replaces it. */
  pinPlace: string | null;
  when: WhenFilter; dates: DateRange | null; where: WhereFilter; places: number; price: MarketplaceView['price'];
  /** P6 only. With "Oba", offers remain visible and this applies to fixed prices. */
  minBudgetRsd?: number | null };
export const NO_SEARCH: SearchDraft = { query: '', place: null, area: null, pinPlace: null, when: 'any', dates: null, where: 'any', places: 1, price: 'all' };
export const draftOf = (view: MarketplaceView): SearchDraft => remoteDiscoveryScope({ query: view.query, place: view.place ?? null, area: view.area,
  pinPlace: view.pinPlace ?? null, when: view.when ?? 'any', dates: dateRange(view.dates), where: view.where ?? 'any', places: atLeast(view.places),
  price: view.price, ...(view.minBudgetRsd != null ? { minBudgetRsd: view.minBudgetRsd } : {}) });
/** What the server is asked about: the draft and, apart from it, the city whose parts are asked for (the letters of its name). */
export type SearchPreviewDraft = SearchDraft & { placeSearch?: string };
export type DiscoveryV1SearchPanelSeam = {
  snapshot: DiscoveryV1SearchSnapshot;
  onDraft: (draft: SearchPreviewDraft, mapArea: PublicBounds | null) => void;
  onNextPlaces: () => void;
};

/** "Gde" at its "everything": no place, no map area, no single point. The words searched are another choice and stay. */
const ANYWHERE = { place: null, area: null, pinPlace: null } as const satisfies Partial<SearchDraft>;
const WORK_MODE_OPTIONS: readonly (readonly [WhereFilter, string])[] = [['onsite', 'Na lokaciji'], ['remote', 'Na daljinu'], ['any', 'Oba']];
const PRICE_OPTIONS: readonly (readonly [MarketplaceView['price'], string])[] = [['all', 'Sve cene i ponude'], ['MY_PRICE', 'Samo sa navedenom cenom'], ['OFFERS', 'Samo ponude']];

/**
 * The search reached through Zadaci filters: the whole screen, the field "Šta tražiš" at the top with the keyboard up, and
 * under it "Gde": every task, the work done remotely, the cities the tasks are in with their counts (the server's city list; the places the tasks name when it is not
 * there) and the biggest cities of Serbia (see `PlacePicker`), then what was searched before. A place chosen from the rows applies at once together with the words
 * typed; the keyboard's search key and the green action apply the words (and the place chosen before). Nothing here filters: the conditions are the filters' own.
 *
 * The filters (U5) are a centred dialog: location, work mode, price and time, with their choices and
 * at the foot the quiet "Obrišite" and the one green action, which says how many tasks the list will show (a polite live region, so the new number is heard). While the
 * list is not known yet nothing is counted: the action says the list is being read, or that it could not be, and cannot be pressed; while only what is mine is still
 * read it applies the draft without a number. × or Back leaves the list exactly as it was.
 */
export function DiscoverySearchPanel({ view, now, mapArea, blurTarget, mode, reduced, p6Search, recent = [],
  placeScopeKey = 'discovery', placeResolver, appliedMapPlace, onCenterPlace, onOpenSearch, onApply, onClose, onOpenTask }: {
  view: MarketplaceView; now: Date;
  /** The map's visible area when the camera has settled somewhere, for the counts of the search; null when unknown. */
  mapArea: PublicBounds | null;
  /** The underlying Discovery scene, never the search cards themselves. Android needs the explicit native target. */
  blurTarget?: RefObject<ViewInstance | null>;
  mode: PanelMode;
  reduced: boolean;
  /** Server-owned count/facet preview. A stale preview never falls back to the bounded loaded PAGE. */
  p6Search: DiscoveryV1SearchPanelSeam;
  /** What this person searched before, newest first (the search only). */
  recent?: readonly RecentSearch[];
  onApply: (draft: SearchDraft, options?: { clearMapPlace?: boolean }) => void; onClose: () => void;
  onOpenTask?: (item: MarketplaceItem) => void;
  /** Confirmed coarse map camera target; never treated as an unverified task-locality filter. */
  onCenterPlace?: (place: ConfirmedMapPlace) => void;
  appliedMapPlace?: ConfirmedMapPlace | null;
  onOpenSearch?: () => void;
  placeScopeKey?: string;
  placeResolver?: Pick<ReturnType<typeof createProductionLocationResolver>, 'search' | 'cancel'>;
}) {
  const normalize = (value: SearchDraft): SearchDraft => remoteDiscoveryScope(discoveryWorkMode(value));
  const [draft, setDraft] = useState<SearchDraft>(() => normalize(draftOf(discoveryWorkMode(view))));
  // Kept as entered so an invalid number can be explained before it is sent to P6.
  const [minText, setMinText] = useState(() => view.minBudgetRsd == null ? '' : String(view.minBudgetRsd));
  const [datesOpen, setDatesOpen] = useState(false);
  /** The one open filter row (V30); none at first, so the sheet opens as a short summary. */
  const [openRow, setOpenRow] = useState<FilterKey | null>(null);
  /** The first tap of a range: where it starts, until its end is tapped (the draft already holds that one day). */
  const [rangeStart, setRangeStart] = useState<string | null>(null);
  /** The city whose parts the rows show (the row that "leads to" its parts); '' for the cities. It is not part of the draft: it filters no task. */
  const [within, setWithin] = useState('');
  const [typing, setTyping] = useState(false);
  // Choosing a place consumes only this visit's new input. An already applied task query remains intentional.
  const [committedQuery, setCommittedQuery] = useState(view.query);
  const [locationQuery, setLocationQuery] = useState(appliedMapPlace?.label ?? '');
  // A typed label is not a confirmed map target, even if it happens to equal the
  // label saved before this visit. Only a fresh resolver choice can confirm an edit.
  const [locationEdited, setLocationEdited] = useState(false);
  const [placeLookup, setPlaceLookup] = useState<{ status: 'idle' | 'loading' | 'error' | 'blocked' | 'empty' | 'ready';
    candidates?: readonly { label: string; position: CoarsePosition }[] }>({ status: 'idle' });
  const [selectedCenter, setSelectedCenter] = useState<ConfirmedMapPlace | null>(null);
  const [productionPlaceResolver] = useState(() => createProductionLocationResolver());
  const resolver = placeResolver ?? productionPlaceResolver;
  const locationEpoch = useRef(0);
  useEffect(() => () => { locationEpoch.current++; resolver.cancel(); }, [resolver]);
  const placeSearch = within || (typing ? draft.query : '');
  const [closing, setClosing] = useState(false);
  const large = useTextScale() >= 1.3;
  const { width } = useWindowDimensions();
  const stackedActions = large || width < 360;
  const reducedTransparency = useReducedTransparency();
  const backdrop = searchBackdropKind({ os: Platform.OS, version: Platform.Version, hasTarget: !!blurTarget, reducedTransparency });
  const viewOf = (value: SearchDraft): MarketplaceView => ({ ...view, ...value });
  const minPriceVisible = draft.price !== 'OFFERS';
  const minPriceInvalid = minPriceVisible && minText.trim() !== ''
    && (!/^[0-9]+$/.test(minText.trim()) || Number(minText.trim()) < 1 || Number(minText.trim()) > 2_147_483_647);
  const clearingMapPlace = mode === 'filters' && !!appliedMapPlace && !locationQuery.trim() && draft.where !== 'remote';
  const previewDraft = useMemo(() => clearingMapPlace ? { ...draft, area: null, pinPlace: null } : draft,
    [clearingMapPlace, draft]);
  const serverKey = discoveryV1SearchPreviewKey({ ...viewOf(previewDraft), placeSearch } as SearchPreviewView, mapArea);
  const serverCurrent = p6Search.snapshot.active && p6Search.snapshot.key === serverKey;
  const hasCount = p6Search.snapshot.count !== null && Number.isSafeInteger(p6Search.snapshot.count) && p6Search.snapshot.count >= 0;
  const effectiveReadiness = !serverCurrent || p6Search.snapshot.status === 'loading' || p6Search.snapshot.status === 'idle' ? 'loading'
    : p6Search.snapshot.status === 'error' || !hasCount ? 'error' : 'ready';
  const counted = effectiveReadiness === 'ready';
  const count = serverCurrent ? p6Search.snapshot.count ?? 0 : 0;
  const undated = serverCurrent ? p6Search.snapshot.undated ?? 0 : 0;
  // P6 availability is whole-collection authority. While its preview is changing, keep the control visible rather
  // than infer absence from a bounded page; a selected old value also remains removable.
  // The route hands a fresh clone of its view with every snapshot, so `mapArea` is a new array each time: keyed by identity this effect asked for
  // a preview after every preview (a request loop while the panel was open). It follows the area's value.
  const mapAreaKey = mapArea ? mapArea.join(',') : '';
  useEffect(() => { p6Search.onDraft({ ...previewDraft, placeSearch }, mapArea); }, [p6Search.onDraft, previewDraft, placeSearch, mapAreaKey]); // eslint-disable-line react-hooks/exhaustive-deps
  const today = serbianToday(now);
  const edit = (patch: Partial<SearchDraft>) => setDraft(current => normalize({ ...current, ...patch }));

  // Once the panel has begun to leave, nothing in it is acted on again: a second "Prikažite" or × during the exit
  // must not apply the draft twice or close twice.
  // Read only by handlers and effects: a ref (a mutated state object hid this from the compiler, WI-40).
  const leaving = useRef(false);
  const chosenTask = useRef<{ item: MarketplaceItem; key: string } | null>(null);
  const alive = useRef(true);
  const searchInput = useRef<TextInputInstance | null>(null), shownOnce = useRef(false);
  const focusFrame = useRef<number | null>(null);
  const focusGeneration = useRef(0);
  const cancelSearchFocus = () => {
    focusGeneration.current += 1;
    if (focusFrame.current !== null) cancelAnimationFrame(focusFrame.current);
    focusFrame.current = null;
  };
  // onShow can still precede Android's window/input connection hand-off. Wait for
  // the modal's next painted frame; focusing immediately can leave only a cursor.
  const focusSearch = () => {
    if (!alive.current || leaving.current || shownOnce.current || mode !== 'search') return;
    shownOnce.current = true;
    const generation = ++focusGeneration.current;
    focusFrame.current = requestAnimationFrame(() => {
      focusFrame.current = null;
      if (!alive.current || leaving.current || generation !== focusGeneration.current) return;
      focusFrame.current = requestAnimationFrame(() => {
        focusFrame.current = null;
        if (alive.current && !leaving.current && generation === focusGeneration.current) searchInput.current?.focus();
      });
    });
  };
  useEffect(() => { alive.current = true; return () => {
    alive.current = false; chosenTask.current = null; cancelSearchFocus();
  }; }, []);
  const taskState = useRef({ serverKey, serverCurrent, p6Search, onOpenTask });
  useSyncRef(taskState, { serverKey, serverCurrent, p6Search, onOpenTask });
  const closed = () => {
    if (!alive.current) return;
    const selected = chosenTask.current; chosenTask.current = null;
    const latest = taskState.current;
    const stillListed = selected && latest.serverKey === selected.key && latest.serverCurrent
      && latest.p6Search.snapshot.status === 'ready'
      && latest.p6Search.snapshot.tasks?.some(item => item.id === selected.item.id
        && item.revision === (selected.item as MarketplaceItem & { revision?: number }).revision);
    onClose();
    if (selected && stillListed) latest.onOpenTask?.(selected.item);
  };
  const beginClose = () => {
    if (leaving.current) return;
    leaving.current = true;
    cancelSearchFocus();
    Keyboard.dismiss();
    if (reduced) closed(); else setClosing(true);
  };
  const onCloseButton = () => { if (!leaving.current) beginClose(); };
  const requestClose = () => {
    if (leaving.current) return;
    cancelSearchFocus();
    // Android Modal owns Back: first leave the keyboard, keeping this same draft and field mounted.
    if (Platform.OS === 'android' && Keyboard.isVisible()) { Keyboard.dismiss(); return; }
    beginClose();
  };
  const applyDraft = (next: SearchDraft) => {
    if (leaving.current) return;
    const clearMapPlace = mode === 'filters' && !!appliedMapPlace && (!locationQuery.trim() || next.where === 'remote');
    onApply(clearMapPlace && !locationQuery.trim() ? { ...next, area: null, pinPlace: null } : next, { clearMapPlace });
    if (mode === 'filters' && next.where !== 'remote' && selectedCenter) onCenterPlace?.(selectedCenter);
    beginClose();
  };
  const apply = () => applyDraft(draft);
  /** A choice in the search that is the end of it: the draft with the choice is applied, and the screen is the list again. */
  const choose = (patch: Partial<SearchDraft>) => {
    const next = normalize({ ...draft, ...patch });
    setDraft(next); applyDraft(next);
  };
  // Each half takes away only its own: the search (the words and the place, and the work done remotely, which the search offers too) or the filters (the days, the work mode, the amount).
  const clearAll = () => {
    if (mode === 'search') {
      setDraft(current => ({ ...current, query: NO_SEARCH.query, place: NO_SEARCH.place, area: NO_SEARCH.area, pinPlace: NO_SEARCH.pinPlace,
        where: current.where }));
      setWithin('');
      setTyping(false); setCommittedQuery('');
    } else {
      setDraft(current => ({ ...current, ...ANYWHERE, when: NO_SEARCH.when, dates: NO_SEARCH.dates,
        where: NO_SEARCH.where, places: NO_SEARCH.places, price: NO_SEARCH.price,
        ...(current.minBudgetRsd !== undefined ? { minBudgetRsd: null } : {}) }));
      setRangeStart(null);
      setMinText('');
      locationEpoch.current++; resolver.cancel(); setLocationQuery(''); setLocationEdited(false);
      setSelectedCenter(null); setPlaceLookup({ status: 'idle' });
    }
  };
  const lookUpPlace = async () => {
    const text = locationQuery.trim();
    if (!text || placeLookup.status === 'loading') return;
    const epoch = ++locationEpoch.current;
    resolver.cancel(); setSelectedCenter(null); setPlaceLookup({ status: 'loading' });
    let result: Awaited<ReturnType<typeof resolver.search>>;
    try { result = await resolver.search({ text, countryCode: 'RS', scopeKey: placeScopeKey }); }
    catch { if (epoch === locationEpoch.current) setPlaceLookup({ status: 'error' }); return; }
    if (epoch !== locationEpoch.current) return;
    if (result.status !== 'PROPOSALS') {
      setPlaceLookup({ status: result.status === 'PROVIDER_ACTIVATION_BLOCKED' ? 'blocked' : 'error' }); return;
    }
    const candidates = result.candidates.flatMap(candidate => {
      const position = displayedPinPosition(candidate.position, true);
      return candidate.countryCode === 'RS' && position ? [{ label: candidate.label, position }] : [];
    });
    setPlaceLookup(candidates.length ? { status: 'ready', candidates } : { status: 'empty' });
  };

  // The one green action. What it can say depends on authoritative membership count; a stale P6 preview never falls
  // back to the number of rows already loaded.
  const centering = mode === 'filters' && !!selectedCenter && draft.where !== 'remote';
  const unconfirmedPlace = mode === 'filters' && draft.where !== 'remote' && !!locationQuery.trim()
    && !selectedCenter && (locationEdited || locationQuery.trim() !== (appliedMapPlace?.label ?? ''));
  const show = minPriceInvalid ? { label: 'Proverite najmanju cenu', disabled: true }
    : unconfirmedPlace ? { label: 'Izaberite potvrđeno mesto', disabled: true }
    : centering ? { label: 'Prikažite oblast na mapi', disabled: false }
    : effectiveReadiness === 'loading' ? { label: 'Učitavamo zadatke…', disabled: true }
    : effectiveReadiness === 'error' ? { label: 'Zadaci nisu učitani', disabled: true }
      : { label: `Prikažite ${zadataka(count)}`, disabled: false };
  const emptyReason = minPriceInvalid ? 'Unesite ceo iznos od 1 do 2.147.483.647 RSD.'
    : unconfirmedPlace ? 'Pronađite mesto i izaberite predlog, ili obrišite unos.'
    : !centering && counted && count === 0 ? 'Nema zadataka za ovaj izbor. Možete ga primeniti ili izmeniti filtere.' : null;
  const retryPreview = !minPriceInvalid && !unconfirmedPlace && !centering && effectiveReadiness === 'error'
    ? () => p6Search.onDraft({ ...previewDraft, placeSearch }, mapArea) : undefined;
  // The foot every flow has (UI/UX pass 2026-10-08): the quiet "Obrišite" beside the one green action, which says how many tasks the list will show;
  // when it cannot be pressed the reason stands in a line above it. At a large text size or a narrow window the two stand one under the other.
  const footer = <FlowFooter testID="search-footer" reason={retryPreview ? 'Zadaci nisu učitani. Vaši izbori su sačuvani.' : emptyReason ?? undefined}>
    <View testID="search-actions" style={[s.actions, stackedActions && s.actionsStacked]}>
      <V2Action label={CLEAR} kind="quiet" tone="neutral" compact style={s.reset} onPress={clearAll} />
      <View testID="search-show" accessibilityLiveRegion="polite" style={[s.grow, stackedActions && s.showStacked]}>
        <V2Action label={retryPreview ? 'Pokušajte ponovo' : show.label} disabled={!retryPreview && show.disabled} onPress={retryPreview ?? apply} style={brandAction} />
      </View>
    </View>
  </FlowFooter>;

  if (mode === 'search') {
    // PLACES rows/counts come from the server and never from the bounded PAGE slice.
    // A remote-only search has no physical places; the picker leads back to on-site work.
    const known = (value: number | null) => counted ? value : null;
    const placesRead = serverCurrent;
    const rows: PlaceRow[] = (serverCurrent ? p6Search.snapshot.places.map(place => ({ text: place.text, count: place.count })) : [])
      .map(place => ({ text: place.text, count: known(place.count) }));
    // The parts of the city drilled into ("Liman, Novi Sad"): the server's AREA rows, apart from the city rows above, with the same honesty about counts.
    const partRows: PlaceRow[] = serverCurrent ? p6Search.snapshot.parts.map(place => ({ text: place.text, count: known(place.count) })) : [];
    // A place that is chosen stays in the list and can be taken away, even if a fresh read leaves it no tasks.
    if (draft.place && placesRead && !rows.some(place => placeKey(place.text) === placeKey(draft.place!)) && !partRows.some(place => placeKey(place.text) === placeKey(draft.place!))) {
      rows.push({ text: draft.place, count: null });
    }
    // The P6 "on location" row must not claim the both-modes facet total as its own.
    const everywhere = serverCurrent && draft.where === 'onsite' ? known(p6Search.snapshot.everywhere) : null;
    const remoteCount = null;
    const facetDown = serverCurrent && p6Search.snapshot.facetError;
    const placesComplete = counted && placesRead && !facetDown && !p6Search.snapshot.placeHasMore;
    // Choosing a place leaves the work done remotely (which has no place): a place and "Na daljinu" are not one search.
    const place = (text: string) => choose({ ...ANYWHERE, place: text, query: typing ? committedQuery : draft.query,
      where: draft.where === 'remote' ? 'onsite' : draft.where });
    const tasks = draft.query.trim() && counted && serverCurrent ? p6Search.snapshot.tasks ?? [] : [];
    const header = <View style={s.searchHeader}>
      <ChromeIconButton glyph="back" label="Zatvorite pretragu" hint="Lista ostaje kakva je bila." quiet onPress={onCloseButton} />
      <View style={s.grow}>
        <SearchField testID="search-what-field" inputRef={searchInput} value={draft.query} onChangeText={query => {
          setTyping(true); setWithin(''); if (!query) setCommittedQuery(''); edit({ query });
        }} label={SEARCH_WORDS.what}
          placeholder={SEARCH_WORDS.whatPlaceholder} clearLabel="Obrišite reč" returnKeyType="search" onSubmit={() => { if (!show.disabled) apply(); }} />
      </View>
    </View>;
    return <SearchSheet key="search" reduced={reduced} backdrop={backdrop} blurTarget={blurTarget} closing={closing} screen header={header} onShown={focusSearch}
      title={SEARCH_WORDS.searchTitle} closeLabel="Zatvorite pretragu" closeHint="Lista ostaje kakva je bila."
      footer={footer} onCloseButton={onCloseButton} onRequestClose={requestClose} onClosed={closed}>
      <ScrollView style={s.scroll} keyboardShouldPersistTaps="handled" contentContainerStyle={s.sections}>
        {onOpenTask && tasks.length ? <View testID="search-task-suggestions" style={s.recent}>
          <T variant="bodyStrong" accessibilityRole="header">Zadaci</T>
          {tasks.map(item => <Row key={item.id} art="tasks" text={item.title} note={[item.approximateArea, item.approximateCity].filter(Boolean).join(', ')}
            label={`Otvorite zadatak: ${item.title}${item.approximateCity ? `, ${item.approximateCity}` : ''}`} role="button" onPress={() => {
              const latest = taskState.current;
              if (!alive.current || leaving.current || !latest.serverCurrent || latest.serverKey !== serverKey
                || latest.p6Search.snapshot.status !== 'ready'
                || !latest.p6Search.snapshot.tasks?.some(current => current.id === item.id && current.revision === item.revision)) return;
              chosenTask.current = { item: discoveryV1Opportunity(item), key: serverKey }; beginClose();
            }} />)}
        </View> : null}
        <T variant="bodyStrong" accessibilityRole="header" style={s.groupName}>Mesta</T>
        <PlacePicker within={placeSearch} onWithin={city => { setWithin(city); if (!city && typing) { edit({ query: committedQuery }); setTyping(false); } }}
          anywhere={{ label: 'Svi zadaci na lokaciji',
            checked: !draft.place && !draft.area && !draft.pinPlace && draft.where === 'onsite',
            count: everywhere, onPress: () => choose({ ...ANYWHERE, where: 'onsite' }) }}
          remote={{ available: true, checked: draft.where === 'remote', count: remoteCount, onPress: () => choose({ where: 'remote' }) }}
          remoteNote={draft.where === 'remote' ? SEARCH_WORDS.remoteNote : null}
          places={rows} parts={partRows} cities serverFiltered chosenPlace={draft.place} ready={counted && placesRead}
          complete={placesComplete}
          more={serverCurrent && p6Search.snapshot.placeHasMore
            ? { label: p6Search.snapshot.placePaging ? 'Učitavamo još mesta…' : 'Prikažite još mesta', busy: p6Search.snapshot.placePaging, onPress: p6Search.onNextPlaces } : null}
          note={facetDown ? PLACE_WORDS.facetDown : null} onPlace={place} />
        {recent.length ? <View testID="search-recent" style={s.recent}>
          <GroupTitle>{SEARCH_WORDS.recent}</GroupTitle>
          {recent.map(entry => {
            const words = [entry.query ? quoted(entry.query) : null, entry.place].filter((part): part is string => !!part).join(' · ');
            return <Row key={`${entry.query}|${entry.place ?? ''}`} art="clock" text={words} label={`${SEARCH_WORDS.recent}: ${words}`} role="button"
              onPress={() => choose({ query: entry.query, place: entry.place, area: null, pinPlace: null,
                where: draft.where === 'remote' && entry.place ? 'onsite' : draft.where })} />;
          })}
        </View> : null}
      </ScrollView>
    </SearchSheet>;
  }

  // The filters. A day the filters do not offer but the list was narrowed to (the week, the next seven days) is still a choice here, so it can be seen and taken away.
  const extraWhen = draft.when !== 'any' && !draft.dates && !FILTER_WHEN.some(([key]) => key === draft.when) ? [[draft.when, said(WHEN, draft.when)] as const] : [];
  const whenOptions = [...FILTER_WHEN, ...extraWhen];
  const whenValue = draft.dates || draft.when === 'any' ? null : draft.when;
  const toggleDates = () => { Keyboard.dismiss(); setRangeStart(null); setDatesOpen(current => !current); };
  const tapDay = (day: string) => {
    if (day < today) return;
    // The first tap is a whole choice already: that one day, applied as it is if nothing more is tapped. A day before it
    // starts again; the second tap, on it or after it, ends the range.
    if (rangeStart === null || day < rangeStart) { setRangeStart(day); edit({ dates: { from: day, to: day }, when: 'any' }); return; }
    setRangeStart(null);
    edit({ dates: { from: rangeStart, to: day }, when: 'any' });
  };
  // V30 (17.12.2026): one quiet list of rows. Each row names a filter and shows what is chosen; a tap opens its choices
  // under it. Only one row is open at a time, so the sheet stays short and the choice is always in view.
  const placeValue = selectedCenter?.label ?? (!locationEdited ? appliedMapPlace?.label : null) ?? 'Sva mesta';
  const priceValue = draft.price === 'all' ? (draft.minBudgetRsd ? `Od ${draft.minBudgetRsd.toLocaleString('sr-RS')} RSD i ponude` : 'Sve cene i ponude')
    : draft.price === 'OFFERS' ? 'Samo ponude'
      : draft.minBudgetRsd ? `Od ${draft.minBudgetRsd.toLocaleString('sr-RS')} RSD` : 'Sa navedenom cenom';
  const whenValue2 = draft.dates || draft.when !== 'any' ? whenWords(draft, now) : 'Bilo kada';
  const modeSummary = draft.where === 'remote' ? 'Na daljinu' : draft.where === 'any' ? 'Na lokaciji i na daljinu' : 'Na lokaciji';
  const row = (key: FilterKey, title: string, value: string, children: ReactNode) =>
    <FilterRow key={key} id={key} title={title} value={value} open={openRow === key}
      onToggle={() => { Keyboard.dismiss(); setOpenRow(current => current === key ? null : key); }}>{children}</FilterRow>;
  return <SearchSheet key="filters" reduced={reduced} backdrop={backdrop} blurTarget={blurTarget} closing={closing} ratio={FILTERS_RATIO}
    title={SEARCH_WORDS.filtersTitle} closeLabel="Zatvorite filtere" closeHint="Lista ostaje kakva je bila."
    footer={footer} onCloseButton={onCloseButton} onRequestClose={requestClose} onClosed={onClose}>
    <ScrollView style={s.scroll} keyboardShouldPersistTaps="handled" contentContainerStyle={s.sections}>
      <T variant="note" tone="muted">{modeSummary}</T>
      {onOpenSearch ? <View style={s.whatBlock}>
        <T variant="bodyStrong">Šta tražite?</T>
        <Press testID="filters-keyword-search" accessibilityRole="button" accessibilityLabel="Šta tražite?"
          accessibilityValue={{ text: view.query.trim() ? quoted(view.query) : 'Naziv ili opis zadatka' }}
          onPress={() => { Keyboard.dismiss(); onOpenSearch(); }} scaleTo={sys.motion.scale.row} style={s.whatField}>
          <Glyph name="search" size={20} />
          <T variant="copy" tone={view.query.trim() ? undefined : 'muted'} numberOfLines={1} style={s.grow}>
            {view.query.trim() ? view.query.trim() : 'Naziv ili opis zadatka'}</T>
        </Press>
      </View> : null}
      <View style={s.rows}>
      {draft.where !== 'remote' ? row('place', 'Mesto', placeValue, <>
        <View style={s.placeField}>
          <TextInput testID="filters-place-input" accessibilityLabel="Grad ili mesto" value={locationQuery} placeholder="Grad, naselje ili mesto"
            placeholderTextColor={sys.color.muted}
            autoCapitalize="words" autoCorrect={false} returnKeyType="search" onSubmitEditing={() => { void lookUpPlace(); }}
            onChangeText={text => { locationEpoch.current++; resolver.cancel(); setLocationQuery(text); setLocationEdited(true);
              setSelectedCenter(null); setPlaceLookup({ status: 'idle' }); }}
            style={s.placeInput} />
          <Press accessibilityRole="button" accessibilityLabel={placeLookup.status === 'loading' ? 'Tražimo mesto' : 'Pronađite mesto'}
            disabled={!locationQuery.trim() || placeLookup.status === 'loading'} onPress={() => { void lookUpPlace(); }}
            scaleTo={sys.motion.scale.button} style={[s.placeGo, (!locationQuery.trim() || placeLookup.status === 'loading') && s.placeGoOff]}>
            <Glyph name="search" size={20} tone="onGreen" />
          </Press>
        </View>
        {placeLookup.status === 'blocked' ? <T variant="note" accessibilityRole="alert">Pretraga mesta trenutno nije aktivirana.</T> : null}
        {placeLookup.status === 'error' ? <T variant="note" accessibilityRole="alert">Mesto nije učitano. Pokušajte ponovo.</T> : null}
        {placeLookup.status === 'empty' ? <T variant="note" accessibilityLiveRegion="polite">Nismo pronašli to mesto. Probajte grad ili naselje.</T> : null}
        {placeLookup.candidates?.length ? <View accessibilityRole="radiogroup" accessibilityLabel="Predlozi mesta">
          {placeLookup.candidates.map((candidate, index) => <Row key={`${candidate.label}:${index}`} art="pin" text={candidate.label}
            label={candidate.label} role="radio" checked={selectedCenter === candidate}
            onPress={() => { setSelectedCenter(candidate); setLocationQuery(candidate.label); setLocationEdited(false); edit(ANYWHERE); }} />)}
        </View> : null}
        {placeLookup.status === 'ready' ? <T variant="meta" tone="muted" accessibilityRole="link"
          onPress={() => { void Linking.openURL('https://locationiq.com/attribution').catch(() => {}); }}>Pretraga: LocationIQ</T> : null}
      </>) : null}
      {row('where', 'Način rada', said(WORK_MODE_OPTIONS, draft.where), <Choice compact label="Način rada" options={WORK_MODE_OPTIONS} value={draft.where} onChange={where => {
          edit({ where }); if (where === 'remote') {
            // Remote work is independent of the map. If the person returns to
            // onsite in this draft, a cleared field must not claim the old place.
            setSelectedCenter(null); setLocationQuery(''); setLocationEdited(true);
            setPlaceLookup({ status: 'idle' }); locationEpoch.current++; resolver.cancel();
          }
        }} />)}
      {row('when', 'Termin', whenValue2, <>
        {/* A day that is chosen is taken away by tapping it again: there is no "any day" choice among the days. */}
        <Choice compact label="Termin" options={whenOptions} value={whenValue}
          onChange={when => { setRangeStart(null); edit({ when: draft.when === when && !draft.dates ? 'any' : when, dates: null }); }} />
        <Press testID="search-date-toggle" accessibilityRole="button" accessibilityLabel="Datumi"
          accessibilityValue={{ text: draft.dates ? whenWords(draft, now) : 'Izaberite datume' }} accessibilityState={{ expanded: datesOpen }}
          onPress={toggleDates} hitSlop={0} scaleTo={sys.motion.scale.row} style={s.dateToggle}>
          <Glyph name="calendar" size={20} />
          <T variant="copy" style={[s.grow, draft.dates ? s.dateOn : s.ink]}>{draft.dates ? whenWords(draft, now) : 'Izaberite datume'}</T>
          <TurningCaret open={datesOpen} />
        </Press>
        {datesOpen ? <View testID="search-date-editor" style={s.dateEditor}>
          <T variant="note" tone="muted" accessibilityLiveRegion="polite">{rangeStart ? 'Izaberite poslednji dan.' : 'Izaberite prvi i poslednji dan.'}</T>
          <DateRangeGrid today={today} from={rangeStart ?? draft.dates?.from ?? null} to={rangeStart ? null : draft.dates?.to ?? null} now={now} onDay={tapDay} />
          {draft.dates ? <V2Action label="Gotovo" kind="secondary" onPress={() => { setDatesOpen(false); setRangeStart(null); }} /> : null}
        </View> : null}
        {counted && undated ? <T variant="note" tone="muted">{undatedWords(undated)}</T> : null}
      </>)}
      {row('amount', 'Cena', priceValue, <>
        <Choice compact label="Cena" options={PRICE_OPTIONS} value={draft.price} onChange={price => {
          if (price === 'OFFERS') { setMinText(''); edit({ price, ...(draft.minBudgetRsd !== undefined ? { minBudgetRsd: null } : {}) }); }
          else edit({ price });
        }} />
        {minPriceVisible ? <>
          <TextInput testID="filters-min-budget-input" accessibilityLabel="Najmanja navedena cena u dinarima"
            value={minText} placeholder="Najmanje, npr. 3.000 RSD" placeholderTextColor={sys.color.muted} keyboardType="number-pad" maxLength={10}
            onChangeText={text => {
              setMinText(text);
              const trimmed = text.trim(), amount = Number(trimmed);
              edit({ minBudgetRsd: trimmed && /^[0-9]+$/.test(trimmed) && Number.isInteger(amount) && amount >= 1 && amount <= 2_147_483_647
                ? amount : null });
            }} style={s.locationInput} />
          {minPriceInvalid ? <T variant="note" accessibilityRole="alert">Unesite ceo iznos od 1 do 2.147.483.647 RSD.</T> : null}
          <T variant="meta" tone="muted">Važi za ukupnu cenu, cenu po osobi i satnicu po osobi.</T>
        </> : null}
      </>)}
      </View>
    </ScrollView>
  </SearchSheet>;
}

type FilterKey = 'place' | 'where' | 'when' | 'amount';

/** A V30 filter row: the filter's name and what is chosen, a turning caret, and its choices under it while open. */
function FilterRow({ id, title, value, open, onToggle, children }: {
  id: FilterKey; title: string; value: string; open: boolean; onToggle: () => void; children: ReactNode;
}) {
  return <View testID={`filters-${id}`} style={s.filterRow}>
    <Press accessibilityRole="button" accessibilityLabel={title} accessibilityValue={{ text: value }} accessibilityState={{ expanded: open }}
      onPress={onToggle} hitSlop={0} scaleTo={sys.motion.scale.row} style={s.filterHead}>
      <View style={s.grow}>
        <T variant="bodyStrong">{title}</T>
        <T variant="note" tone="muted" numberOfLines={1}>{value}</T>
      </View>
      <TurningCaret open={open} />
    </Press>
    {open ? <View testID={`filters-${id}-body`} style={s.filterBody}>{children}</View> : null}
  </View>;
}

/** The three short filter groups stay visible; only the date calendar needs disclosure. */
const FILTERS_RATIO = 0.78;

const s = StyleSheet.create({
  grow: { flex: 1, minWidth: 0 },
  activeQuery: { gap: sys.space.xs },
  ink: { color: sys.color.ink },
  scroll: { flex: 1 },
  // The groups stand 20 from the edge like every screen; a group is its name and its choices, parted from the next by air, not by a line or a card.
  sections: { paddingHorizontal: layout.gutter, paddingTop: 0, paddingBottom: sys.space.base, gap: sys.space.md },
  groupName: { color: sys.color.ink },
  rows: { borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: sys.color.line },
  filterRow: { borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: sys.color.line },
  filterHead: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, minHeight: 64, paddingVertical: sys.space.sm },
  filterBody: { gap: sys.space.md, paddingBottom: sys.space.base },
  whatBlock: { gap: sys.space.sm },
  whatField: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, minHeight: 52, paddingHorizontal: sys.space.md,
    borderWidth: 1, borderColor: sys.color.lineStrong, borderRadius: sys.radius.control, backgroundColor: sys.color.surface },
  placeField: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  placeInput: { flex: 1, minHeight: sys.touch.min, borderWidth: 1, borderColor: sys.color.lineStrong, borderRadius: sys.radius.control,
    paddingHorizontal: sys.space.md, color: sys.color.ink, backgroundColor: sys.color.surface },
  placeGo: { width: sys.touch.min, height: sys.touch.min, borderRadius: sys.radius.control, alignItems: 'center', justifyContent: 'center',
    backgroundColor: sys.color.green },
  placeGoOff: { opacity: 0.4 },
  recent: { gap: sys.space.xs },
  // The search's first row: the way back and the field, the field as wide as is left.
  searchHeader: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, paddingLeft: sys.space.sm, paddingRight: sys.space.base, paddingTop: sys.space.sm, paddingBottom: sys.space.xs },
  locationInput: { minHeight: sys.touch.min, borderWidth: 1, borderColor: sys.color.lineStrong, borderRadius: sys.radius.control,
    paddingHorizontal: sys.space.md, color: sys.color.ink, backgroundColor: sys.color.surface },
  dateToggle: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm, minHeight: sys.touch.min,
    paddingHorizontal: sys.space.md, paddingVertical: sys.space.sm, backgroundColor: sys.color.wash, borderRadius: sys.radius.control },
  dateOn: { color: sys.color.ink, fontWeight: '600' },
  dateEditor: { gap: sys.space.sm },
  reset: { paddingHorizontal: 0, flexShrink: 1, alignSelf: 'flex-start' },
  actions: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md },
  // At 320 dp / large text, the clear label otherwise takes nearly the whole row and turns the primary label into
  // a column of letters. The primary gets the full width; reset stays a quiet link with a 48 dp touch target.
  actionsStacked: { flexDirection: 'column', alignItems: 'stretch', gap: sys.space.xs },
  showStacked: { flex: 0, width: '100%' },
});
