/**
 * Where an account's recent searches of Zadaci live on this phone (U4 of the owner-approved plan). The search keeps them per account;
 * the local sign-out forgets them (the owner, 8 Oct 2026: "Samo napred" to "they are removed when you sign out").
 */
export const recentSearchesKey = (account: string) => `uskoci.zadaci.recent.v1.${account}`;

type SearchStorage = {
  getItem(key: string): Promise<string | null>;
  setItem(key: string, value: string): Promise<unknown>;
  removeItem(key: string): Promise<unknown>;
};
const pending = new Map<string, Promise<unknown>>();

/** Read/modify/write and logout share the same per-account disk order. A later
 * search must not overwrite an unread history or outlive its logout erasure. */
function enqueue<T>(account: string, operation: () => Promise<T>): Promise<T> {
  const key = recentSearchesKey(account);
  const task = (pending.get(key)?.catch(() => undefined) ?? Promise.resolve()).then(operation);
  pending.set(key, task);
  const release = () => { if (pending.get(key) === task) pending.delete(key); };
  void task.then(release, release);
  return task;
}

export function readRecentSearches(account: string, storage: SearchStorage): Promise<string | null> {
  return enqueue(account, () => storage.getItem(recentSearchesKey(account)));
}

export function updateRecentSearches(account: string, storage: SearchStorage, update: (raw: string | null) => string): Promise<string> {
  return enqueue(account, async () => {
    const key = recentSearchesKey(account), value = update(await storage.getItem(key));
    await storage.setItem(key, value);
    return value;
  });
}

/** Capture the old session's boundary before Auth emits signed-out. New reads
 * and searches wait behind it, so a late Auth response erases only old history.
 * A refused logout releases the queue without deleting anything. */
export function prepareRecentSearchesErasure(account: string, storage: SearchStorage) {
  let decide: (confirmed: boolean) => void = () => {};
  const decision = new Promise<boolean>(resolve => { decide = resolve; });
  const task = enqueue(account, async () => {
    if (await decision) await storage.removeItem(recentSearchesKey(account));
  });
  return {
    confirm: () => { decide(true); return task; },
    cancel: () => { decide(false); return task; },
  };
}
