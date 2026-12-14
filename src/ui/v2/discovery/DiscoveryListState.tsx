import { StyleSheet, View } from 'react-native';
import { StateView } from '../../system/StateView';
import { sys } from '../../system/tokens';
import { SkeletonList } from '../../system/Skeleton';
import type { ReadFailureReason } from '../../../data/readFailure';

/**
 * What the list of Zadaci says when it has no cards to show, in one place (composition spec 2026-10-07, T7): reading, not read, nothing here,
 * nothing for these conditions, nothing at all. Every state has a sentence and a way on, with no machine
 * words, no "server". The map and the list always show every published task (owner, 2026-10-07), so an empty list is never about the
 * person's profile in ordinary map/list mode; the explicit 'Za mene' filter ALSO depends on confirmed offered work and matching eligibility.
 *
 * - `loading`   the first read is on its way: say what is being checked without drawing task-shaped placeholders.
 * - `error`     the read did not come back: one way on, to try again.
 * - `place`     the map's own area or one point leaves nothing, and the tasks are elsewhere on the map: one move, or one tap, away.
 * - `filtered`  the conditions leave nothing: edit the current choice or take it away.
 * - `forMe`     "Za mene" leaves nothing: say what it looks at, and the way back to every task.
 * - `none`      nobody has published a task: read again, or publish one. A full-screen first encounter uses the hero; the map's sheet uses the
 *               compact state so the explanation and next actions fit above the navigation without taking the map away.
 */
export type DiscoveryListStateKind =
  | { kind: 'loading' }
  | { kind: 'error'; onRetry: () => void; errorReason?: ReadFailureReason }
  | { kind: 'place'; point: boolean; onShowAll: () => void }
  | { kind: 'filtered'; remote?: boolean; onsite?: boolean; onClear: () => void; onEdit?: () => void }
  | { kind: 'forMe'; onShowAll: () => void; onWorkProfile?: () => void }
  | { kind: 'none'; onRefresh: () => void; onNew?: () => void };

export const LIST_STATE_WORDS = {
  loading: 'Učitavamo zadatke…',
  error: 'Ne možemo da učitamo zadatke',
  errorBody: 'Zadaci trenutno nisu dostupni. Pokušajte ponovo za trenutak.',
  retry: 'Pokušajte ponovo',
  showAll: 'Prikažite sve zadatke',
  pointTitle: 'Nema zadataka na ovom mestu', pointBody: 'Pomerite mapu ili prikažite sve zadatke.',
  areaTitle: 'Nema zadataka u ovoj oblasti', areaBody: 'Umanjite mapu ili je pomerite da vidite zadatke u okolini.',
  filteredTitle: 'Nema zadataka za ovaj izbor', filteredBody: 'Probajte kraći naziv ili promenite filtere.', editFilters: 'Izmenite filtere',
  remoteTitle: 'Nema zadataka na daljinu', remoteBody: 'Nijedan zadatak na daljinu ne odgovara ovim uslovima.',
  onsiteTitle: 'Nema zadataka na lokaciji', onsiteBody: 'Zadaci na daljinu nisu na mapi. Prikažite ih zajedno sa ostalima.', showBoth: 'Prikažite i zadatke na daljinu',
  forMeTitle: 'Za sada nema zadataka za Vas', forMeBody: 'Gledamo usluge koje ste potvrdili, način rada i područje za zadatke na lokaciji. Ako ste upravo uredili radni profil, proverite da li su izmene sačuvane.',
  forMeEdit: 'Otvorite radni profil',
  noneTitle: 'Još niko nije tražio pomoć', noneBody: 'Čim neko objavi zadatak, pojaviće se ovde i na mapi.',
  refresh: 'Osvežite', publish: 'Objavi zadatak',
} as const;

const ERROR_BODY: Readonly<Record<ReadFailureReason, string>> = {
  AUTH_REQUIRED: 'Vaša prijava nije potvrđena. Pokušajte ponovo; ako se problem nastavi, prijavite se ponovo.',
  FORBIDDEN: 'Ovaj prikaz trenutno nije dostupan Vašem nalogu. Pristup možete ponovo proveriti.',
  CONTRACT: 'Zadaci trenutno ne mogu da se prikažu. Pokušajte ponovo za trenutak.',
  NETWORK: 'Veza nije uspostavljena. Proverite internet vezu i pokušajte ponovo.',
  TIMEOUT: 'Učitavanje traje duže nego što je očekivano. Pokušajte ponovo.',
  UNAVAILABLE: LIST_STATE_WORDS.errorBody,
};

export function DiscoveryListState({ state, clearAllLabel, compact = false }: {
  state: DiscoveryListStateKind;
  /** The one label of "take every condition away", shared with the search panel's foot. */
  clearAllLabel: string;
  compact?: boolean;
}) {
  const w = LIST_STATE_WORDS;
  switch (state.kind) {
    // The shape of the cards that are coming, where they will stand, so nothing jumps when they arrive (owner, 26.11.2026).
    case 'loading': return <View testID="discovery-list-reading" style={s.reading}>
      <SkeletonList variant="record" count={compact ? 1 : 3} foot label={w.loading} />
    </View>;
    case 'error': return <StateView compact={compact} kind="error" art="tasks" title={w.error}
      body={state.errorReason && Object.prototype.hasOwnProperty.call(ERROR_BODY, state.errorReason) ? ERROR_BODY[state.errorReason] : w.errorBody}
      primary={{ label: w.retry, onPress: state.onRetry }} />;
    case 'place': return <StateView compact={compact} art="map" title={state.point ? w.pointTitle : w.areaTitle} body={state.point ? w.pointBody : w.areaBody}
      primary={{ label: w.showAll, onPress: state.onShowAll }} />;
    case 'filtered': return state.onsite
      ? <StateView compact={compact} art="map" title={w.onsiteTitle} body={w.onsiteBody} primary={{ label: w.showBoth, onPress: state.onClear }} />
      : <StateView compact={compact} art={state.remote ? 'remote' : 'map'}
        title={state.remote ? w.remoteTitle : w.filteredTitle} body={state.remote ? w.remoteBody : w.filteredBody}
        primary={state.onEdit ? { label: w.editFilters, onPress: state.onEdit } : { label: clearAllLabel, onPress: state.onClear }}
        quiet={state.onEdit ? { label: clearAllLabel, onPress: state.onClear } : undefined} />;
    case 'forMe': return <StateView compact={compact} art="tasks" title={w.forMeTitle} body={w.forMeBody}
      primary={{ label: w.showAll, onPress: state.onShowAll }}
      quiet={state.onWorkProfile ? { label: w.forMeEdit, onPress: state.onWorkProfile } : undefined} />;
    case 'none': return <StateView compact={compact} hero={!compact} art={compact ? null : 'map'} title={w.noneTitle} body={w.noneBody} primary={{ label: w.refresh, onPress: state.onRefresh }}
      quiet={state.onNew ? { label: w.publish, onPress: state.onNew } : undefined} />;
  }
}

const s = StyleSheet.create({
  reading: { paddingTop: sys.space.xs },
});
