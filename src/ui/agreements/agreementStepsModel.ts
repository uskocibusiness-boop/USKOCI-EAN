
import { sys } from '../system/tokens';

/**
 * The step bar of a Dogovor (plan 2.6), computed from where the Dogovor STANDS, never from its history: the history of a
 * Dogovor holds one event ("Dogovor je sklopljen"), so a bar built from it would always stand at the start.
 *
 *   Dogovoreno -> Gotovo -> Potvrđeno -> Ocena
 *
 * A step that is behind is `done` (a green check), the one the Dogovor is at is `current` (a filled green dot), the ones ahead are
 * `upcoming` (a grey outline). A cancelled Dogovor reached no step the data can name, so the whole bar is `cancelled` (grey).
 */
export type StepKey = 'agreed' | 'done' | 'confirmed' | 'rated';
export type StepStatus = 'done' | 'current' | 'upcoming' | 'cancelled';
export type OwnRating = 'DUE' | 'GIVEN' | 'CLOSED' | 'UNKNOWN' | 'NOT_APPLICABLE';
export type AgreementStep = { key: StepKey; label: string; status: StepStatus };

/**
 * The words of the four steps: one short word each, so that the bar stands in one row at the owner's phone and text size and a label is
 * never broken in the middle of a word (phone, 2026-10-08: "Dogovore / no", "Zadatak je / gotov"). "Gotovo" is the worker's report that
 * the work is done; the button that says it is "Zadatak je gotov" (the requester's is "Potvrdite završetak", of which "Potvrđeno" is the result).
 */
export const STEP_LABELS: Readonly<Record<StepKey, string>> = {
  agreed: 'Dogovoreno', done: 'Gotovo', confirmed: 'Potvrđeno', rated: 'Ocena',
};

/** The drawn mark of a step, in dp, and the least air between two labels when the four stand side by side. */
export const STEP_MARK = 24;
export const STEP_GAP = sys.space.md;
/** The size a label is written at, before the person's text scale. */
export const STEP_LABEL_SIZE = sys.type.meta.fontSize as number;
