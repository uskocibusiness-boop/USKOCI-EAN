import { readBuildIdentity } from './buildIdentity';
import { failure, readReceipt, record, sameId, timestamp, uuid, type ReceiptAccount } from './serverReceipt';
import { readPublicSupabaseConfig } from './publicSupabaseConfig';

export type ProviderCapacity = 'PRIVATE' | 'BUSINESS';
export type ProviderCapacityReceipt = { accountId: string; capacity: ProviderCapacity | 'UNKNOWN'; revision: number; declaredAt: string | null };
// Candidate UI only; this is not an authorization or marketplace gate.
export function providerCapacityPreviewBuilt(): boolean {
  const build = readBuildIdentity(), config = readPublicSupabaseConfig();
  return build.updateChannel === 'preview' && build.backendTarget === 'canonical'
    && !!config && new URL(config.url).hostname === 'leqcwgzvjsxugfgzdmth.supabase.co';
}
export function decodeProviderCapacity(raw: unknown, accountId: string): ProviderCapacityReceipt | null {
  const r = record(raw);
  if (!r || !sameId(r.accountId, accountId) || r.authoritative !== true || typeof r.revision !== 'number'
    || !Number.isInteger(r.revision) || r.revision < 0 || r.revision > 2147483647) return null;
  if (r.capacity === 'UNKNOWN' && r.revision === 0 && r.declaredAt === null && r.selfDeclared === false)
    return {accountId,capacity:'UNKNOWN',revision:0,declaredAt:null};
  if ((r.capacity === 'PRIVATE' || r.capacity === 'BUSINESS') && r.revision > 0 && timestamp(r.declaredAt) && r.selfDeclared === true)
    return {accountId,capacity:r.capacity,revision:r.revision,declaredAt:r.declaredAt};
  return null;
}
const errors = {
  ACCOUNT_CLOSING: 'Nalog je u postupku zatvaranja.',
  ACCOUNT_NOT_ELIGIBLE: 'Ponovo se prijavite na potvrđeni nalog.',
  PROVIDER_CAPACITY_STALE: 'Izjava je promenjena. Učitajte trenutno stanje.',
  IDEMPOTENCY_KEY_REUSED: 'Zahtev se razlikuje od prethodnog.',
};
const unavailable = () => failure('PROVIDER_CAPACITY_UNAVAILABLE','Ova funkcija trenutno nije dostupna.');
export const providerCapacityClientService = {
  read(account: ReceiptAccount, signal?: AbortSignal) {
    if (!providerCapacityPreviewBuilt()) return Promise.resolve(unavailable());
    return readReceipt({account,signal,rpc:'rpc_get_my_provider_capacity_v1',args:{},errors,
      fallback:'PROVIDER_CAPACITY_READ_FAILED',invalid:'PROVIDER_CAPACITY_INVALID',
      decode:raw=>decodeProviderCapacity(raw,account.accountId)});
  },
  declare(account: ReceiptAccount, capacity: ProviderCapacity, revision: number, key: string, signal?: AbortSignal) {
    if (!providerCapacityPreviewBuilt()) return Promise.resolve(unavailable());
    if (!uuid(key) || (capacity !== 'PRIVATE' && capacity !== 'BUSINESS') || !Number.isInteger(revision) || revision < 0)
      return Promise.resolve(failure('INVALID_PROVIDER_CAPACITY','Izaberite ispravno svojstvo.'));
    return readReceipt({account,signal,rpc:'rpc_declare_my_provider_capacity_v1',args:{p_capacity:capacity,p_expected_revision:revision,p_client_request_id:key},
      errors,write:true,fallback:'PROVIDER_CAPACITY_WRITE_UNCONFIRMED',invalid:'PROVIDER_CAPACITY_INVALID',
      decode:raw=>{const r=decodeProviderCapacity(raw,account.accountId);return r?.capacity===capacity&&r.revision===revision+1?r:null;}});
  },
};
