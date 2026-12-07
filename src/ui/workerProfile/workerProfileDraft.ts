import type { RadnikProfilProjekcija } from '../../contracts/projections';
import type { WorkerArea } from '../../contracts/workerAreas';

/** Read-only projection for the saved JA MOGU profile. No equipment, team,
 * availability, local unsaved inputs or command builders belong here. */
export type WorkerProfileView = Readonly<{
  workAreas?: WorkerArea[]; ime: string; grad: string; biografija: string;
  vestine: string[]; radius: string;
}>;
export function workerProfileView(profile: RadnikProfilProjekcija | null): WorkerProfileView {
  return profile ? {
    ...(profile.workAreas ? { workAreas: profile.workAreas } : {}),
    ime: profile.ime, grad: profile.grad, biografija: profile.biografija,
    vestine: [...profile.vestine], radius: String(profile.radijusKm),
  } : { ime: '', grad: '', biografija: '', vestine: [], radius: '' };
}
