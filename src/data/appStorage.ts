import NativeStorage from '@react-native-async-storage/async-storage';
import { APP_BACKEND_STORAGE_PREFIX, backendPersistenceScope } from './backendPersistence';
import { readPublicSupabaseConfig } from './publicSupabaseConfig';

type NativeAppStorage = {
  getItem(key: string): Promise<string | null>;
  setItem(key: string, value: string): Promise<unknown>;
  removeItem(key: string): Promise<unknown>;
  getAllKeys?(): Promise<readonly string[]>;
  removeMany?(keys: string[]): Promise<unknown>;
  multiRemove?(keys: readonly string[]): Promise<unknown>;
};

/** All persisted application state, including injected journals and logout
 * erasure, shares this seam. There is deliberately no cross-project fallback
 * or migration. Auth uses its explicit SDK-compatible project key separately. */
export function createBackendAppStorage(native: NativeAppStorage, url: string | null) {
  const scope = url === null ? null : backendPersistenceScope(url);
  const prefix = () => {
    if (!scope) throw new Error('SUPABASE_CONFIGURATION_INVALID');
    return scope.applicationPrefix;
  };
  const physicalKey = (key: string) => prefix() + key;
  const removeMany = async (keys: readonly string[]): Promise<void> => {
    const physical = keys.map(physicalKey);
    if (!physical.length) return;
    if (native.removeMany) { await native.removeMany(physical); return; }
    if (native.multiRemove) { await native.multiRemove(physical); return; }
    for (const key of physical) await native.removeItem(key);
  };
  return {
    getItem: (key: string): Promise<string | null> => native.getItem(physicalKey(key)),
    async setItem(key: string, value: string): Promise<void> { await native.setItem(physicalKey(key), value); },
    async removeItem(key: string): Promise<void> { await native.removeItem(physicalKey(key)); },
    async getAllKeys(): Promise<readonly string[]> {
      const owned = prefix();
      if (!native.getAllKeys) throw new Error('STORAGE_ENUMERATION_UNSUPPORTED');
      const keys = await native.getAllKeys();
      return owned ? keys.filter(key => key.startsWith(owned)).map(key => key.slice(owned.length))
        : keys.filter(key => !key.startsWith(APP_BACKEND_STORAGE_PREFIX));
    },
    removeMany,
    multiRemove: removeMany,
  };
}

// Capture once: asynchronous old work must never change namespace mid-flight.
const appStorage = createBackendAppStorage(NativeStorage, readPublicSupabaseConfig()?.url ?? null);
export default appStorage;
