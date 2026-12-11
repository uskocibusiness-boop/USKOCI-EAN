import { useState } from 'react';

export type EmptyDescriptor = { kind: 'place'; point: boolean } | { kind: 'forMe' | 'filtered' | 'none' };

const sameEmpty = (a: EmptyDescriptor | null, b: EmptyDescriptor | null) => a === b
  || (!!a && !!b && a.kind === b.kind && (a.kind !== 'place' || (b.kind === 'place' && a.point === b.point)));

/** Keep only a settled, committed empty picture for the same search while its replacement reads. */
export function useConfirmedEmpty(key: string, candidate: EmptyDescriptor | null, canConfirm: boolean, refreshing: boolean): EmptyDescriptor | null {
  const [confirmed, setConfirmed] = useState<{ key: string; value: EmptyDescriptor | null }>({ key, value: null });
  if (canConfirm && (confirmed.key !== key || !sameEmpty(confirmed.value, candidate))) {
    // React discards this render-phase adjustment if the list render never commits.
    setConfirmed({ key, value: candidate });
  }
  return refreshing && confirmed.key === key ? confirmed.value : null;
}
