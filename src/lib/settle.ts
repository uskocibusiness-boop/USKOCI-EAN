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
