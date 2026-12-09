

/**
 * What the worker profile may SAY about itself (owner, 2026-10-07: the profile text says truthfully what its data is used for).
 *
 * Every sentence about an effect depends on something the server really does today. Where the owner has decided on a
 * different behaviour that the server does not have yet, the decision is a named switch here, off, so the screens keep
 * saying what is true and the day the server package is applied is a one-line change in this file.
 */

/**
 * The "Za mene" switch on the map and the list (owner 2026-10-07; final check finding G4). ON since DISCOVERY-ZAMENE is applied
 * to canonical DEV (ledger 232, 2026-10-07): the server reads the optional filter key `forMe` (`DiscoveryChipRow` draws its
 * switch from it, and the Zadaci request carries the key only while it is on). A server without the package refuses the key
 * (`P6_INVALID_FILTER`), so a build for such a server (a future production project) needs this off again: a profile screen
 * must not promise a list that does not exist.
 */
export const FOR_ME_SWITCH_EXISTS = true;

/** How many kinds of work the card others see names before it says how many more. */
export const SKILLS_IN_CARD = 3;

/** The parts of the profile a person can correct in one step. */
export type WorkerAiPart = 'identity' | 'skills' | 'area';

/** The group titles of the review, and of the editors they open. */
export const WORKER_PART_TITLE: Readonly<Record<WorkerAiPart, string>> = {
  identity: 'O meni', skills: 'Usluge koje nudite', area: 'Područje',
};

/** What the conversation has captured so far, from the draft itself (never from how many questions were asked). */
export type CapturedPart = { key: 'skills' | 'area'; label: string; done: boolean };

/** One row of "Na šta utiče" in the saved profile. `opens` names the screen a row leads to; no row is a dead control. */
export type ProfileEffect = { key: 'notifications' | 'public' | 'forMe'; title: string; detail: string;
  art: 'bell' | 'eye' | 'tasks'; opens?: 'notifications' };
/**
 * Only effects that exist today:
 * - notifications about tasks relevant to confirmed services (new tasks are queued when they are
 *   published or changed; saving the profile queues the open ones again);
 * - the public profile, which shows the name, "O meni" and the city of the work profile to whoever opens it.
 * "Zadaci · Za mene" joins when the switch exists.
 */
export function profileEffects(forMeSwitchExists: boolean = FOR_ME_SWITCH_EXISTS): ProfileEffect[] {
  const rows: ProfileEffect[] = [
    { key: 'notifications', title: 'Obaveštenja', detail: 'Novi i već otvoreni zadaci koji Vam odgovaraju', art: 'bell', opens: 'notifications' },
    { key: 'public', title: 'Javni profil', detail: 'Ime, „O meni“ i grad vide osobe koje otvore Vaš profil', art: 'eye' },
  ];
  if (forMeSwitchExists) rows.push({ key: 'forMe', title: 'Zadaci · Za mene', detail: 'Lista prema Vašim uslugama i području rada', art: 'tasks' });
  return rows;
}

/**
 * What stands behind the "ⓘ" in the bar of the work profile (owner's phone, 8 Oct 2026: too much explaining text on the screen; analysis rule J5).
 * "Na šta utiče" used to be a group of rows of its own; it is now these sentences, each of which stands on its own ("Obaveštenja: novi i već otvoreni
 * zadaci koji ti odgovaraju."). The effects describe the active product only.
 */
export function workerProfileInfoLines(forMeSwitchExists: boolean = FOR_ME_SWITCH_EXISTS): string[] {
  const lines = profileEffects(forMeSwitchExists).map(effect => `${effect.title}: ${effect.detail.charAt(0).toLocaleLowerCase('sr-Latn-RS')}${effect.detail.slice(1)}.`);
  return lines;
}
