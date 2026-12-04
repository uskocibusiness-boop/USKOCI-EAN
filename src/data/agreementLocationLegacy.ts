/**
 * WI-15 (Q-R44-03, O-15/O-16): the exact Dogovor address is never persisted on the phone. It lives only in the
 * memory of the open screen and every new display asks the server again (`rpc_reveal_contact`).
 *
 * Builds up to 055cfe08 wrote a revealed address under this prefix. Every launch and every local account erasure
 * removes any such key, including keys an older build writes again after a downgrade. No code may read them.
 */
import { removeStorageKeys, type KeyErasureStorage } from './storageErase';

export const LEGACY_AGREEMENT_LOCATION_PREFIX = 'uskoci:agreement-location:v1:';

export const legacyAgreementLocationKey = (accountId: string, agreementId: string) =>
  `${LEGACY_AGREEMENT_LOCATION_PREFIX}${accountId}:${agreementId}`;

type PurgeStorage = KeyErasureStorage;

/** Removes legacy exact-address keys: all of them, or only one account's. Storage failures never block the app. */
export async function purgeLegacyAgreementLocationCache(storage: PurgeStorage, accountId?: string): Promise<number> {
  const prefix = accountId ? `${LEGACY_AGREEMENT_LOCATION_PREFIX}${accountId}:` : LEGACY_AGREEMENT_LOCATION_PREFIX;
  try {
    const keys = (await storage.getAllKeys()).filter(key => key.startsWith(prefix));
    await removeStorageKeys(storage, keys);
    return keys.length;
  } catch {
    return 0;
  }
}
