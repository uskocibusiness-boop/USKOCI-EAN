import type { RadnikProfilProjekcija } from '../contracts/projections';
import { decodeWorkerAreas } from '../contracts/workerAreas';
import { record, sameId, uuid } from './serverReceipt';

/**
 * The owned saved-profile screen is not a signed AI review or application snapshot.
 * Only active product facts are projected. V1 RPCs may still include historical
 * equipment, team capacity and availability; these cannot affect this read.
 * Preserve ownership, role, active-fact validation and null/invalid distinction.
 */
export function decodeOwnedWorkerProfile(raw: unknown, accountId: string): { profile: RadnikProfilProjekcija | null } | null {
  if (raw === null) return { profile: null };
  const data = record(raw);
  if (!data || !uuid(data.id) || !sameId(data.account_id, accountId) || data.kind !== 'WORKER'
    || !['DRAFT', 'ACTIVE', 'SUSPENDED'].includes(String(data.profile_status))
    || typeof data.radius_km !== 'number' || !Number.isInteger(data.radius_km) || data.radius_km < 1 || data.radius_km > 200
    || !['display_name', 'city', 'bio'].every(key => data[key] === null || typeof data[key] === 'string')
    || !Array.isArray(data.skills) || !data.skills.every((item: unknown) => typeof item === 'string')) return null;
  const workAreas = Object.hasOwn(data, 'work_areas') ? decodeWorkerAreas(data.work_areas) : undefined;
  if (workAreas === null) return null;
  return { profile: {
    ...(workAreas ? { workAreas } : {}), id: data.id,
    ime: data.display_name as string ?? '', grad: data.city as string ?? '',
    biografija: data.bio as string ?? '', vestine: [...data.skills] as string[],
    stanje: data.profile_status as RadnikProfilProjekcija['stanje'], radijusKm: data.radius_km,
  } };
}
