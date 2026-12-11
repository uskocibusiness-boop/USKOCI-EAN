/** States produced by the owned-task projection that belong in the Home carousel. */
const PREVIEW_STATES = ['OBJAVLJENA', 'CEKA_PRIJAVE', 'DELIMICNO_POPUNJENA', 'POPUNJENA'] as const;

export const isHomePreviewState = (state: string): boolean =>
  (PREVIEW_STATES as readonly string[]).includes(state);
