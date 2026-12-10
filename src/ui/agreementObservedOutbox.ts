/** WI-40: the chat's receipt bookkeeping as a pure step (it was a ref mutated during render). */
export type ObservedOutbox = { owner: unknown; hydrated: boolean; voiceOwner: unknown; voiceHydrated: boolean;
  historical: ReadonlySet<string>; canonical: ReadonlySet<string> };
const sameSet = (a: ReadonlySet<string>, b: ReadonlySet<string>) => a.size === b.size && [...a].every(key => b.has(key));
/**
 * Confirmed receipts have no chronological timestamp. Hydrated receipts and already observed canonical rows must never
 * reappear at the end of an older server window; newly confirmed sends still show until their first exact canonical read.
 * Bookkeeping stays bounded by the outbox. Pure: returns `previous` itself when nothing changed.
 */
export function observeOutbox(previous: ObservedOutbox, input: { owner: unknown; ready: boolean; confirmed: readonly string[];
  voiceOwner: unknown; voiceReady: boolean; voiceConfirmed: readonly string[]; current: ReadonlySet<string>; canonical: readonly string[] }): ObservedOutbox {
  let { hydrated, voiceHydrated } = previous;
  let historical = new Set(previous.historical), canonical = new Set(previous.canonical);
  if (previous.owner !== input.owner) { hydrated = false; historical = new Set(); canonical = new Set(); }
  if (input.ready && !hydrated) { hydrated = true; for (const key of input.confirmed) historical.add(key); }
  if (previous.voiceOwner !== input.voiceOwner) voiceHydrated = false;
  if (input.voiceReady && !voiceHydrated) { voiceHydrated = true; for (const key of input.voiceConfirmed) historical.add(key); }
  for (const key of [...historical]) if (!input.current.has(key)) historical.delete(key);
  for (const key of [...canonical]) if (!input.current.has(key)) canonical.delete(key);
  for (const key of input.canonical) canonical.add(key);
  if (previous.owner === input.owner && previous.voiceOwner === input.voiceOwner && previous.hydrated === hydrated
    && previous.voiceHydrated === voiceHydrated && sameSet(previous.historical, historical) && sameSet(previous.canonical, canonical)) return previous;
  return { owner: input.owner, hydrated, voiceOwner: input.voiceOwner, voiceHydrated, historical, canonical };
}
