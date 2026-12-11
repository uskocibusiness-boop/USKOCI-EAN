import type { StanjeProfila } from '../../contracts/projections';
import type { WorkerExecutionModeView } from '../../hooks/useWorkerExecutionModes';
import { workerAreasLabel, type WorkerArea } from '../../contracts/workerAreas';

/** The longest stretch of one service said in the summary line; the whole list is one tap away, in the work profile. */
const SERVICE_CLIP = 32;
const clip = (text: string): string => {
  const letters = Array.from(text.replace(/\s+/g, ' ').trim());
  return letters.length <= SERVICE_CLIP ? letters.join('') : `${letters.slice(0, SERVICE_CLIP).join('').trimEnd()}…`;
};

/** The confirmed territory is distinct from the old profile city and radius. */
export type WorkProfileFacts = { stanje: StanjeProfila | null; vestine?: readonly string[]; workAreas?: readonly WorkerArea[] };

/** The words of a state, as the adjective of "profil" (no grammatical gender of the person: "Aktivan" belongs to "radni profil"). */
const STATE_WORD: Record<StanjeProfila, string> = { ACTIVE: 'Aktivan', DRAFT: 'Nacrt', SUSPENDED: 'Suspendovan' };

/**
 * What the work profile says about itself in the ONE line under its row on the profile (owner's phone, 8 Oct 2026: "Profil je aktivan."
 * and two rows under it for the area said less than this): state, first service (and how many more), confirmed remote work
 * and an explicitly named area for visits. The area never reads as a limit on remote work. A part that does not exist is not said;
 * a draft with nothing at all is "Nacrt". No profile is "Još nije podešen"; a suspended one says what to do; a state the app does
 * not know says nothing (never "Aktivan").
 *
 * The long explanations that used to stand here ("Dok je nacrt, zadaci ti se ne nude.", "Bez njega ne možeš da se prijaviš na zadatak.") are
 * said where the profile is, on its own screen, and the orange dot on the row says that something waits.
 */
export function workProfileSummary(profile: WorkProfileFacts | null, executionModes?: WorkerExecutionModeView): string | undefined {
  if (!profile) return 'Još nije podešen';
  if (profile.stanje === null || STATE_WORD[profile.stanje] === undefined) return undefined;
  if (profile.stanje === 'SUSPENDED') return `${STATE_WORD.SUSPENDED}. Obratite se podršci.`;
  // The work profile displays saved services from the owned V2 receipt when present. Its names, including an empty list,
  // take precedence over the older profile skills here too; an absent extension still leaves the existing summary readable.
  const services = executionModes?.kind === 'confirmed' || executionModes?.kind === 'unconfirmed' ? executionModes.services : undefined;
  const serviceNames = (services ? services.map(service => service.service) : profile.vestine ?? []).map(name => name.trim()).filter(Boolean);
  const area = profile.workAreas?.length ? workerAreasLabel(profile.workAreas) : '';
  const modes = executionModes?.kind === 'confirmed' ? executionModes.modes : [];
  const onSite = modes.includes('ON_SITE'), remote = modes.includes('REMOTE');
  const parts = [STATE_WORD[profile.stanje],
    serviceNames.length ? `${clip(serviceNames[0])}${serviceNames.length > 1 ? ` +${serviceNames.length - 1}` : ''}` : '',
    remote ? 'Na daljinu' : '',
    onSite && area ? `Dolazak: ${area}` : ''];
  return parts.filter(Boolean).join(' · ');
}
