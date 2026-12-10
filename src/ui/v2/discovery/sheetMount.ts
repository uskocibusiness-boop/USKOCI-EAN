/**
 * The keyed native list sheet of the discovery screen across focus changes (WI-40: state advanced during render
 * instead of a ref mutated in render). Pure, so its rules are tested without a native sheet.
 */
export type SheetMount = { key: number; focused: boolean; scopeKey: string; rows: string; layout: string; reusable: boolean };
/** The keyed native sheet across focus changes. Pure: the departure's physical check is applied by `departedMount`. */
export function advanceSheetMount(previous: SheetMount, next: { focused: boolean; scopeKey: string; rows: string; layout: string }): SheetMount {
  const unchanged = previous.scopeKey === next.scopeKey && previous.rows === next.rows && previous.layout === next.layout;
  let key = previous.key, reusable = previous.reusable;
  // Returning to a mount that the departure retired, or whose rows changed while hidden, needs a fresh native sheet.
  if (!previous.focused && next.focused) { if (!(reusable && unchanged)) key += 1; }
  else if (next.focused && previous.scopeKey !== next.scopeKey) key += 1;
  // A changed-away-and-back dataset has already disturbed native cell geometry while hidden.
  if (!next.focused && !unchanged) reusable = false;
  const result = next.focused ? { key, focused: true, scopeKey: next.scopeKey, rows: next.rows, layout: next.layout, reusable }
    : { ...previous, key, focused: false, reusable };
  return result.key === previous.key && result.focused === previous.focused && result.reusable === previous.reusable
    && result.scopeKey === previous.scopeKey && result.rows === previous.rows && result.layout === previous.layout ? previous : result;
}
/** At departure a mount may survive only if it is physically settled at a non-full stop and its rows are unchanged. */
export function departedMount(current: SheetMount, settled: boolean, scopeKey: string, rows: string, layout: string): SheetMount {
  if (current.focused) return current;
  const reusable = settled && current.scopeKey === scopeKey && current.rows === rows && current.layout === layout;
  return reusable === current.reusable ? current : { ...current, reusable };
}
