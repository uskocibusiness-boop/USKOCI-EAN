import { useInsertionEffect } from 'react';

/**
 * Keeps `ref.current` equal to the latest committed `value` for handlers, timers and effects (WI-40). The write happens
 * in an insertion effect, before any layout effect or event of that commit, instead of during render, where an
 * abandoned or repeated render could publish a value that never reached the screen and the compiler would skip the component.
 */
export function useSyncRef<T>(ref: { current: T }, value: T): void {
  useInsertionEffect(() => { ref.current = value; });
}
