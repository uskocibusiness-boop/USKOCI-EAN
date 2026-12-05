/**
 * `try … finally` for handlers written inside components and hooks. React Compiler 1.0 cannot lower a `finally`
 * clause in a component body, and one such handler made it skip the whole component (WI-40). These keep the exact
 * semantics: `after` runs once whether `work` returns, throws or rejects, and the outcome passes through unchanged.
 */
export async function settle<T>(work: () => Promise<T>, after: () => void): Promise<T> {
  try { return await work(); } finally { after(); }
}
export function settleSync<T>(work: () => T, after: () => void): T {
  try { return work(); } finally { after(); }
}
/** `try … catch` as a value, for the same reason: the handler then branches on the outcome outside any `try`. */
export type Attempt<T> = { threw: false; value: T } | { threw: true; error: unknown };
export async function attempt<T>(work: () => Promise<T>): Promise<Attempt<T>> {
  try { return { threw: false, value: await work() }; } catch (error) { return { threw: true, error }; }
}
/** Synchronous `try … catch` that only reports whether `work` finished without throwing. */
export function attemptSync(work: () => void): boolean {
  try { work(); return true; } catch { return false; }
}
/**
 * `Promise.race` of `work()` against a timer that rejects with `timeout()` after `ms`; the timer is cleared however the
 * race ends. The same order as the inline form it replaces: `work()` starts first, then the timer.
 */
export async function withDeadline<T>(work: () => Promise<T>, ms: number, timeout: () => Error): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  try {
    return await Promise.race([work(), new Promise<never>((_, reject) => { timer = setTimeout(() => reject(timeout()), ms); })]);
  } finally { if (timer !== undefined) clearTimeout(timer); }
}
/** Synchronous `try … catch` as a value: the caller branches (or rethrows) outside any `try`. */
export function attemptNow<T>(work: () => T): Attempt<T> {
  try { return { threw: false, value: work() }; } catch (error) { return { threw: true, error }; }
}
