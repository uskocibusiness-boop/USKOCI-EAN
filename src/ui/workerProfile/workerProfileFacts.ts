import type { WorkerAiProfile } from '../../data/workerAiClientService';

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
/** The longest stretch of one kind of work said in the card's line; the whole list is one tap away, in "Šta radiš". */
const SKILL_CLIP = 28;

/**
 * The kinds of work as the ONE short line of the card "Kako te vide kad uskačeš" (approved draft of 8 Oct 2026, P3): the first three and how many more
 * ("Moleraj · Selidbe · Nošenje +2"). Nothing is added and nothing is made up: no kinds, no line.
 */
export function skillsLine(skills: readonly string[]): string {
  const words = skills.map(skill => skill.replace(/\s+/g, ' ').trim()).filter(Boolean);
  const clip = (word: string) => { const letters = Array.from(word); return letters.length <= SKILL_CLIP ? word : `${letters.slice(0, SKILL_CLIP - 1).join('').trimEnd()}…`; };
  const shown = words.slice(0, SKILLS_IN_CARD).map(clip).join(' · ');
  return words.length > SKILLS_IN_CARD ? `${shown} +${words.length - SKILLS_IN_CARD}` : shown;
}

/** The parts of the profile a person can correct in one step. */
export type WorkerAiPart = 'identity' | 'skills' | 'area';

/** The group titles of the review, and of the editors they open. */
export const WORKER_PART_TITLE: Readonly<Record<WorkerAiPart, string>> = {
  identity: 'O meni', skills: 'Usluge koje nudite', area: 'Područje',
};

/** What the conversation has captured so far, from the draft itself (never from how many questions were asked). */
export type CapturedPart = { key: 'skills' | 'area'; label: string; done: boolean };
export function capturedParts(profile: WorkerAiProfile): CapturedPart[] {
  const place = profile.location;
  return [
    { key: 'skills', label: 'Usluge', done: profile.skills.length > 0 },
    // Activation needs a country and a city (rpc_complete_worker_profile), so a place is captured only when both are there.
    { key: 'area', label: 'Područje', done: !!place.operatingCountryCode && place.city.trim().length > 0 },
  ];
}

/** "veštine, područje i vreme": a list of lower-case words the Serbian way. */
const said = (labels: readonly string[]) => labels.length < 2 ? labels[0] ?? ''
  : `${labels.slice(0, -1).join(', ')} i ${labels[labels.length - 1]}`;
/** The one spoken sentence of the progress strip: what the draft holds and what it does not. */
export function capturedSpeech(parts: readonly CapturedPart[]): string {
  const have = parts.filter(part => part.done).map(part => part.label.toLowerCase());
  const missing = parts.filter(part => !part.done).map(part => part.label.toLowerCase());
  return [have.length ? `U nacrtu profila: ${said(have)}.` : 'U nacrtu profila još nema ničega.',
    missing.length ? `Još nema: ${said(missing)}.` : null].filter(Boolean).join(' ');
}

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
