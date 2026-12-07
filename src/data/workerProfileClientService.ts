import type { AzurirajProfilKomanda, Ishod, Izvor } from './ports';
import { sesijaSada } from '../store/sesija';
import { failure, readOwnedResult, record, sameId, uuid, type ReceiptAccount, type ReceiptOptions } from './serverReceipt';
import { supabaseKlijent } from './supabaseClient';

type WorkerProfileClientService = Pick<Izvor, 'azurirajRadnikProfil'>;
const inFlight = new Set<string>();
const COPY: Readonly<Record<string, string>> = {
  AUTH_REQUIRED: 'Prijavite se da izmenite profil.',
  DISPLAY_NAME_REQUIRED: 'Unesite ime pre završetka profila.',
  CITY_REQUIRED: 'Unesite mesto rada pre završetka profila.',
  SKILL_REQUIRED: 'Unesite bar jednu veštinu pre završetka profila.',
  PROFILE_NOT_ACTIVATABLE: 'Profil trenutno ne može da se aktivira.',
  PROFILE_NOT_FOUND: 'Profil nije pronađen. Osvežite prikaz.',
  NOT_WORKER_PROFILE_OWNER: 'Nalog je promenjen. Ponovo otvorite profil.',
  V2_FACT_TYPE_INVALID: 'Unesite najviše 50 stavki u svaku listu.',
  V2_FACT_ARRAY_ITEM_INVALID: 'Svaka stavka mora imati tekst do 500 znakova.',
  V2_FACT_VALUE_REQUIRED: 'Unesite ispravne podatke profila.',
};

function profileRow(raw: unknown, account: string, expectedId?: string): { id: string } | null {
  const row = record(raw);
  if (!row || !uuid(row.id) || !sameId(row.account_id, account) || row.kind !== 'WORKER' ||
      (expectedId && !sameId(row.id, expectedId))) return null;
  return { id: row.id };
}

/** Owned personal-name synchronization only. Service changes use signed review. */
export const workerProfileClientService: WorkerProfileClientService = {
  /** Compatibility name for the personal-profile one-name synchronization.
   * Never create a worker profile or edit its service/profile facts here. */
  async azurirajRadnikProfil(k: AzurirajProfilKomanda): Promise<Ishod<null>> {
    const owner = sesijaSada();
    if (!owner.user) return failure('AUTH_REQUIRED', COPY.AUTH_REQUIRED);
    const account: ReceiptAccount = { accountId: owner.user.id, accountRevision: owner.accountRevision };
    const lock = `${account.accountId}:${account.accountRevision}`;
    if (inFlight.has(lock)) return failure('PROFILE_BUSY', 'Prethodno čuvanje profila se još obrađuje.');
    const input = record(k);
    if (!input || Object.keys(input).some(key => !['ime','grad','biografija','vestine','alati','vozila','licence','dostupanOdmah','radijusKm','kapacitetTima','capacityRevision','zavrsi'].includes(key))) {
      return failure('PROFILE_INPUT_INVALID', 'Podaci profila nisu ispravni.');
    }
    if (input.alati !== undefined || input.vozila !== undefined || input.licence !== undefined) {
      return failure('WORKER_EQUIPMENT_RETIRED', 'Ovi podaci se više ne uređuju kao posebne stavke radnog profila.');
    }
    if (input.grad !== undefined || input.radijusKm !== undefined) {
      return failure('PROFILE_LOCATION_REQUIRES_REVIEW', 'Područje rada menjajte kroz razgovor JA MOGU.');
    }
    if (input.dostupanOdmah !== undefined) {
      return failure('PROFILE_AVAILABILITY_REQUIRES_REVIEW', 'Stalna dostupnost više nije deo radnog profila.');
    }
    if (input.kapacitetTima !== undefined || input.capacityRevision !== undefined) {
      return failure('PROFILE_CAPACITY_REQUIRES_REVIEW', 'Stalni kapacitet tima više nije deo radnog profila.');
    }
    if (input.zavrsi === true) {
      return failure('PROFILE_ACTIVATION_REQUIRES_REVIEW', 'Profil se aktivira potvrdom u razgovoru JA MOGU.');
    }
    if (input.biografija !== undefined || input.vestine !== undefined) {
      return failure('PROFILE_FIELDS_REQUIRE_REVIEW', 'Opis i usluge menjajte kroz razgovor JA MOGU.');
    }
    if (input.zavrsi !== undefined && input.zavrsi !== false) {
      return failure('PROFILE_INPUT_INVALID', 'Radnja profila nije ispravna.');
    }
    const name = input.ime;
    if (typeof name !== 'string' || !name.trim()) {
      return failure('PROFILE_INPUT_INVALID', 'Unesite ime.');
    }
    inFlight.add(lock);
    async function run<T>(options: Omit<ReceiptOptions<T>, 'errors'> & { request: () => PromiseLike<unknown> }): Promise<Ishod<T>> {
      const result = await readOwnedResult({ ...options, errors: COPY, account });
      if (!result.ok && result.kod === 'AUTH_ACCOUNT_CHANGED') {
        return failure(result.kod, 'Nalog je promenjen. Ponovo otvorite profil.');
      }
      return result;
    }
    try {
      const supabase = supabaseKlijent();
      const authenticated = await run({ request: () => supabase.auth.getUser(), fallback: 'AUTH_REQUIRED', invalid: 'AUTH_ACCOUNT_CHANGED',
        decode: raw => sameId(record(record(raw)?.user)?.id, account.accountId) ? true : null });
      if (!authenticated.ok) return authenticated.kod === 'AUTH_REQUIRED' ? failure('AUTH_REQUIRED', COPY.AUTH_REQUIRED) : authenticated;
      const existing = await run({
        request: () => supabase.from('app_profiles').select('id,account_id,kind')
          .eq('account_id', account.accountId).eq('kind', 'WORKER').maybeSingle(),
        fallback: 'PROFILE_READ_FAILED', invalid: 'PROFILE_INVALID_RESPONSE',
        decode: raw => {
          if (raw === null) return { profile: null };
          const profile = profileRow(raw, account.accountId);
          return profile ? { profile } : null;
        },
      });
      if (!existing.ok) return existing;
      const profileId = existing.podatak.profile?.id;
      if (!profileId) return failure('PROFILE_NOT_FOUND', COPY.PROFILE_NOT_FOUND);
      const updated = await run({
        request: () => supabase.from('app_profiles').update({ display_name: name }).eq('id', profileId)
          .eq('account_id', account.accountId).eq('kind', 'WORKER').select('id,account_id,kind').single(),
        fallback: 'PROFILE_UPDATE_FAILED', invalid: 'PROFILE_INVALID_RESPONSE', write: true,
        decode: raw => profileRow(raw, account.accountId, profileId),
      });
      if (!updated.ok) return updated;
      return { ok: true, podatak: null };
    } catch {
      if (sesijaSada().user?.id !== account.accountId || sesijaSada().accountRevision !== account.accountRevision) {
        return failure('AUTH_ACCOUNT_CHANGED', 'Nalog je promenjen. Ponovo otvorite profil.');
      }
      return failure('PROFILE_UPDATE_FAILED', 'Ishod čuvanja nije potvrđen. Osvežite profil pre ponovnog pokušaja.');
    } finally { inFlight.delete(lock); }
  },
};
