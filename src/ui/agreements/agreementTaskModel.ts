import type { DogovorProjekcija, UcesnikProjekcija } from '../../contracts/projections';
import { BEZ_IZNOSA, cenaSaOsnovom } from '../../lib/novac';
import { agreementAttention, type AgreementAttention, type AgreementTaskGroup } from './agreementListModel';

/** One task as the owner described it (22.11.2026): a single Dogovor screen per task, also with several people. */
export type AgreementTaskPerson = {
  agreementId: string; accountId: string; profileId: string | null; name: string; initials: string;
  role: UcesnikProjekcija['uloga']; agreement: DogovorProjekcija;
};
export type AgreementTaskSummary = {
  key: string; needId: string | null; title: string; myRole: 'narucilac' | 'uskocer';
  /** "1.200 RSD/sat po osobi", "5.000 RSD ukupno"; several different prices say so instead of picking one. */
  priceText: string; priceCommon: boolean; remote: boolean; placeText: string; placeCommon: boolean;
  whenText: string;
  /** People agreed on this task (active or finished), the other side of each Dogovor. */
  people: AgreementTaskPerson[];
  /** The owner of the task, for a worker's card ("task owner left, my avatar right"). */
  owner: AgreementTaskPerson | null; me: UcesnikProjekcija | null;
  /** Task-wide occupancy is known only to its owner, whose list contains every Dogovor for the task. */
  filled: number; total: number | null;
  attention: AgreementAttention | null; anyActive: boolean;
};

const LIVE = new Set(['CONFIRMED', 'AWAITING_REQUESTER', 'COMPLETED']);
export const isLiveAgreement = (item: DogovorProjekcija) => LIVE.has(item.stanje);
export const isOpenAgreement = (item: DogovorProjekcija) => item.stanje === 'CONFIRMED' || item.stanje === 'AWAITING_REQUESTER';

export function agreementPlace(item: DogovorProjekcija) {
  const remote = item.rezim === 'DALJINSKI';
  return { remote, text: remote ? 'Na daljinu' : item.putanjaTekst || 'Mesto nije navedeno' };
}

function person(item: DogovorProjekcija, party: UcesnikProjekcija): AgreementTaskPerson {
  return { agreementId: item.id, accountId: party.id, profileId: party.profilId, name: party.ime || 'Učesnik',
    initials: party.inicijali, role: party.uloga, agreement: item };
}

export function agreementTaskSummary(group: AgreementTaskGroup): AgreementTaskSummary {
  const items = group.items, first = items[0];
  const me = first.ucesnici.find(party => party.viSte) ?? null;
  const myRole = me?.uloga === 'narucilac' ? 'narucilac' : 'uskocer';
  const live = items.filter(isLiveAgreement);
  const shown = live.length ? live : items;
  // Dopuna 7 t.5: the task keeps every Dogovor in view. The live ones lead; a cancelled one stays after them (the screen says "Ranije"),
  // so a task with two live places and one cancelled still shows who cancelled and why.
  const ordered = live.length ? [...live, ...items.filter(item => !isLiveAgreement(item))] : items;
  const people = ordered.flatMap(item => item.ucesnici.filter(party => !party.viSte).map(party => person(item, party)));
  // F-266: the task owner a worker sees is bound to the worker's live collaboration (a reselection after a cancellation), not to the
  // newest row of the task, which may be the cancelled one.
  const anchor = shown[0];
  const place = agreementPlace(anchor);
  const places = shown.map(agreementPlace);
  const placeCommon = places.every(accepted => accepted.remote === place.remote && accepted.text === place.text);
  const modeCommon = places.every(accepted => accepted.remote === place.remote);
  const times = [...new Set(shown.map(item => item.vremeTekst || 'Termin po dogovoru'))];
  const ownerParty = myRole === 'uskocer' ? anchor.ucesnici.find(party => party.uloga === 'narucilac') ?? null : null;
  const prices = [...new Set(shown.map(item => item.cena.prikaz ? cenaSaOsnovom(item.cena.prikaz, item.osnovaCene) : BEZ_IZNOSA))];
  // A worker's private list contains only their own Dogovor(s). Summing those seats and calling it task occupancy
  // would falsely say "1/3 popunjeno" even when the owner has selected all three workers.
  const total = myRole === 'narucilac' && Number.isInteger(first.pokrivenost?.ukupno) && first.pokrivenost.ukupno > 0
    ? first.pokrivenost.ukupno : null;
  const filled = live.reduce((sum, item) => sum + Math.max(1, item.pokrivenost?.popunjeno ?? 1), 0);
  const attention = items.map(agreementAttention).find(Boolean) ?? null;
  return {
    key: group.key, needId: first.izvor?.zadatakId ?? null, title: first.naslov.trim() || 'Zadatak', myRole,
    priceText: prices.length === 1 ? prices[0]
      : prices.includes(BEZ_IZNOSA) ? 'Cena nije sačuvana za sve Dogovore' : 'Različite cene po Dogovorima',
    priceCommon: prices.length === 1 && prices[0] !== BEZ_IZNOSA,
    // The accepted place, time and scope of the live collaboration (they may differ per Dogovor after an accepted change).
    remote: placeCommon && place.remote,
    placeText: placeCommon ? place.text : modeCommon ? 'Različita mesta po Dogovorima' : 'Različiti načini izvršenja po Dogovoru',
    placeCommon,
    whenText: times.length === 1 ? times[0] : 'Različiti termini po Dogovorima',
    people, owner: ownerParty ? person(anchor, ownerParty) : null, me,
    filled: myRole === 'narucilac' ? filled : Math.min(filled, total ?? filled), total,
    attention, anyActive: items.some(isOpenAgreement),
  };
}

/**
 * F-265 (owner, 05.12.2026: one history list, no filters): the one quiet word a closed task card says about how it ended. "Završen",
 * "Otkazan", or, in the rare task where some collaborations were cancelled and others finished, "Završen · 1 otkazan". Null while any
 * collaboration of the task is still open: an active card says nothing of its closed siblings.
 */
export function agreementOutcomeText(group: AgreementTaskGroup): string | null {
  if (!group.items.length || group.items.some(item => item.stanje !== 'COMPLETED' && item.stanje !== 'CANCELLED')) return null;
  const completed = group.items.filter(item => item.stanje === 'COMPLETED').length, cancelled = group.items.length - completed;
  if (!cancelled) return 'Završen';
  if (!completed) return 'Otkazan';
  const word = cancelled % 10 === 1 && cancelled % 100 !== 11 ? 'otkazan'
    : [2, 3, 4].includes(cancelled % 10) && ![12, 13, 14].includes(cancelled % 100) ? 'otkazana' : 'otkazanih';
  return `Završen · ${cancelled} ${word}`;
}

/** "2 od 3 osobe", or "2 osobe" when the requested number is not known. */
export function fillText(summary: Pick<AgreementTaskSummary, 'filled' | 'total'>): string {
  const word = (n: number) => n % 10 === 1 && n % 100 !== 11 ? 'osoba' : [2, 3, 4].includes(n % 10) && ![12, 13, 14].includes(n % 100) ? 'osobe' : 'osoba';
  return summary.total ? `${summary.filled} od ${summary.total} ${word(summary.total)}` : `${summary.filled} ${word(summary.filled)}`;
}
