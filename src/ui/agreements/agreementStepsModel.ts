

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
