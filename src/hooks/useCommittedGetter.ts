import { useInsertionEffect, useState } from 'react';

/**
 * A stable getter of the latest committed `value` (WI-40): the compiler-safe form of `const latest = useRef(value);
 * latest.current = value;` for objects that are created once (a PanResponder, a controller, a store) and ask for the value later.
 * The getter keeps one identity for the component's life, so it can be handed to such an object while drawing; the value is
 * written in an insertion effect, before any layout effect or event of that commit, so an abandoned render never publishes one.
 */
export function useCommittedGetter<T>(value: T): () => T {
  const [box] = useState(() => {
    let committed = value;
    return { get: () => committed, set: (next: T) => { committed = next; } };
  });
  useInsertionEffect(() => { box.set(value); });
  return box.get;
}
