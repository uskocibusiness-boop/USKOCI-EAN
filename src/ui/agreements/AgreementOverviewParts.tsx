
import { StyleSheet, TextInput, View } from 'react-native';
import { vreme } from '../../lib/vreme';
import { T } from '../Text';
import { FactArt } from '../system/FactArt';
import { Glyph } from '../system/Glyph';
import { layout } from '../system/layout';
import { ListRow } from '../system/ListRow';
import { Section } from '../system/Section';
import { InfoButton } from '../system/InfoButton';
import { Screen } from '../system/Screen';
import { StateView } from '../system/StateView';
import { Surface } from '../system/Surface';
import { field, sys } from '../system/tokens';
import { ProductHeader } from '../product/ProductDetails';
import { QuietReadState } from '../v2/QuietReadState';
import { V2Action } from '../v2/V2Action';

/**
 * The pieces of a Dogovor's overview that the route and its gallery draw the same way (composition spec 4.9, template T3): the head with
 * the work's name and where the Dogovor stands, the note for a Dogovor without a term (R02), the rows that lead elsewhere, the actions
 * (J15: what can be done is SEEN on the page, never only behind a "···"), a reported problem and the three ways on after it (R04).
 * Presentation only: every press is the route's own command, behind its own guards, and nothing here reads or writes anything.
 */

/**
 * The scroll of the overview, in the grid of every screen: 20 from the edge, 8 under the bar, 24 between one part and the next, and 24
 * under the last one before the foot. (`Screen` is the frame of every static screen; the Dogovor needs the scroll's own handle, to take a
 * person to the section a menu entry names, so it keeps the same measures here until `Screen` hands its scroll out.)
 */
export const overviewContent = { paddingHorizontal: layout.gutter, paddingTop: sys.space.sm, paddingBottom: layout.section, gap: layout.section } as const;

/** What one row of the links is: its press, and whether the screen is working (then it is grey and cannot be pressed). */
type LinkRow = { onPress: () => void; disabled?: boolean };

/**
 * The two actions that end something or report someone: red words, a quiet picture, and a part of the page of their own (the screen's
 * 24 between it and the calm actions above). Each opens its own flow with its own confirmation - the reason and the review of a
 * cancellation, the safety screen - so each keeps its arrow.
 */
export function AgreementDangerActions({ cancel, safety }: {
  /** "Otkažite Dogovor": opens the cancelling with its reason. */
  cancel?: LinkRow;
  /** "Prijavite ili blokirajte osobu": blocking and the private report to support. */
  safety?: LinkRow;
}) {
  if (!cancel && !safety) return null;
  return <View testID="agreement-danger-actions">
    {cancel ? <ListRow leading={<Glyph name="cancel" size={24} tone="danger" />} tone="danger" arrow title="Otkažite Dogovor" last={!safety} accessibilityLabel="Otkažite Dogovor"
      accessibilityHint="Otkazivanje uz razlog. Pre slanja vidite pregled." disabled={cancel.disabled} onPress={cancel.onPress} /> : null}
    {safety ? <ListRow leading={<FactArt kind="shield" size={32} muted />} tone="danger" arrow title="Prijavite ili blokirajte osobu" last
      accessibilityLabel="Prijavite ili blokirajte osobu" accessibilityHint="Blokiranje i poverljiva prijava podršci." disabled={safety.disabled} onPress={safety.onPress} /> : null}
  </View>;
}

/**
 * A problem that was reported, as the one tinted note it is (a problem is what waits for both): who reported it and when, the words that
 * were written, and one sentence - both sides read them, and a problem alone decides nobody's guilt or debt. What it changes in a Dogovor that
 * is still open - the automatic completion stops, the completion can still be confirmed, the words are kept in Poruke - is behind the "ⓘ" at the
 * end of its title (`active`), and the head of the Dogovor says the stop once. `keptFirst`: this screen holds a second description that was NOT
 * added (only the first one is stored).
 */
export function AgreementProblemNote({ mine, openedAt, narrative, active = false, keptFirst = false }: {
  mine: boolean; openedAt: string; narrative: string;
  /** The Dogovor is agreed or waiting for its confirmation. */
  active?: boolean; keptFirst?: boolean;
}) {
  return <Surface kind="note" tone="warn" testID="agreement-problem-note" style={s.problem}>
    <View style={s.noteHead}>
      <T accessibilityRole="header" variant="bodyStrong" style={[s.title, s.noteTitle]}>{mine ? 'Problem je prijavljen sa Vašeg naloga.' : 'Problem je prijavila druga strana.'}</T>
      {active ? <InfoButton title="Šta znači prijavljen problem" lines={PROBLEM_LINES} /> : null}
    </View>
    <T variant="note" tone="muted">{vreme(openedAt)}</T>
    <T variant="body" style={s.title}>{narrative}</T>
    <T variant="note" tone="muted">{keptFirst ? 'Sačuvan je prvi opis, a Vaš novi nije dodat. Za dopunu koristite Poruke.'
      : 'Opis vide oba učesnika. Prijava problema ne znači da je neko kriv.'}</T>
  </Surface>;
}

/** What a reported problem changes while the Dogovor is open: said behind the "ⓘ" of the note, once and in short lines. */
const PROBLEM_LINES = ['Automatski završetak je zaustavljen.', 'Završetak se i dalje može potvrditi.', 'Opis je sačuvan u Porukama.'] as const;

/**
 * A problem is open but its details could not be shown: an older report that this view cannot read (`legacy`: nothing to do about it), or
 * a read that did not answer (then `onRefresh` reads it again). The problem itself is certain either way: the Dogovor says it is open.
 */
export function AgreementProblemUnknown({ legacy, onRefresh, disabled = false }: {
  legacy: boolean; onRefresh?: () => void; disabled?: boolean;
}) {
  return <Surface kind="note" tone="warn" testID="agreement-problem-note" style={s.problem}>
    <T accessibilityRole="header" variant="bodyStrong" style={s.title}>Problem je prijavljen</T>
    <T variant="note" tone="muted">{legacy ? 'Detalji ranije prijavljenog problema nisu dostupni. Problem ostaje sačuvan.' : 'Detalji prijave trenutno nisu učitani.'}</T>
    {onRefresh ? <V2Action label="Osvežite detalje prijave" kind="quiet" disabled={disabled} onPress={onRefresh} /> : null}
  </Surface>;
}

/**
 * The form to report a problem in this Dogovor, in place of the row that opened it. What is written is seen by the other side in
 * Poruke - this is not the private report to support - and once an attempt was made the text is kept as it was (`kept`): only an
 * explicit refresh may let a second one go, never a silent retry with other words.
 */
export function AgreementProblemForm({ value, onChange, editable, kept, busy, canSend, onSend, onCancel, disabled = false }: {
  value: string; onChange: (value: string) => void; editable: boolean;
  /** An attempt was made: the description stays as it was and cannot be changed or called off. */
  kept: boolean; busy: boolean; canSend: boolean; onSend: () => void; onCancel: () => void; disabled?: boolean;
}) {
  return <Section title="Problem u Dogovoru">
    <View style={s.form}>
      <T variant="note" tone="muted">Opis će videti druga strana u Porukama. Ovo nije poverljiva prijava podršci.</T>
      <TextInput accessibilityLabel="Opišite problem" value={value} onChangeText={onChange} multiline maxLength={4000} editable={editable}
        placeholder="Šta je ostalo nerešeno?" placeholderTextColor={sys.color.muted} style={s.input} />
      <V2Action label={busy ? 'Čuvamo prijavu…' : kept ? 'Pošaljite ponovo' : 'Pošaljite prijavu problema'} disabled={!canSend} onPress={onSend} />
      {!kept ? <V2Action label="Odustanite od prijave problema" kind="quiet" disabled={disabled} onPress={onCancel} />
        : <T variant="note" tone="muted">Opis je sačuvan na ovom ekranu. Osvežite Dogovor pa ga pošaljite ponovo.</T>}
    </View>
  </Section>;
}

/**
 * The three ways on after a problem was reported (idea R04), so that a report is never a dead end: agree in Poruke; cancel the Dogovor
 * (with a reason and a review before sending); or report that the other side did not come, which opens support with this Dogovor
 * already chosen. Rows of the one list under their own title, each said by its title alone (what each does is spoken, J4); the cancelling is
 * the one that cannot be taken back, so its words are red. It is the ONLY place of "Otkažite Dogovor" while it stands (J1).
 */
export function AgreementProblemExits({ onMessages, onCancel, onNoShow, disabled = false }: {
  onMessages: () => void; onCancel?: () => void; onNoShow: () => void; disabled?: boolean;
}) {
  return <Section title="Šta dalje">
    <View>
      <ListRow leading={<FactArt kind="chat" size={32} />} title="Dogovorite se u Porukama" onPress={onMessages} disabled={disabled}
        accessibilityLabel="Dogovorite se u Porukama" accessibilityHint="Napišite šta je ostalo nerešeno." last={false} />
      {/* Red words are a command, but this one opens the cancelling with its reason, so it keeps the arrow of a way onward. */}
      {onCancel ? <ListRow leading={<Glyph name="cancel" size={24} tone="danger" />} tone="danger" arrow title="Otkažite Dogovor" onPress={onCancel} disabled={disabled}
        accessibilityLabel="Otkažite Dogovor" accessibilityHint="Otkazivanje uz razlog. Pre slanja vidite pregled." /> : null}
      <ListRow leading={<FactArt kind="shield" size={32} />} title="Prijavite nedolazak" onPress={onNoShow} disabled={disabled}
        accessibilityLabel="Prijavite nedolazak" accessibilityHint="Otvara podršku sa ovim Dogovorom." last />
    </View>
  </Section>;
}

/**
 * The Dogovor while it is being read, or when it could not be: the system's one state view in the frame of every opened screen
 * (template T7). Loading states only what is being checked; a failed read says what happened and has the one way forward;
 * a Dogovor the person has no access to has nothing to retry, so its way forward is back to the list.
 */
export function AgreementStatusView({ loading = false, error = false, retry, back }: { loading?: boolean; error?: boolean; retry?: () => void; back: () => void }) {
  return <Screen kind="detail" header={<ProductHeader title="Dogovor" back={back} />}>
    {loading ? <QuietReadState art="document" title="Učitavamo Dogovor…" body="Proveravamo pristup i važeće uslove." />
      : error ? <StateView kind="error" art="document" title="Dogovor nije učitan" body="Proverite internet vezu i pokušajte ponovo."
        primary={retry ? { label: 'Ponovo učitajte Dogovor', onPress: retry } : undefined} />
        : <StateView kind="error" art="document" title="Dogovor nije dostupan" body="Veza je zastarela ili nemate pristup ovom Dogovoru."
          primary={{ label: 'Nazad na Dogovore', onPress: back }} />}
  </Screen>;
}

const s = StyleSheet.create({
  title: { color: sys.color.ink },
  termNote: { gap: sys.space.xs },
  termAction: { minHeight: layout.touch, justifyContent: 'center', alignSelf: 'flex-start' },
  actionWord: { fontWeight: '600' },
  problem: { gap: sys.space.sm },
  noteHead: { flexDirection: 'row', alignItems: 'center', gap: sys.space.sm },
  noteTitle: { flexGrow: 1, flexShrink: 1 },
  form: { gap: sys.space.md },
  input: { ...field, minHeight: 100, textAlignVertical: 'top' },
  // The events open under their row, from where the row's words begin (the picture's slot and the gap after it).
  events: { paddingLeft: layout.slot + sys.space.md, paddingBottom: sys.space.md, gap: sys.space.md },
  event: { flexDirection: 'row', gap: sys.space.md },
  eventLine: { width: 2, borderRadius: sys.radius.pill, backgroundColor: sys.color.greenSoft, marginVertical: sys.space.xs },
  eventCopy: { flex: 1, gap: sys.space.xs },
});
