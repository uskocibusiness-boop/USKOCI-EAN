/**
 * Removes keys through whichever bulk method the storage offers. The installed AsyncStorage (v3, since 30.08.2026)
 * exposes `removeMany`; older versions and test doubles expose `multiRemove`. Calling a method that does not exist
 * made every account erasure reject silently, so private drafts, outboxes, photos and voice keys survived logout.
 */
export type KeyErasureStorage = {
  getAllKeys(): Promise<readonly string[]>;
  removeMany?(keys: string[]): Promise<unknown>;
  multiRemove?(keys: readonly string[]): Promise<unknown>;
  removeItem?(key: string): Promise<unknown>;
};

export async function removeStorageKeys(storage: KeyErasureStorage, keys: readonly string[]): Promise<void> {
  if (!keys.length) return;
  if (typeof storage.removeMany === 'function') { await storage.removeMany([...keys]); return; }
  if (typeof storage.multiRemove === 'function') { await storage.multiRemove(keys); return; }
  if (typeof storage.removeItem === 'function') { for (const key of keys) await storage.removeItem(key); return; }
  throw new Error('STORAGE_ERASURE_UNSUPPORTED');
}
