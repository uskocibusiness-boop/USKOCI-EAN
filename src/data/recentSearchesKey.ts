/** Private Zadaci history on this device. Each key has its own queue, shared
 * by reads, writes, explicit logout and authoritative account closure. */
const recentSearchesKey = (account: string) => `uskoci.zadaci.recent.v1.${account}`;
export const confirmedDiscoveryMapPlaceKey = (account: string) => `uskoci.zadaci.confirmed-map-place.v1.${account}`;

type SearchStorage = {
  getItem(key: string): Promise<string | null>;
  setItem(key: string, value: string): Promise<unknown>;
  removeItem(key: string): Promise<unknown>;
};
const pending = new Map<string, Promise<unknown>>();

/** Read/modify/write and logout share the same per-account disk order. A later
 * search must not overwrite an unread history or outlive its logout erasure. */
export function enqueueDiscoveryStorage<T>(key: string, operation: () => Promise<T>): Promise<T> {
  const task = (pending.get(key)?.catch(() => undefined) ?? Promise.resolve()).then(operation);
  pending.set(key, task);
  const release = () => { if (pending.get(key) === task) pending.delete(key); };
  void task.then(release, release);
  return task;
}

export function readRecentSearches(account: string, storage: SearchStorage): Promise<string | null> {
  const key = recentSearchesKey(account);
  return enqueueDiscoveryStorage(key, () => storage.getItem(key));
}

export function updateRecentSearches(account: string, storage: SearchStorage, update: (raw: string | null) => string): Promise<string> {
  const key = recentSearchesKey(account);
  return enqueueDiscoveryStorage(key, async () => {
    const value = update(await storage.getItem(key));
    await storage.setItem(key, value);
    return value;
  });
}

/** Reserve both keys before Auth can admit a new session with the same ID.
 * Rejection releases the queues without deleting anything. */
export function prepareDiscoveryErasure(account: string, storage: Pick<SearchStorage, 'removeItem'>) {
  let decide!: (confirmed: boolean) => void;
  const decision = new Promise<boolean>(resolve => { decide = resolve; });
  const removals = [recentSearchesKey(account), confirmedDiscoveryMapPlaceKey(account)].map(key =>
    enqueueDiscoveryStorage(key, async () => {
      if (await decision) await storage.removeItem(key);
    }));
  const finish = async (confirmed: boolean) => {
    decide(confirmed);
    const results = await Promise.allSettled(removals);
    if (results.some(result => result.status === 'rejected')) throw new Error('DISCOVERY_ERASURE_FAILED');
  };
  return { confirm: () => finish(true), cancel: () => finish(false) };
}
