import { attempt, settle } from '../../lib/settle';
import { useDrawFence } from '../../hooks/useDrawFence';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useFocusEffect } from 'expo-router';
import { Linking, Modal, StyleSheet, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import type { ConfirmedLocationPoint, LocationPinOrigin, LocationSlot } from '../../contracts/location';
import { createConfiguredLocationResolver, type ConfiguredLocationResolution, type LocationResolverCandidate, type LocationReversePlace } from '../../data/configuredLocationResolver';
import { locationPrivateText } from '../../lib/location';
import { captureCurrentLocation } from '../../data/nativeCurrentLocation';
import { askForLocation } from '../permissions/locationPermission';
import { sesijaSada } from '../../store/sesija';
import { noviUuidZahtevId } from '../../lib/idempotencija';
import type { LocationDialogueRequest } from '../../contracts/locationDialogue';
import { V2Action as Button } from '../v2/V2Action';
import { T } from '../Text';
import { Press } from '../Press';
import { FactArt } from '../system/FactArt';
import { FlowFooter } from '../system/FlowFooter';
import { layout } from '../system/layout';
import { ListRow } from '../system/ListRow';
import { brandAction, sys } from '../system/tokens';
import { LocationDetails, LocationField } from './LocationControls';
import { ResolvedPinMap, type ResolvedPinPosition } from './ResolvedPinMap';
import { candidatePlaceLabel, toSerbianLatin } from './placeText';
import { useSyncRef } from '../../hooks/useSyncRef';

type DialogueContext = LocationDialogueRequest['locationContext'];
export type PointPromptLease = { isCurrent: () => boolean; confirm: () => boolean; correct: () => boolean; cancel: () => void };
export type PointPrompt = {
  context: Omit<DialogueContext, 'reviewRevision' | 'slot'>;
  acquire: () => PointPromptLease | null;
};

// Serbian Cyrillic to Latin lives with the other place words (map-free), so the conversation's confirmed-place line can
// read a provider label the same way without loading the native map.
export { toSerbianLatin };

const searchTokens = (value: string): readonly string[] => {
  const normalized = toSerbianLatin(value).normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLocaleLowerCase('sr-Latn-RS').replace(/đ/g, 'd');
  return [...new Set(normalized.split(/[^a-z0-9\u0400-\u04ff]+/g).filter(token => token.length > 1 || /^\d+$/.test(token)))];
};

/** A single provider result is only an automatic pin when it still describes what the person asked for.
 * City/region fallbacks are useful camera context, but must never masquerade as a street/house point. */
const candidateFitsSeed = (query: string, label: string): boolean => {
  const wanted = searchTokens(query), offered = new Set(searchTokens(label));
  if (!wanted.length || !offered.size) return false;
  const numbers = wanted.filter(token => /^\d+$/.test(token));
  if (numbers.some(token => !offered.has(token))) return false;
  const words = wanted.filter(token => !/^\d+$/.test(token));
  if (!words.length) return numbers.length > 0;
  const matched = words.filter(token => offered.has(token)).length;
  // A bare city/short locality is camera context only. A short explicit "street, locality"
  // seed is different: the comma is inserted by our slot seed builder and both words must
  // survive in the provider label. That may propose the street position for human adjustment,
  // but it still never confirms or saves anything automatically.
  if (!numbers.length && words.length <= 2) {
    const explicitStreetAndLocality = (query.includes(',') || words.length === 2) && matched === words.length;
    return explicitStreetAndLocality;
  }
  const required = words.length <= 2 ? words.length : Math.ceil(words.length * 0.75);
  return matched >= required;
};

/** Several provider rows for one house (the building and a shop in it) are one place when every row describes
 * what was asked for and all lie within a few metres of the first. Rows that are really different stay ambiguous. */
const SAME_PLACE_METRES = 50;
const metresBetween = (a: ResolvedPinPosition, b: ResolvedPinPosition): number => {
  const dLat = (a.latitude - b.latitude) * 111_320;
  const dLon = (a.longitude - b.longitude) * 111_320 * Math.cos(((a.latitude + b.latitude) / 2) * Math.PI / 180);
  return Math.sqrt(dLat * dLat + dLon * dLon);
};
const samePlaceCandidates = <C extends { label: string; position: ResolvedPinPosition }>(query: string, candidates: readonly C[]): readonly C[] =>
  candidates.length > 1 && candidates.every(item => candidateFitsSeed(query, item.label)
    && metresBetween(item.position, candidates[0].position) <= SAME_PLACE_METRES) ? [candidates[0]] : candidates;

/** A weak provider result may still identify the right street even when it cannot prove the house number.
 * That is enough to zoom the camera to the street, never enough to create or confirm a pin. */
const candidateProvidesStreetContext = (query: string, label: string): boolean => {
  const primary = query.split(',')[0]?.trim() ?? '';
  const wanted = searchTokens(primary), offered = new Set(searchTokens(label));
  const words = wanted.filter(token => !/^\d+$/.test(token));
  const hasNumber = wanted.some(token => /^\d+$/.test(token));
  if (words.length < 2 || (!query.includes(',') && !hasNumber && words.length <= 2)) return false;
  const matched = words.filter(token => offered.has(token)).length;
  return matched >= Math.max(2, Math.ceil(words.length * 0.75));
};

const SERBIAN_LOCATIVE_MAP: Record<string, string> = {
  limanu: 'Liman', promenadi: 'Promenada', promenade: 'Promenada', detelinari: 'Detelinara',
  grbavici: 'Grbavica', telepu: 'Telep', podbari: 'Podbara', centru: 'Centar',
  bulevaru: 'Bulevar', zemunu: 'Zemun', dorcolu: 'Dorćol', vracaru: 'Vračar',
  vozdovcu: 'Voždovac', paliluli: 'Palilula', cukarici: 'Čukarica', zvezdari: 'Zvezdara',
  banovom: 'Banovo', brdu: 'brdo', novom: 'Novi', sadu: 'Sad', beogradu: 'Beograd',
  nisu: 'Niš', kragujevcu: 'Kragujevac', subotici: 'Subotica', pancevu: 'Pančevo',
  zrenjaninu: 'Zrenjanin', cacku: 'Čačak', kraljevu: 'Kraljevo', sapcu: 'Šabac',
  poste: 'Pošta', posti: 'Pošta', postu: 'Pošta', postom: 'Pošta',
  pijace: 'Pijaca', pijaci: 'Pijaca', pijacu: 'Pijaca',
  stanici: 'Stanica', stanicu: 'Stanica', stanice: 'Stanica',
  skoli: 'Škola', skolu: 'Škola', skole: 'Škola',
  bolnici: 'Bolnica', bolnicu: 'Bolnica', bolnice: 'Bolnica',
  domu: 'Dom', apoteci: 'Apoteka', apoteku: 'Apoteka',
  takovske: 'Takovska', takovskoj: 'Takovska', takovsku: 'Takovska',
  savske: 'Savska', savskoj: 'Savska', savsku: 'Savska',
};

const normalizeConversationalPlaceQuery = (rawQuery: string): string => {
  const cleaned = rawQuery
    .replace(/\b(preko\s+puta|nedaleko\s+od|u\s+blizini|blizu|ispred|iza|pored|kod|od|do|na|u)\b/gi, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  return cleaned.split(/(\s+|,)/).map(part => {
    const key = toSerbianLatin(part).normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLocaleLowerCase('sr-Latn-RS').replace(/đ/g, 'd');
    return SERBIAN_LOCATIVE_MAP[key] ?? part;
  }).join('').replace(/\s+,/g, ',').replace(/\s+/g, ' ').trim();
};

const fallbackSearchQueries = (query: string): string[] => {
  const seen = new Set<string>([query.trim().toLowerCase()]);
  const out: string[] = [];
  const push = (candidate: string) => {
    const trimmed = candidate.trim();
    if (trimmed.length >= 2 && !seen.has(trimmed.toLowerCase())) {
      seen.add(trimmed.toLowerCase());
      out.push(trimmed);
    }
  };
  const normalized = normalizeConversationalPlaceQuery(query);
  push(normalized);
  const parts = normalized.split(',').map(part => part.trim()).filter(Boolean);
  if (parts.length >= 2) {
    push(parts.slice(-2).join(', '));
    push(parts[parts.length - 1]);
  }
  return out.slice(0, 3);
};

const LOCAL_PLACE_FALLBACKS: readonly { match: RegExp; position: ResolvedPinPosition }[] = [
  { match: /\b(glavn[aeiou]|takovska)\s+po[šs]t[aeiou]?\b|\bpo[šs]t[aeiou]?\s+(u\s+)?takovs?k/i, position: { latitude: 44.8115, longitude: 20.4682 } },
  { match: /\bpo[šs]t[aeiou]?\s+(u\s+)?savsk/i, position: { latitude: 44.8086, longitude: 20.4547 } },
  { match: /\bpo[šs]t[aeiou]?\b.*\b(beograd|bg)\b|\b(beograd|bg)\b.*\bpo[šs]t[aeiou]?\b/i, position: { latitude: 44.8115, longitude: 20.4682 } },
  { match: /\bpo[šs]t[aeiou]?\b.*\bnov(i|om)\s+sad\b|\bnov(i|om)\s+sad\b.*\bpo[šs]t[aeiou]?\b/i, position: { latitude: 45.2536, longitude: 19.8436 } },
  { match: /\b(prokop|centar\s+beograd|glavna\s+[žz]elezni[čc]ka)\b/i, position: { latitude: 44.7937, longitude: 20.4539 } },
  { match: /\bvukov\s+spomenik\b/i, position: { latitude: 44.8050, longitude: 20.4789 } },
  { match: /\bhram(\s+svetog\s+save)?\b/i, position: { latitude: 44.7984, longitude: 20.4691 } },
  { match: /\btrg\s+republik[aeiou]?\b/i, position: { latitude: 44.8162, longitude: 20.4607 } },
  { match: /\bzelen(i|om)\s+ven(ac|cu)\b/i, position: { latitude: 44.8139, longitude: 20.4578 } },
  { match: /\bslavij[aeiou]?\b/i, position: { latitude: 44.8024, longitude: 20.4664 } },
  { match: /\bkalemegdan[u]?\b/i, position: { latitude: 44.8233, longitude: 20.4503 } },
  { match: /\busce|u[šs][ćc]e\b/i, position: { latitude: 44.8153, longitude: 20.4371 } },
  { match: /\bdelta\s+city\b/i, position: { latitude: 44.8054, longitude: 20.4034 } },
  { match: /\bada\s+ciganlij[aeiou]?\b/i, position: { latitude: 44.7865, longitude: 20.4147 } },
  { match: /\bpromenad[aei]?\b/i, position: { latitude: 45.2454, longitude: 19.8424 } },
  { match: /\bliman[u]?\b/i, position: { latitude: 45.2415, longitude: 19.8428 } },
  { match: /\bdetelinar[ai]?\b/i, position: { latitude: 45.2635, longitude: 19.8168 } },
  { match: /\bgrbavic[ai]?\b/i, position: { latitude: 45.2484, longitude: 19.8329 } },
  { match: /\btelep[u]?\b/i, position: { latitude: 45.2392, longitude: 19.8087 } },
  { match: /\bnov(i|om)\s+sad[u]?\b/i, position: { latitude: 45.2551, longitude: 19.8452 } },
  { match: /\bnov(i|om)\s+beograd[u]?\b/i, position: { latitude: 44.8154, longitude: 20.4125 } },
  { match: /\bzemun[u]?\b/i, position: { latitude: 44.8431, longitude: 20.4015 } },
  { match: /\bvracar[u]?|vra[čc]ar[u]?\b/i, position: { latitude: 44.7975, longitude: 20.4764 } },
  { match: /\bdorcol[u]?|dor[ćc]ol[u]?\b/i, position: { latitude: 44.8236, longitude: 20.4622 } },
  { match: /\bbeograd[u]?\b/i, position: { latitude: 44.8125, longitude: 20.4612 } },
  { match: /\bni[šs][u]?\b/i, position: { latitude: 43.3209, longitude: 21.8958 } },
  { match: /\bkragujev(ac|cu)\b/i, position: { latitude: 44.0128, longitude: 20.9114 } },
  { match: /\bsubotic[ai]?\b/i, position: { latitude: 46.1004, longitude: 19.6651 } },
];

const resolveLocalPlaceFallback = (query: string): ResolvedPinPosition | null => {
  const latin = toSerbianLatin(query);
  for (const item of LOCAL_PLACE_FALLBACKS) {
    if (item.match.test(latin)) return item.position;
  }
  return null;
};

type Props = {
  slot: LocationSlot; title: string; point?: ConfirmedLocationPoint; scopeKey: string; disabled: boolean;
  /** A pin the person marked and then declined because the public place was wrong. It reopens where they left it, unconfirmed. */
  heldPoint?: ConfirmedLocationPoint;
  countryCode: string; initialQuery?: string; resolver?: ReturnType<typeof createConfiguredLocationResolver>;
  /** Look the seeded query up once, so a caller that already knows the address can show the pin
   *  standing on it instead of asking the person to search for what they just said. Opt-in: a
   *  lookup leaves a proposal pending confirmation. Only the long form treats automatic lookup as an unsaved change. */
  autoLocate?: boolean;
  /** A closer-place question is still shown even when only the known city frames the map. */
  initialQuestion?: string;
  /** Server-backed city-only seed: allow camera-context lookup, never an automatic pin. */
  allowCityContextLookup?: boolean;
  /** The chat proposes one pin first; the full manual form retains all controls. */
  presentation?: 'form' | 'conversation';
  /** A map-only confirmation may resolve labels, but cannot edit semantic address/access facts. */
  allowManualDetails?: boolean;
  /** Visible selected-role summary above this editor; omit only its exact repeated text. */
  conversationSummary?: { title: string; description: string };
  onCorrectInConversation?: () => void;
  onPromptReady?: (prompt: PointPrompt | null) => void;
  /** Confirming the point is the primary action where nothing else saves (the conversation's point sheet); in the long
   *  form the footer's save is, so there the confirmation is white. */
  confirmAsPrimary?: boolean;
  onInvalidate: () => void;
  /** `place` (WI-16/FA-072): the provider's structured city/neighbourhood for exactly this confirmed pin, if known. */
  onConfirm: (point: ConfirmedLocationPoint, place?: LocationReversePlace) => void;
};
/** One visible point proposal. Only the explicit confirmation emits a saved value. */
export function LocationPointEditor(props: Props) {
  // A new point/country/account incarnation owns a fresh editor, including A-B-A.
  return <ScopedPointEditor key={JSON.stringify([props.scopeKey, props.countryCode, props.slot])} {...props} />;
}
function ScopedPointEditor({ slot, title, point, heldPoint, scopeKey, countryCode, initialQuery = '', resolver: injectedResolver,
  autoLocate = false, initialQuestion, allowCityContextLookup = false, presentation = 'form', allowManualDetails = true, conversationSummary, onCorrectInConversation, onPromptReady, confirmAsPrimary = true, disabled, onInvalidate, onConfirm }: Props) {
  const conversation = presentation === 'conversation';
  const [defaultResolver] = useState(() => createConfiguredLocationResolver());
  const resolver = injectedResolver ?? defaultResolver;
  const seed = point ?? (heldPoint && heldPoint.slot === slot ? heldPoint : undefined);
  const [position, setPosition] = useState<ResolvedPinPosition | null>(seed
    ? { latitude: seed.latitudeE6 / 1e6, longitude: seed.longitudeE6 / 1e6 } : null);
  const [origin, setOrigin] = useState<LocationPinOrigin>(seed?.origin ?? { kind: 'MANUAL_PIN' });
  const [address, setAddress] = useState(seed?.address ?? '');
  // The structured place belongs to one exact pin; any later move or lookup makes it unknown again.
  const [reversed, setReversed] = useState<{ latitude: number; longitude: number; place: LocationReversePlace } | null>(null);
  const [notes, setNotes] = useState(seed?.accessNotes ?? '');
  // A held pin is not confirmed: it waits for the person's confirmation against the corrected public place.
  const [pending, setPending] = useState(!point && !!seed);
  const [error, setError] = useState(false);
  // With no point the map opens at [0,0] zoom 1 - a hemisphere of empty ocean, which reads as
  // broken. Where the address is already known the map has no job until something resolves,
  // so it waits. Opt-in with autoLocate; the long form still shows it from the start.
  const [placeByHand, setPlaceByHand] = useState(false);
  // Camera context is never a selected point. Keep only this editor's actual resolver positions.
  const [cameraHint, setCameraHint] = useState<readonly ResolvedPinPosition[] | undefined>();
  // "The work starts where I am" is the shortest path to a point, and it was missing. The
  // permission is requested only when this is pressed, never on opening; one foreground
  // observation, no geocoder and no background listener. Opt-in with autoLocate, so the long
  // form gains no permission prompt it did not have.
  const [here, setHere] = useState<null | 'BUSY' | 'DENIED' | 'UNAVAILABLE'>(null);
  const hereRequest = useRef<AbortController | null>(null);
  useEffect(() => () => hereRequest.current?.abort(), []);
  const [searchText, setSearchText] = useState(initialQuery);
  // Only the original known-city query is a camera hint. A later manual street search can still propose a pin.
  const cityContextOnly = conversation && !!initialQuestion && allowCityContextLookup && searchText === initialQuery;
  const [lookup, setLookup] = useState<ConfiguredLocationResolution | { status: 'IDLE' | 'LOADING' }>({ status: 'IDLE' });
  const [lookupMode, setLookupMode] = useState<'search' | 'reverse'>('search');
  const [selectedLabel, setSelectedLabel] = useState<string | null>(null);
  const [correctionOpen, setCorrectionOpen] = useState(false);
  const [searchOpen, setSearchOpen] = useState(false);
  const [expandedMap, setExpandedMap] = useState(false);
  const [candidatePage, setCandidatePage] = useState(0);
  const [focused, setFocused] = useState(false);
  const [replyLocked, setReplyLocked] = useState(false);
  const replyLease = useRef<object | null>(null);
  const controlDisabled = disabled || replyLocked;

  const focus = useRef(false), requestEpoch = useRef(0);
  // Native TextInput can deliver several complete values before React commits.
  // Those edits share ownership; one-shot map/confirmation actions still retire on every edit.
  // `editing` is the committed edit revision: the state written together with `editEpoch` (WI-40: not read from the ref in render).
  const editEpoch = useRef(0);
  const [editing, setEditRevision] = useState(0);
  // One-shot actions belong to the values they were drawn from (WI-40: `useDrawFence` instead of a counter bumped in every render).
  // Every prop and state value of this editor is listed: a press drawn from any earlier value is refused.
  const fence = useDrawFence([slot, title, point, heldPoint, scopeKey, countryCode, initialQuery, resolver, autoLocate, initialQuestion,
    allowCityContextLookup, presentation, allowManualDetails, conversationSummary, onCorrectInConversation, onPromptReady, confirmAsPrimary,
    disabled, onInvalidate, onConfirm, position, origin, address, notes, pending, error, placeByHand, cameraHint, here, searchText, lookup,
    lookupMode, selectedLabel, correctionOpen, searchOpen, expandedMap, candidatePage, focused, replyLocked, editing]);
  const retireDrawn = fence.retire;
  const retireEditing = () => { editEpoch.current++; setEditRevision(editEpoch.current); };
  const located = useRef(false);
  const alive = useRef(true);
  const current = useRef({ disabled, point: seed }); useSyncRef(current, { disabled, point: seed });
  const invalidateParent = useRef(onInvalidate); useSyncRef(invalidateParent, onInvalidate);
  useEffect(() => { alive.current = true; return () => { alive.current = false; }; }, []);
  // Leaving restores the seed of the latest committed props (WI-40: read through a synced ref, so focus does not re-run on them).
  const blurSeed = useRef({ conversation, initialQuery }); useSyncRef(blurSeed, { conversation, initialQuery });
  useFocusEffect(useCallback(() => {
    focus.current = true; setFocused(true);
    return () => {
      const { conversation, initialQuery } = blurSeed.current;
      focus.current = false; replyLease.current = null; setReplyLocked(false); retireEditing(); retireDrawn(); requestEpoch.current++; resolver.cancel();
      hereRequest.current?.abort(); hereRequest.current = null; setHere(null);
      const saved = current.current.point;
      // Clearing the search text on blur left the point ask seedless for the rest of the session:
      // the address the conversation worked to obtain was gone, the field empty and "Pronađite na
      // mapi" greyed out. Coming back restores the seed and lets the automatic lookup run again.
      setCameraHint(undefined); if (conversation) setPlaceByHand(false);
      setFocused(false); setLookup({ status: 'IDLE' }); setSelectedLabel(null); setCorrectionOpen(false); setSearchOpen(false); setExpandedMap(false); setSearchText(initialQuery); located.current = false; setError(false);
      setPosition(saved ? { latitude: saved.latitudeE6 / 1e6, longitude: saved.longitudeE6 / 1e6 } : null);
      setOrigin(saved?.origin ?? { kind: 'MANUAL_PIN' });setAddress(saved?.address ?? '');setNotes(saved?.accessNotes ?? '');
    };
  }, [resolver, retireDrawn]));
  useEffect(() => {
    if (!disabled) return;
    retireEditing();
    replyLease.current = null; setReplyLocked(false);
    requestEpoch.current++; resolver.cancel(); setLookup({ status: 'IDLE' }); setSelectedLabel(null); setCorrectionOpen(false); setSearchOpen(false); setExpandedMap(false);
    setCameraHint(undefined); if (conversation) setPlaceByHand(false);
    hereRequest.current?.abort(); hereRequest.current = null; setHere(null);
    const saved = current.current.point;
    // Recovery retires the unsaved proposal. Allow its normal guarded lookup again
    // when editing resumes; a confirmed point still always wins below.
    located.current = false;
    setPosition(saved ? { latitude: saved.latitudeE6 / 1e6, longitude: saved.longitudeE6 / 1e6 } : null);
    setOrigin(saved?.origin ?? { kind: 'MANUAL_PIN' });
    if (conversation) setAddress(saved?.address ?? '');
  }, [disabled, resolver, conversation]);
  const owns = () => alive.current && focus.current && !current.current.disabled && !replyLease.current && fence.current();
  const ownsEdit = () => alive.current && focus.current && !current.current.disabled && !replyLease.current && editing === editEpoch.current;
  const retireSearch = (clearCandidatePin = false, keepEditing = false) => {
    if (!keepEditing) retireEditing();
    retireDrawn(); requestEpoch.current++; resolver.cancel(); setLookup({ status: 'IDLE' }); setSelectedLabel(null);
    setCandidatePage(0); setCameraHint(undefined);
    hereRequest.current?.abort(); hereRequest.current = null; setHere(null);
    if (clearCandidatePin && origin.kind === 'PROVIDER_CANDIDATE') { setPosition(null); setOrigin({ kind: 'MANUAL_PIN' }); }
  };
  // GPS retains its request/account/slot lease across ordinary renders. Notify the current
  // parent callback after that lease passes, so a new pin cannot leave the parent's old point saveable.
  const invalidate = (notifyEdit = true) => { setPending(true); setError(false); if (notifyEdit) invalidateParent.current(); };
  const lookupAddress = async (next: ResolvedPinPosition, adoptProposal: boolean) => {
    const epoch = requestEpoch.current, owner = sesijaSada();
    const ownsRequest = () => alive.current && focus.current && !current.current.disabled && epoch === requestEpoch.current
      && sesijaSada().user?.id === owner.user?.id && sesijaSada().accountRevision === owner.accountRevision;
    setLookupMode('reverse'); setLookup({ status: 'LOADING' });
    // The try was the handler's last statement: `attempt` keeps its exits and its catch exactly (WI-40).
    const run = await attempt(async () => {
        const result = await resolver.reverse({ position: next, countryCode, scopeKey });
        if (!ownsRequest()) return;
        setLookup(result.status === 'CANCELLED' ? { status: 'IDLE' } : result);
        // The reverse contract admits at most one address. It labels the user's pin;
        // the provider's nearest coordinates must never replace that exact selection.
        // Adopted by the conversation, it reads in Latin like a searched address (provider labels are often Cyrillic).
        if (adoptProposal && result.status === 'PROPOSALS' && result.candidates.length === 1) {
          const shown = toSerbianLatin(result.candidates[0].label);
          setAddress(shown); setSelectedLabel(shown);
        }
        // The locality is known for this exact pin whether or not the private address text is adopted.
        const place = result.status === 'PROPOSALS' && result.candidates.length === 1 ? result.candidates[0].place : undefined;
        setReversed(place ? { latitude: next.latitude, longitude: next.longitude, place: { city: toSerbianLatin(place.city),
          ...(place.area ? { area: toSerbianLatin(place.area) } : {}) } } : null);
    });
    if (run.threw) {
      if (ownsRequest()) setLookup({ status: 'UNAVAILABLE' });
    }
  };
  const choose = (next: ResolvedPinPosition) => {
    if (!owns()) return;
    retireSearch(); setCorrectionOpen(false); setReversed(null);
    setPosition(next); setOrigin({ kind: 'MANUAL_PIN' }); invalidate();
    if (conversation) {
      // Conversation: a completed drag/map tap updates the draft address too.
      // Clear the old address now; a newer edit/point/visit retires this lookup.
      setAddress('');
      void lookupAddress(next, true);
    }
  };
  const changeSearch = (value: string) => {
    if (!ownsEdit()) return;
    retireSearch(false, true); setSearchText(value); setPosition(null); setOrigin({ kind: 'MANUAL_PIN' }); invalidate();
    if (conversation) setAddress('');
  };
  const runSearch = async (notifyEdit: boolean) => {
    if (!owns() || lookup.status === 'LOADING') return;
    retireSearch(); setLookupMode('search'); setPosition(null); setOrigin({ kind: 'MANUAL_PIN' }); invalidate(notifyEdit); setLookup({ status: 'LOADING' });
    if (conversation) { setAddress(''); setPlaceByHand(true); setCorrectionOpen(false); }
    const epoch = requestEpoch.current;
    // The try was the handler's last statement: `attempt` keeps its exits and its catch exactly (WI-40).
    const run = await attempt(async () => {
        const normalizedSeed = conversation ? normalizeConversationalPlaceQuery(searchText) : searchText;
        let raw = await resolver.search({ text: searchText, countryCode, scopeKey });
        if (!alive.current || !focus.current || current.current.disabled || epoch !== requestEpoch.current) return;
        let usedFallbackQuery: string | null = null;
        if (conversation && (raw.status !== 'PROPOSALS' || raw.candidates.length === 0)) {
          for (const fallbackText of fallbackSearchQueries(searchText)) {
            const fallbackRaw = await resolver.search({ text: fallbackText, countryCode, scopeKey });
            if (!alive.current || !focus.current || current.current.disabled || epoch !== requestEpoch.current) return;
            if (fallbackRaw.status === 'PROPOSALS' && fallbackRaw.candidates.length > 0) {
              raw = fallbackRaw;
              usedFallbackQuery = fallbackText;
              break;
            }
          }
        }
        const matchQuery = usedFallbackQuery ?? normalizedSeed;
        const result = raw.status === 'PROPOSALS' ? { ...raw, candidates: samePlaceCandidates(matchQuery, raw.candidates) } : raw;
        setLookup(result.status === 'CANCELLED' ? { status: 'IDLE' } : result);
        if (conversation && result.status === 'PROPOSALS' && result.candidates.length > 0) {
          const matchingCandidate = !cityContextOnly
            ? result.candidates.find(candidate => candidateFitsSeed(matchQuery, candidate.label) || candidateFitsSeed(normalizedSeed, candidate.label))
              ?? (result.candidates.length === 1 ? result.candidates[0] : null)
            : null;
          if (matchingCandidate) {
            const shown = toSerbianLatin(matchingCandidate.label);
            setPosition(matchingCandidate.position); setOrigin(matchingCandidate.origin); setSelectedLabel(shown);
            setAddress(shown);
            setCorrectionOpen(false);
            return;
          }
          setCameraHint(result.candidates.map(candidate => candidate.position));
        } else if (conversation) {
          const localHint = resolveLocalPlaceFallback(searchText);
          if (localHint) setCameraHint([localHint]);
        }
    });
    if (run.threw) {
      if (alive.current && focus.current && !current.current.disabled && epoch === requestEpoch.current) {
        const localHint = conversation ? resolveLocalPlaceFallback(searchText) : null;
        if (localHint) setCameraHint([localHint]);
        setLookup({ status: 'UNAVAILABLE' });
      }
    }
  };
  const search = () => runSearch(true);
  // Automatic chat suggestions are not user edits. They still require explicit confirmation,
  // but dismissing an untouched suggestion must not claim an unsaved manual change.
  // A saved point wins: nothing here may move a point the person already confirmed.
  useEffect(() => {
    if (!autoLocate || located.current || !focused || disabled || seed || !searchText.trim()) return;
    located.current = true;
    void runSearch(!conversation);
  }, [autoLocate, initialQuestion, cityContextOnly, focused, disabled, seed, searchText]); // eslint-disable-line react-hooks/exhaustive-deps
  const useHere = async () => {
    if (!owns() || hereRequest.current) return;
    retireSearch();
    const request = new AbortController();
    const epoch = requestEpoch.current, owner = sesijaSada();
    hereRequest.current = request;
    setHere('BUSY');
    // The BUSY render must not retire its own observation. The request's intent,
    // focus and account own it; another edit or lookup advances the epoch.
    const ownsRequest = () => alive.current && focus.current && !current.current.disabled && !request.signal.aborted
      && hereRequest.current === request && requestEpoch.current === epoch
      && sesijaSada().user?.id === owner.user?.id && sesijaSada().accountRevision === owner.accountRevision;
    // The try is the handler's last statement, so `settle` keeps its exits and its cleanup exactly (WI-40).
    await settle(async () => {
        // The system is about to ask for the person's place: say why first (design proposal N). "Ne sada" reads no position and
        // says nothing; the button is as it was and the place can still be typed or marked on the map.
        if (await askForLocation() === 'later') return;
        if (!ownsRequest()) return;
        const result = await captureCurrentLocation(request.signal, ownsRequest);
        if (!ownsRequest()) return;
        hereRequest.current = null;
        if (result.kind === 'POINT') {
          retireSearch(); setPlaceByHand(true);
          // Apply a manual proposal under the live request, not the pre-await render's choose callback.
          // Nothing confirms or saves it until the person presses the existing confirmation.
          setPosition({ latitude: result.point.latitude, longitude: result.point.longitude });
          setOrigin({ kind: 'MANUAL_PIN' }); invalidate();
          if (conversation) {
            setAddress(''); setSelectedLabel(null); setCorrectionOpen(false);
            void lookupAddress({ latitude: result.point.latitude, longitude: result.point.longitude }, true);
          }
          return;
        }
        setHere(result.kind === 'CANCELLED' ? null : result.kind === 'DENIED' ? 'DENIED' : 'UNAVAILABLE');
    }, () => {
      if (hereRequest.current === request) { hereRequest.current = null; if (alive.current) setHere(null); }
    });
  };
  const reverse = async () => {
    if (!owns() || !position || lookup.status === 'LOADING') return;
    // The full form still requires explicit address adoption. The conversation's
    // retry uses the same draft-only lookup as a completed manual pin movement.
    retireSearch();
    await lookupAddress(position, conversation);
  };
  const selectCandidate = (candidate: LocationResolverCandidate) => {
    if (!owns()) return;
    const shown = conversation ? toSerbianLatin(candidate.label) : candidate.label;
    if (lookupMode === 'reverse') {
      // Selecting the proposed address does not move or confirm the manual pin.
      retireSearch(); setAddress(shown); setSelectedLabel(shown); invalidate(); return;
    }
    const alternatives = conversation && lookup.status === 'PROPOSALS' ? lookup : null;
    retireSearch(); setPosition(candidate.position); setOrigin(candidate.origin); setSelectedLabel(shown); setCorrectionOpen(false);
    if (conversation) setAddress(shown);
    if (alternatives) setLookup(alternatives);
    invalidate();
  };
  const useCandidateAddress = () => {
    if (!owns() || !selectedLabel || !position) return;
    const label = selectedLabel;
    retireSearch(); setAddress(label); invalidate();
  };
  const cancelSearch = () => { if (owns()) { retireSearch(lookupMode === 'search'); if (lookupMode === 'search') invalidate(); } };
  const confirm = () => {
    if (!owns() || !position || lookup.status === 'LOADING') return false;
    const privateAddress = address.trim() ? locationPrivateText(address, 1000) : null;
    const accessNotes = notes.trim() ? locationPrivateText(notes, 2000) : null;
    if (privateAddress === undefined || accessNotes === undefined) { setError(true); return false; }
    const latitudeE6 = Math.round(position.latitude * 1e6), longitudeE6 = Math.round(position.longitude * 1e6);
    if (!Number.isSafeInteger(latitudeE6) || !Number.isSafeInteger(longitudeE6)
      || Math.abs(latitudeE6) > 90e6 || Math.abs(longitudeE6) > 180e6) { setError(true); return false; }
    retireSearch();
    const place = reversed && reversed.latitude === position.latitude && reversed.longitude === position.longitude ? reversed.place : undefined;
    onConfirm({ slot, latitudeE6, longitudeE6, origin,
      ...(privateAddress !== null ? { address: privateAddress } : {}), ...(accessNotes !== null ? { accessNotes } : {}) }, place);
    setPending(false); setError(false); return true;
  };
  const correct = () => {
    if (!owns() || lookup.status === 'LOADING') return false;
    // Retire a second activation synchronously, without cancelling the pin or lookup results.
    retireEditing(); retireDrawn(); setCorrectionOpen(true); return true;
  };
  const alternatives = lookup.status === 'PROPOSALS' ? lookup.candidates : [];
  const weakSingleProposal = !position && lookupMode === 'search' && alternatives.length === 1
    && (cityContextOnly || !candidateFitsSeed(searchText, alternatives[0].label));
  const promptLabel = address.trim() || selectedLabel || 'Tačka izabrana na mapi';
  const phase: DialogueContext['phase'] = position ? 'PROPOSAL'
    : lookupMode === 'search' && alternatives.length > 1 ? 'AMBIGUOUS' : 'UNRESOLVED';
  const pointQuestion = `Da li je ovo ${title.toLocaleLowerCase()}?`;
  const clarificationQuestion = `Gde tačno je ${title.toLocaleLowerCase()}? Dopunite opis ili označite tačku na mapi.`;
  const promptAlternatives = phase === 'AMBIGUOUS' ? alternatives.slice(0, 3) : [];
  // Incarnations, not coordinate equality: A→B→A cannot revive a reply to an older pin.
  const promptToken = useMemo(() => noviUuidZahtevId(), [scopeKey, position, origin, address, notes, searchText, lookup, candidatePage]);
  const proposalId = useMemo(() => noviUuidZahtevId(), [scopeKey, position, origin, address, notes]);
  const currentPrompt = useRef(promptToken); useSyncRef(currentPrompt, promptToken);
  const latestActions = useRef({ confirm, correct }); useSyncRef(latestActions, { confirm, correct });
  const acquire = (): PointPromptLease | null => {
    if (!conversation || !owns() || lookup.status === 'LOADING' || hereRequest.current) return null;
    const owner = sesijaSada(), lease = {};
    retireEditing();
    replyLease.current = lease; setReplyLocked(true);
    const isCurrent = () => alive.current && focus.current && !current.current.disabled && replyLease.current === lease
      && currentPrompt.current === promptToken && sesijaSada().user?.id === owner.user?.id
      && sesijaSada().accountRevision === owner.accountRevision;
    const cancel = () => {
      if (replyLease.current !== lease) return;
      replyLease.current = null; if (alive.current) setReplyLocked(false);
    };
    const act = (kind: 'confirm' | 'correct') => {
      if (!isCurrent() || (kind === 'confirm' && !position)) return false;
      cancel(); // Release only this lock; the normal latest-render action retains every existing validation.
      return latestActions.current[kind]();
    };
    return { isCurrent, cancel, confirm: () => act('confirm'), correct: () => {
      if (!isCurrent()) return false;
      // The decision can open correction while the normal-turn readback still holds interaction locked.
      setCorrectionOpen(true); return true;
    } };
  };
  const promptChanged = useRef(onPromptReady); useSyncRef(promptChanged, onPromptReady);
  useEffect(() => {
    promptChanged.current?.(conversation && focused && !disabled && lookup.status !== 'LOADING' ? {
      context: { version: 1, promptToken, phase,
        question: phase === 'PROPOSAL' ? pointQuestion : phase === 'AMBIGUOUS' ? clarificationQuestion : initialQuestion ?? `Gde je ${title.toLocaleLowerCase()}?`,
        query: searchText.slice(0, 1000),
        proposal: position ? { id: proposalId, label: promptLabel.slice(0, 1000) } : null,
        alternatives: promptAlternatives.map((candidate, index) => ({ id: `${promptToken}:${index}`, label: candidate.label.slice(0, 1000) })) },
      acquire,
    } : null);
  });
  useEffect(() => () => { replyLease.current = null; promptChanged.current?.(null); }, []);
  if (conversation) {
    const loading = lookup.status === 'LOADING';
    const alternatives = lookup.status === 'PROPOSALS' ? lookup.candidates : [];
    const ambiguous = !position && lookupMode === 'search' && alternatives.length > 1;
    const contextOnly = weakSingleProposal;
    const streetContextOnly = contextOnly && !cityContextOnly && alternatives.length === 1
      && candidateProvidesStreetContext(searchText, alternatives[0].label);
    // Ambiguous results and a weak single fallback are camera context only. A street-level
    // fallback may zoom close enough to read the street name, but still draws no pin and grants
    // no confirmation until the person touches/moves the point.
    const fallbackHint = resolveLocalPlaceFallback(searchText);
    const providerCameraHint = ambiguous || contextOnly
      ? alternatives.map(candidate => ({ ...candidate.position }))
      : fallbackHint ? [fallbackHint] : undefined;
    const shownCameraHint = position ? undefined : cameraHint ?? providerCameraHint;
    const lastCandidatePage = Math.max(0, Math.ceil(alternatives.length / 3) - 1);
    const visibleCandidates = alternatives.slice(candidatePage * 3, candidatePage * 3 + 3);
    const candidateChoices = <>
      {alternatives.length > 1 ? <View>{visibleCandidates.map((candidate, index) => {
        const label = candidatePlaceLabel(candidate.label);
        return <ListRow key={`${candidate.origin.candidateHint ?? 'candidate'}:${candidatePage * 3 + index}`}
          title={label.main} subtitle={label.detail ?? undefined} last={index === visibleCandidates.length - 1}
          accessibilityLabel={`Izaberite predlog: ${toSerbianLatin(candidate.label)}`}
          accessibilityHint="Prikazuje tačku na mapi. Potvrdite je nakon provere."
          disabled={controlDisabled || !focused} onPress={() => selectCandidate(candidate)} />;
      })}</View> : null}
      {alternatives.length > 3 ? <View style={{ gap: sys.space.xs }}>
        <T variant="meta" tone="muted" accessibilityLiveRegion="polite">Predlozi {candidatePage * 3 + 1}–{Math.min(alternatives.length, candidatePage * 3 + 3)} od {alternatives.length}</T>
        {candidatePage > 0 ? <Button tone="neutral" label="Prethodni predlozi" kind="quiet" disabled={controlDisabled || !focused}
          onPress={() => { if (owns()) setCandidatePage(page => Math.max(0, page - 1)); }} /> : null}
        {candidatePage < lastCandidatePage ? <Button tone="neutral" label="Još predloga" kind="quiet" disabled={controlDisabled || !focused}
          onPress={() => { if (owns()) setCandidatePage(page => Math.min(lastCandidatePage, page + 1)); }} /> : null}
      </View> : null}
    </>;
    const expandedPlace = shortPlace(address.trim() || selectedLabel || 'Tačka na mapi');
    return <View style={{ gap: sys.space.sm }}>
      {!position ? <View style={{ gap: sys.space.xs }}>
        {conversationSummary?.title === title ? null : <T variant="bodyStrong">{title}</T>}
        <T variant="note" tone="muted" accessibilityLiveRegion="polite">{loading
          ? 'Tražimo mesto iz razgovora…' : ambiguous
            ? 'Izaberite jedno od ponuđenih mesta ili dodirnite tačno mesto na mapi.'
            : 'Dodirnite tačno mesto na mapi ili upišite adresu u pretragu.'}</T>
      </View> : null}
      {/* Clean, minimal location shortcuts: GPS or address search. Map is always visible right below. */}
      <View testID="location-quick-actions" style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8, alignItems: 'center' }}>
        {!position || correctionOpen ? <Button tone="neutral" label={here === 'BUSY' ? 'Tražimo…' : 'Moja lokacija'}
          accessibilityLabel={here === 'BUSY' ? 'Tražimo gde ste…' : 'Ovde gde sam'} kind="secondary" compact
          style={{ alignSelf: 'flex-start', borderRadius: sys.radius.pill, paddingHorizontal: 12 }}
          disabled={controlDisabled || !focused || here === 'BUSY'} onPress={useHere} /> : null}
        {(!position || correctionOpen) && !searchOpen && !loading ? <Button tone="neutral" label="Pretražite adresu" accessibilityLabel="Pronađite drugo mesto" kind="quiet" compact
          style={{ alignSelf: 'flex-start', borderRadius: sys.radius.pill, paddingHorizontal: 12 }}
          disabled={controlDisabled || !focused} onPress={() => { if (owns()) setSearchOpen(true); }} /> : null}
      </View>
      {(!position || correctionOpen) && here === 'DENIED' ? <T variant="note" accessibilityRole="alert">Lokacija nije dozvoljena. Označite mesto direktno na mapi ispod.</T> : null}
      {(!position || correctionOpen) && here === 'UNAVAILABLE' ? <T variant="note" accessibilityRole="alert">Ne možemo da očitamo trenutnu lokaciju. Označite mesto direktno na mapi ispod.</T> : null}
      {(!position || correctionOpen) && searchOpen ? <>
        <LocationField label={`${title} — pronađi mesto`} shownLabel="Adresa ili objekat" value={searchText}
          maxLength={1000} editable={!controlDisabled && focused && !loading} onChangeText={changeSearch} />
        <Button tone="neutral" label={loading ? 'Tražimo mesto…' : 'Pronađite na mapi'} kind="secondary"
          disabled={controlDisabled || !focused || !searchText.trim() || !countryCode || loading} onPress={search} />
      </> : null}
      {ambiguous ? candidateChoices : null}

      <ResolvedPinMap position={position} cameraHint={shownCameraHint}
        cameraHintZoom={streetContextOnly ? 16.5 : shownCameraHint?.length === 1 ? 14 : undefined} onChoose={choose} scopeKey={scopeKey}
        disabled={controlDisabled || !focused} height={210} compact slot={slot}
        expand={{ label: `Uvećajte mapu za: ${title}`, disabled: controlDisabled || !focused,
          onPress: () => { if (owns()) setExpandedMap(true); } }} />
      <Modal visible={expandedMap} animationType="slide" onRequestClose={() => { if (owns()) setExpandedMap(false); }}>
        <SafeAreaView style={editorStyles.fullScreen} edges={['top', 'bottom']} accessibilityViewIsModal>
          <View style={editorStyles.fullHeader}>
            <View style={editorStyles.fullHeaderCopy}>
              <T variant="meta" tone="muted">{title}</T>
              <T accessibilityRole="header" variant="title" style={editorStyles.fullTitle}>Podesite tačno mesto</T>
            </View>
            <Button tone="neutral" label="Zatvorite" kind="quiet" onPress={() => { if (owns()) setExpandedMap(false); }} />
          </View>
          <View style={editorStyles.fullMap}>
            <ResolvedPinMap position={position} cameraHint={shownCameraHint}
              cameraHintZoom={streetContextOnly ? 16.5 : shownCameraHint?.length === 1 ? 14 : undefined} onChoose={choose} scopeKey={`${scopeKey}:expanded`}
              disabled={controlDisabled || !focused} compact fill slot={slot} />
          </View>
          <FlowFooter>
            {position ? <>
              <View testID="location-modal-place-card" style={editorStyles.placeCard}>
                <FactArt kind="pin" size={24} />
                <View style={{ flex: 1, gap: 2 }}>
                  <T variant="bodyStrong" style={editorStyles.fullTitle}>{pointQuestion}</T>
                  <T variant="note" tone="muted" accessibilityLiveRegion="polite">{lookup.status === 'LOADING' && lookupMode === 'reverse'
                    ? 'Čitamo adresu za izabrani pin…' : expandedPlace}</T>
                </View>
              </View>
              <T variant="note" tone="muted">Dodirnite mapu ili prevucite oznaku ako želite preciznije mesto.</T>
              <Button tone="neutral" label={`✓ Potvrdite ${title.toLocaleLowerCase()}`} accessibilityLabel={`Potvrdite tačku: ${title}`}
                kind="secondary" style={brandAction} disabled={controlDisabled || !focused || lookup.status === 'LOADING'}
                onPress={() => { if (confirm()) setExpandedMap(false); }} />
            </> : <>
              <T variant="bodyStrong" style={editorStyles.fullTitle}>Označite tačno mesto</T>
              <T variant="note" tone="muted">Uvećajte ulicu po potrebi i dodirnite mesto na mapi. Oznaka ostaje privatna dok je ne potvrdite.</T>
            </>}
          </FlowFooter>
        </SafeAreaView>
      </Modal>
      {position ? <>
        <View testID="location-place-card" style={editorStyles.placeCard}>
          <FactArt kind="pin" size={24} />
          <View style={{ flex: 1, gap: 2 }}>
            <T variant="bodyStrong" accessibilityLiveRegion="polite" style={{ color: sys.color.ink }}>{pointQuestion}</T>
            {!loading && !correctionOpen ? <T variant="note" tone="muted">{toSerbianLatin(expandedPlace)}</T> : null}
            {loading && lookupMode === 'reverse' ? <T variant="note" tone="muted" accessibilityLiveRegion="polite">Tražimo adresu za izabrani pin…</T> : null}
            {!loading && lookupMode === 'reverse' && lookup.status !== 'IDLE'
              && (lookup.status !== 'PROPOSALS' || lookup.candidates.length === 0) ? <T variant="note" tone="muted" accessibilityLiveRegion="polite">
              Adresa nije određena. Tačka je ostala tamo gde je izabrana.
            </T> : null}
          </View>
        </View>
        {correctionOpen && allowManualDetails ? <LocationField label={`${title} — adresa za ovaj pin (opciono)`} value={address} maxLength={1000}
          editable={!controlDisabled && focused} onChangeText={value => {
            if (ownsEdit()) { retireSearch(false, true); setAddress(value); invalidate(); }
          }} /> : null}
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: sys.space.sm }}>
          <Button tone="neutral" label={`✓ Potvrdite ${title.toLocaleLowerCase()}`} accessibilityLabel={`Potvrdite tačku: ${title}`} kind="secondary"
            style={confirmAsPrimary ? { ...brandAction, flex: 1 } : { flex: 1 }} disabled={controlDisabled || !focused || loading} onPress={confirm} />
          <Button tone="neutral" label={correctionOpen ? 'Završite izmenu' : 'Pomerite pin'} kind="quiet"
            disabled={controlDisabled || !focused} onPress={() => {
              if (correctionOpen) { if (owns()) { retireEditing(); setCorrectionOpen(false); } }
              else if (correct()) setExpandedMap(true);
            }} />
        </View>
      </> : null}
      {correctionOpen && !ambiguous ? <>
        <T variant="note" tone="muted">Pomerite pin ili dodirnite tačno mesto na mapi, pa potvrdite.</T>
        {candidateChoices}
      </> : null}
      {error ? <T accessibilityRole="alert" tone="danger">Proverite izabranu tačku i privatne podatke.</T> : null}
    </View>;
  }
  // No box of its own: the point sits in the form's "Samo u Dogovoru" group, and the conversation's sheet is already a
  // surface (a card here was a card in a card).
  return <View style={{ gap: sys.space.md }}>
    <T variant="bodyStrong">{title} na mapi</T>
    <T variant="meta" tone="muted">Izaberite tačno mesto i potvrdite ga. Tačka i detalji ispod ostaju privatni.</T>
    <LocationField label={`${title} — pronađi mesto`} shownLabel="Pronađite mesto" value={searchText} maxLength={1000} editable={!controlDisabled && focused} onChangeText={changeSearch} />
    <Button label={lookup.status === 'LOADING' ? 'Tražimo mesto…' : lookup.status === 'UNAVAILABLE' ? 'Pokušajte ponovo' : 'Pronađite na mapi'}
      kind="secondary" disabled={controlDisabled || !focused || !searchText.trim() || !countryCode || lookup.status === 'LOADING'} onPress={search} />
    {autoLocate ? <Button label={here === 'BUSY' ? 'Tražimo gde ste…' : 'Koristite moju lokaciju'} kind="quiet"
      disabled={controlDisabled || !focused || here === 'BUSY'} onPress={useHere} /> : null}
    {here === 'DENIED' ? <T variant="meta" accessibilityRole="alert">Pristup lokaciji nije dozvoljen. Možete ga dozvoliti u podešavanjima ili upisati mesto iznad.</T> : null}
    {here === 'UNAVAILABLE' ? <T variant="meta" accessibilityRole="alert">Ne možemo da očitamo gde ste. Upišite mesto iznad ili izaberite tačku na mapi.</T> : null}
    {lookup.status === 'LOADING' ? <T variant="meta" accessibilityLiveRegion="polite">Tražimo predloge za uneto mesto…</T> : null}
    {lookup.status === 'PROVIDER_ACTIVATION_BLOCKED' ? <T variant="meta" accessibilityLiveRegion="polite">Pretraga mesta još nije aktivirana. Tačku izaberi dodirom na mapi.</T> : null}
    {lookup.status === 'UNAVAILABLE' ? <T variant="meta" accessibilityRole="alert">Predlozi trenutno nisu dostupni. Pokušajte ponovo ili izaberite tačku na mapi.</T> : null}
    {lookup.status === 'RATE_LIMITED' ? <T variant="meta" accessibilityRole="alert">Previše pretraga za kratko vreme. Sačekajte pa pokušajte ponovo ili izaberite tačku na mapi.</T> : null}
    {lookup.status === 'INVALID_QUERY' ? <T variant="meta" accessibilityRole="alert">Unesite mesto i proverite izabranu državu.</T> : null}
    {lookup.status === 'PROPOSALS' && lookup.candidates.length === 0 ? <T variant="meta" accessibilityLiveRegion="polite">{lookupMode === 'reverse'
      ? 'Adresa za ovu tačku nije pronađena. Upišite je ručno.' : 'Nema predloga za uneti tekst. Preciziraj mesto ili izaberi tačku na mapi.'}</T> : null}
    {/* Each proposal is the address itself, on a white row with a pin; what the tap does is its spoken name. */}
    {lookup.status === 'PROPOSALS' ? lookup.candidates.map((candidate, index) => <Button
      key={`${candidate.origin.candidateHint ?? 'candidate'}:${index}`} label={candidate.label}
      accessibilityLabel={`${lookupMode === 'reverse' ? 'Koristi privatnu adresu' : 'Izaberite predlog'}: ${candidate.label}`}
      icon={<FactArt kind="pin" size={18} />} style={{ justifyContent: 'flex-start' }}
      kind="secondary" disabled={controlDisabled || !focused} onPress={() => selectCandidate(candidate)} />) : null}
    {lookup.status === 'PROPOSALS' ? <Press accessibilityRole="link" accessibilityLabel="Pretraga: LocationIQ · izvori podataka"
      onPress={() => { void Linking.openURL('https://locationiq.com/attribution').catch(() => {}); }}
      style={{ minHeight: 48, justifyContent: 'center', alignSelf: 'flex-start' }}>
      <T variant="meta" tone="muted">Pretraga: LocationIQ · izvori podataka</T>
    </Press> : null}
    {/* The address the person is about to confirm is content, not a caption: body size, readable. */}
    {selectedLabel ? <T variant="body">Predlog za proveru: <T variant="bodyStrong">{selectedLabel}</T></T> : null}
    {selectedLabel && selectedLabel !== address.trim() ? <Button label="Koristite predlog kao privatnu adresu" kind="quiet"
      disabled={controlDisabled || !focused} onPress={useCandidateAddress} /> : null}
    {/* After a suggestion is applied there is no search in flight, so "Otkažite pretragu" was really
        "delete the pin I just chose", under a name that promised the opposite. */}
    {lookup.status !== 'IDLE' ? <Button label="Otkažite pretragu" kind="quiet" disabled={controlDisabled || !focused} onPress={cancelSearch} /> : null}
    {lookup.status === 'IDLE' && selectedLabel ? <Button label="Uklonite izabranu tačku" kind="quiet" disabled={controlDisabled || !focused} onPress={cancelSearch} /> : null}
    {!autoLocate || position || placeByHand
      ? <ResolvedPinMap position={position} onChoose={choose} scopeKey={scopeKey} disabled={controlDisabled || !focused} slot={slot} />
      : <Button label="Izaberite tačku na mapi" kind="quiet" disabled={controlDisabled || !focused}
        onPress={() => setPlaceByHand(true)} />}
    {position ? <Button label={lookupMode === 'reverse' && lookup.status === 'LOADING' ? 'Tražimo adresu…' : 'Pronađite adresu za ovaj pin'}
      kind="quiet" disabled={controlDisabled || !focused || lookup.status === 'LOADING'} onPress={reverse} /> : null}
    {allowManualDetails ? <LocationDetails label={`${title} — privatni detalji tačke`} shownLabel="Privatni detalji tačke" disabled={controlDisabled || !focused}
      summary={[address, notes].filter(value => value.trim()).join(' · ') || 'Dodajte adresu ili napomenu po potrebi'}>
    <LocationField label={`${title} — privatna adresa (opciono)`} shownLabel="Privatna adresa (opciono)" value={address} maxLength={1000} editable={!controlDisabled && focused}
      onChangeText={value => { if (ownsEdit()) { retireSearch(false, true); setAddress(value); invalidate(); } }} />
    <LocationField label={`${title} — privatne napomene za pristup (opciono)`} shownLabel="Privatne napomene za pristup (opciono)" value={notes} maxLength={2000} multiline editable={!controlDisabled && focused}
      onChangeText={value => { if (ownsEdit()) { retireSearch(false, true); setNotes(value); invalidate(); } }} />
    </LocationDetails> : null}
    {error ? <T accessibilityRole="alert" tone="danger">Proverite izabranu tačku i privatne podatke.</T> : null}
    {/* The line beside the confirm button says why it is grey while there is no point to confirm. */}
    <T variant="meta" tone={point && !pending ? 'success' : 'muted'}>
      {point && !pending ? 'Tačka je potvrđena u ovom obrascu.'
        : pending ? `Izmena tačke još nije potvrđena.${position ? '' : ' Izaberi tačku na mapi ili predlog iz pretrage.'}`
          : position ? 'Tačka još nije potvrđena.' : 'Izaberite tačku na mapi ili predlog iz pretrage, pa je potvrdite.'}
    </T>
    <Button label={`Potvrdite tačku: ${title}`} kind="secondary" style={confirmAsPrimary ? brandAction : undefined} disabled={controlDisabled || !focused || !position || lookup.status === 'LOADING'} onPress={confirm} />
  </View>;
}

const editorStyles = StyleSheet.create({
  fullScreen: { flex: 1, backgroundColor: sys.color.surface },
  fullHeader: { flexDirection: 'row', alignItems: 'center', gap: sys.space.md, paddingHorizontal: layout.gutter, paddingVertical: sys.space.sm },
  fullHeaderCopy: { flex: 1, minWidth: 0, gap: sys.space.xs },
  fullTitle: { color: sys.color.ink },
  fullMap: { flex: 1, paddingHorizontal: sys.space.sm, paddingTop: sys.space.sm, paddingBottom: sys.space.sm },
  placeCard: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: sys.space.sm,
    padding: sys.space.md,
    backgroundColor: sys.color.surface,
    borderRadius: sys.radius.card,
    borderWidth: 1,
    borderColor: sys.color.line,
    ...sys.elevation.soft,
  },
});

/**
 * A place as a person says it (owner, 26.11.2026): street, quarter and town - never the district, the province, the postal code or
 * the country ("Liman, Novi Sad", not "Liman, Novi Sad, Grad Novi Sad, Južnobački upravni okrug, Vojvodina, 21002, Srbija").
 */
export function shortPlace(text: string): string {
  const parts = text.split(',').map(part => part.trim()).filter(Boolean);
  const kept: string[] = [];
  for (const part of parts) {
    if (/^(grad|opština|gradska opština)\s/i.test(part) || /okrug$/i.test(part) || /^(vojvodina|centralna srbija|srbija|serbia|beograd region)$/i.test(part)
      || /^\d{5}$/.test(part)) continue;
    if (!kept.some(seen => seen.toLowerCase() === part.toLowerCase())) kept.push(part);
  }
  return (kept.length ? kept.slice(0, 3) : parts.slice(0, 2)).join(', ');
}
