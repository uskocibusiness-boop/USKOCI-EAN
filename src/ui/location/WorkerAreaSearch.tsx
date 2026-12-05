import { attempt, attemptNow } from '../../lib/settle';
import { useDrawFence } from '../../hooks/useDrawFence';
import { useCallback, useEffect, useRef, useState } from 'react';
import { useFocusEffect } from 'expo-router';
import { Linking, View } from 'react-native';
import type { CoarsePosition } from '../../contracts/location';
import type { createConfiguredLocationResolver } from '../../data/configuredLocationResolver';
import { createProductionLocationResolver } from '../../data/productionLocationResolver';
import { V2Action } from '../v2/V2Action';
import { T } from '../Text';
import { displayedPinPosition } from './ResolvedPinMap.types';
import { locationStyles as s } from './LocationControls';
import { useSyncRef } from '../../hooks/useSyncRef';

type CoarseCandidate = Readonly<{ label: string; position: CoarsePosition }>;
/** A quiet action keeps to its own width under the search, as the location screens have always drawn it. */
const quietStart = { alignSelf: 'flex-start' } as const;
type Lookup = { status: 'IDLE' | 'LOADING' | 'PROVIDER_ACTIVATION_BLOCKED' | 'INVALID_QUERY' | 'UNAVAILABLE' | 'RATE_LIMITED' }
  | { status: 'PROPOSALS'; candidates: readonly CoarseCandidate[] };
type Props = { city: string; countryCode: string; scopeKey: string; disabled: boolean;
  resolver?: Pick<ReturnType<typeof createConfiguredLocationResolver>, 'search' | 'cancel'>; onChoose: (position: CoarsePosition) => void };

/** The lookup a search result shows: precise coordinates and provider metadata are dropped before any state/UI update. */
function coarseLookup(result: Awaited<ReturnType<NonNullable<Props['resolver']>['search']>>, countryCode: string): Lookup {
  if (result.status !== 'PROPOSALS') return { status: result.status === 'CANCELLED' ? 'IDLE' : result.status };
  const coarse: CoarseCandidate[] = [];
  for (const candidate of result.candidates) {
    const position = displayedPinPosition(candidate.position, true);
    if (candidate.countryCode !== countryCode || !position) return { status: 'UNAVAILABLE' };
    coarse.push({ label: candidate.label, position });
  }
  return { status: 'PROPOSALS', candidates: coarse };
}
/** Public city lookup only. Precise candidate coordinates never enter Worker state. */
export function WorkerAreaSearch(props: Props) {
  return <ScopedAreaSearch key={JSON.stringify([props.scopeKey, props.countryCode, props.city])} {...props} />;
}
function ScopedAreaSearch({ city, countryCode, scopeKey, disabled, resolver: injectedResolver, onChoose }: Props) {
  const [productionResolver] = useState(() => createProductionLocationResolver());
  const resolver = injectedResolver ?? productionResolver;
  const [lookup, setLookup] = useState<Lookup>({ status: 'IDLE' });
  const [focused, setFocused] = useState(false);
  const alive = useRef(true), focus = useRef(false), requestEpoch = useRef(0);
  const currentDisabled = useRef(disabled); useSyncRef(currentDisabled, disabled);
  // A press belongs to the values it was drawn from (WI-40: `useDrawFence` instead of a counter bumped in every render).
  const fence = useDrawFence([lookup, focused, disabled, city, countryCode, scopeKey, resolver, onChoose]), retireDrawn = fence.retire;
  useEffect(() => { alive.current = true; return () => { alive.current = false; }; }, []);
  useFocusEffect(useCallback(() => {
    focus.current = true; setFocused(true);
    return () => {
      focus.current = false; requestEpoch.current++; retireDrawn(); resolver.cancel();
      setFocused(false); setLookup({ status: 'IDLE' });
    };
  }, [resolver, retireDrawn]));
  useEffect(() => {
    if (disabled) { requestEpoch.current++; resolver.cancel(); setLookup({ status: 'IDLE' }); }
  }, [disabled, resolver]);
  const owns = () => alive.current && focus.current && !currentDisabled.current && fence.current();
  const retire = () => { requestEpoch.current++; retireDrawn(); resolver.cancel(); setLookup({ status: 'IDLE' }); };
  const search = async () => {
    if (!owns() || lookup.status === 'LOADING') return;
    retire(); setLookup({ status: 'LOADING' });
    const epoch = requestEpoch.current;
    const ownsRequest = () => alive.current && focus.current && !currentDisabled.current && epoch === requestEpoch.current;
    // No private address input, point metadata or radius is sent to the proxy.
    const read = await attempt(() => resolver.search({ text: city, countryCode, scopeKey }));
    if (!ownsRequest()) return;
    // A failed read or a candidate that cannot be shown coarsely is UNAVAILABLE, exactly as the inline try/catch was (WI-40).
    const next = read.threw ? null : attemptNow(() => coarseLookup(read.value, countryCode));
    setLookup(next && !next.threw ? next.value : { status: 'UNAVAILABLE' });
  };
  const select = (candidate: CoarseCandidate) => {
    if (!owns()) return;
    retire(); onChoose(candidate.position);
  };
  return <View style={s.section}>
    <V2Action label={lookup.status === 'LOADING' ? 'Tražimo područje…' : lookup.status === 'UNAVAILABLE' ? 'Ponovite pretragu područja' : 'Pronađite područje za uneti grad'}
      kind="secondary" loading={lookup.status === 'LOADING'} disabled={disabled || !focused || !city.trim() || !countryCode || lookup.status === 'LOADING'} onPress={search} />
    {lookup.status === 'LOADING' ? <T variant="meta" accessibilityLiveRegion="polite">Tražimo predloge za grad ili mesto rada…</T> : null}
    {lookup.status === 'PROVIDER_ACTIVATION_BLOCKED' ? <T variant="meta" accessibilityLiveRegion="polite">Pretraga područja još nije aktivirana. Približnu tačku možete izabrati na mapi.</T> : null}
    {lookup.status === 'UNAVAILABLE' ? <T variant="meta" accessibilityRole="alert">Predlozi područja trenutno nisu dostupni. Pokušajte ponovo ili označite područje na mapi.</T> : null}
    {lookup.status === 'RATE_LIMITED' ? <T variant="meta" accessibilityRole="alert">Previše pretraga za kratko vreme. Sačekajte pa pokušajte ponovo ili označite područje na mapi.</T> : null}
    {lookup.status === 'INVALID_QUERY' ? <T variant="meta" accessibilityRole="alert">Unesite grad ili mesto rada i proverite državu.</T> : null}
    {lookup.status === 'PROPOSALS' && lookup.candidates.length === 0 ? <T variant="meta" accessibilityLiveRegion="polite">Nema predloga za uneti grad. Proverite naziv ili označite područje na mapi.</T> : null}
    {lookup.status === 'PROPOSALS' ? <T variant="meta" accessibilityRole="link"
      onPress={() => { void Linking.openURL('https://locationiq.com/attribution').catch(() => {}); }}>Pretraga: LocationIQ · izvori podataka</T> : null}
    {lookup.status === 'PROPOSALS' ? lookup.candidates.map((candidate, index) => <V2Action key={index}
      label={`Izaberite područje: ${candidate.label}`} kind="quiet" style={quietStart} disabled={disabled || !focused} onPress={() => select(candidate)} />) : null}
    {lookup.status !== 'IDLE' ? <V2Action label="Otkažite pretragu područja" kind="quiet" style={quietStart} disabled={disabled || !focused}
      onPress={() => { if (owns()) retire(); }} /> : null}
  </View>;
}
