import { useInsertionEffect, useRef, useState } from 'react';

/**
 * The compiler-safe form of the per-render fence `const rendered = ++epoch.current` … `rendered === epoch.current` (WI-40).
 *
 * A handler drawn from `values` is current while those values are the committed ones and nothing retired them since:
 * - a change of any listed value draws a new incarnation, so a handler of an older one is refused, including A → B → A;
 * - `retire()` refuses every handler of the committed incarnation until the component commits again;
 * - a handler is current only once its render committed (an abandoned render never authorizes anything).
 *
 * Under React Compiler a component is not run again when nothing it reads changed, so "the latest render" can only mean
 * "the latest values": every prop and state value a fenced handler reads must be listed, or an older handler that closed
 * over an earlier value would be accepted again.
 */
export type DrawFence = { current: () => boolean; retire: () => void };

function changed(before: readonly unknown[], after: readonly unknown[]) {
  return before.length !== after.length || after.some((value, index) => !Object.is(value, before[index]));
}

export function useDrawFence(values: readonly unknown[]): DrawFence {
  const [drawn, setDrawn] = useState(() => ({ values }));
  let token = drawn;
  if (changed(drawn.values, values)) { token = { values }; setDrawn(token); }
  const committed = useRef<object | null>(null);
  useInsertionEffect(() => { committed.current = token; });
  // `retire` keeps one identity for the component's life, so a focus or app-state effect can list it without re-running.
  const [retire] = useState(() => () => { committed.current = null; });
  return { current: () => committed.current === token, retire };
}
