

/**
 * What the worker profile may SAY about itself (owner, 2026-10-07: the profile text says truthfully what its data is used for).
 *
 * Every sentence about an effect depends on something the server really does today.
 */

/**
 * The "Za mene" filter is part of the active Discovery contract on LAB and the reference DEV.
 */

/** The parts of the profile a person can correct in one step. */
export type WorkerAiPart = 'identity' | 'skills' | 'area';

/** The group titles of the review, and of the editors they open. */
export const WORKER_PART_TITLE: Readonly<Record<WorkerAiPart, string>> = {
  identity: 'O meni', skills: 'Usluge koje nudite', area: 'Područje',
};

/** One row of "Na šta utiče" in the saved profile. `opens` names the screen a row leads to; no row is a dead control. */
export type ProfileEffect = { key: 'notifications' | 'public' | 'forMe'; title: string; detail: string;
  art: 'bell' | 'eye' | 'tasks'; opens?: 'notifications' };
/**
 * Only effects that exist today:
 * - notifications about NEW tasks relevant to confirmed services (owner, Dopuna 10 t.10: a profile change never sends
 *   notifications about tasks published before it; those are in "Zadaci · Za mene");
 * - the public profile, which shows the permitted identity, biography and aggregate reputation, never the city.
 * "Zadaci · Za mene" uses that same confirmed profile.
 */
export function profileEffects(): ProfileEffect[] {
  return [
    { key: 'notifications', title: 'Obaveštenja', detail: 'Novi zadaci koji Vam odgovaraju', art: 'bell', opens: 'notifications' },
    { key: 'public', title: 'Javni profil', detail: 'Fotografija, ime, „O meni“, ocene i broj završenih Dogovora', art: 'eye' },
    { key: 'forMe', title: 'Zadaci · Za mene', detail: 'Lista prema Vašim uslugama i području rada', art: 'tasks' },
  ];
}

/**
 * What stands behind the "ⓘ" in the bar of the work profile (owner's phone, 8 Oct 2026: too much explaining text on the screen; analysis rule J5).
 * "Na šta utiče" used to be a group of rows of its own; it is now these sentences, each of which stands on its own ("Obaveštenja: novi zadaci
 * koji Vam odgovaraju."). The effects describe the active product only.
 */
export function workerProfileInfoLines(): string[] {
  const lines = profileEffects().map(effect => `${effect.title}: ${effect.detail.charAt(0).toLocaleLowerCase('sr-Latn-RS')}${effect.detail.slice(1)}.`);
  return lines;
}
